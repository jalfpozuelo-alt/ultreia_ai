// PATH: lib/home_page.dart
// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:math' show cos, sqrt, asin, sin;
import 'dart:async';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:xml/xml.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ultreia_ai/core/managers/camino_manager.dart';

/**
 * ############################################################################
 * MÓDULO: HomePage - El Núcleo Operativo de Ultreia AI (v3.2 TOTAL SCAN)
 * ############################################################################
 * * DESCRIPCIÓN TÉCNICA DE LOS SISTEMAS INTEGRADOS:
 * * 1. GESTOR DE IDENTIDAD Y ESTADO SOCIAL:
 * Escucha en tiempo real los cambios en Firestore del perfil del usuario. 
 * Controla el rol (Peregrino/Hospitalero) y sincroniza el estado "En Camino".
 * * 2. MOTOR DE INFORMES UNIVERSAL (POLIMÓRFICO):
 * Capacidad de lectura de esquemas JSON híbridos. Soporta tanto estructuras 
 * de lista como estructuras de mapa. Extrae hitos, servicios y alertas.
 * * 3. CARGA MULTI-ARCHIVO (V3.2 TOTAL SCAN):
 * Escanea la carpeta \hitos buscando una lista exhaustiva de bloques (1_1, 1-5, 
 * 1-6, etc.) y los consolida en una única ruta continua.
 * * 4. NAVEGACIÓN GPS Y GEOFENCING:
 * Calcula la distancia al trazado GPX, detecta "Fuera de Ruta" y estima progreso.
 * * 5. SISTEMA SHIELD (CORTAFUEGOS DE RUTA):
 * Vigilante lógico que detecta cambios de Camino y fuerza un reset de seguridad.
 * ############################################################################
 */

const Color azulOficial = Color(0xFF041E42);
const Color azulDeep = Color(0xFF021126);
const Color amarilloOficial = Color(0xFFFFCD00);
const Color cremaFondo = Color(0xFFFDFCF0);

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // Controladores de Hardware y Scroll
  final AudioPlayer _audioPlayer = AudioPlayer();
  final ScrollController _scrollResumen = ScrollController();
  late AnimationController _pulseController;

  // Claves y Subscripciones para gestión de ciclo de vida
  Key _homeKey = UniqueKey();
  StreamSubscription? _userSubscription;
  StreamSubscription<Position>? _positionSubscription;

  // Estado del Usuario y Perfil
  String nombreUsuario = "Peregrino";
  String tipoUsuario = "PEREGRINO";
  String uidUsuario = "";
  String? fotoUrl;
  bool estoyEnElCamino = false;

  // Variables de Radar y Social
  final double distanciaRadar = 2.0;
  List<String> avisosLeidosIds = [];
  Set<String> _lastIdsCercanos = {};

  // Estado Meteorológico
  String temperaturaActual = "--°C";
  List<Map<String, dynamic>> pronostico5Dias = [];

  // Estado de Navegación y GPS
  bool _estaCargandoGps = false;
  String aiSummary = "Sincronizando con el Camino...";
  double _porcentajeProgreso = 0.0;
  String _kmRestantes = "--";
  bool _fueraDeRuta = false;
  double _distanciaAlCamino = 0.0;

  // Datos Geográficos y Caché
  List<LatLng> _puntosGpxActual = [];
  List<Map<String, dynamic>> baseEtapas = [];
  final Map<int, List<LatLng>> _cacheGpxCercanos = {};

  // Índices de Control de Etapa
  int indiceEtStageRealGps = -1;
  int indiceEtapaActual = 0;
  Position? _ultimaPosGPS;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initializeDateFormatting('es_ES', null);

    _pulseController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1500))
      ..repeat(reverse: true);

    _audioPlayer.setReleaseMode(ReleaseMode.stop);

    _gestionarPermisosGpsAlInicio();
    _cargarAvisosLeidos();
    _escucharUsuario();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _userSubscription?.cancel();
    _positionSubscription?.cancel();
    _scrollResumen.dispose();
    _audioPlayer.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _gestionarPermisosGpsAlInicio() async {
    LocationPermission permiso;
    bool servicioHabilitado = await Geolocator.isLocationServiceEnabled();
    if (!servicioHabilitado) return;

    permiso = await Geolocator.checkPermission();
    if (permiso == LocationPermission.denied) {
      permiso = await Geolocator.requestPermission();
    }
    if (permiso == LocationPermission.deniedForever) return;
    debugPrint("✅ GPS Autorizado y listo para navegación.");
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _comprobarCambioRuta();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _comprobarCambioRuta();
  }

  void _comprobarCambioRuta() {
    final manager = CaminoManager();
    if (baseEtapas.isNotEmpty) {
      String caminoEnMemoria = baseEtapas[0]['camino_ref'] ?? "";
      if (manager.nombreVisual != caminoEnMemoria) {
        _desactivarCheckYReiniciar();
      }
    }
  }

  Future<void> _desactivarCheckYReiniciar() async {
    if (!mounted) return;
    if (uidUsuario.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uidUsuario)
            .update({'enCamino': false});
      } catch (e) {
        debugPrint("Error de seguridad en reset: $e");
      }
    }
    _forzarReinicioDePantalla();
  }

  void _forzarReinicioDePantalla() {
    if (!mounted) return;
    setState(() {
      _homeKey = UniqueKey();
      indiceEtapaActual = 0;
      indiceEtStageRealGps = -1;
      baseEtapas = [];
      _puntosGpxActual = [];
      estoyEnElCamino = false;
    });
    _inicializarApp();
  }

  Future<void> _sincronizarEtapaConFirestore(String nombreEtapa) async {
    if (uidUsuario.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uidUsuario)
          .update({
        'etapaActualNombre': nombreEtapa,
        'ultimaConexion': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  void _formatearResumenCompleto(dynamic e, int num) {
    if (e == null) return;
    StringBuffer sb = StringBuffer();
    String s(dynamic val) => val?.toString() ?? "--";

    String narrativa = e['resumen'] ??
        (e['patrimonio_historico'] != null
            ? e['patrimonio_historico']['narrativa_estrategica']
            : "--");
    sb.writeln("$narrativa\n");

    sb.writeln("📊 **FICHA TÉCNICA**");
    dynamic dist = e['distancia_km'] ??
        (e['info_geografica'] != null
            ? e['info_geografica']['distancia_km']
            : "--");
    sb.writeln("• **Distancia Total:** $dist km");

    dynamic dif = e['dificultad'] ??
        (e['perfil_tecnico'] != null
            ? e['perfil_tecnico']['dificultad']
            : "--");
    sb.writeln("• **Dificultad:** $dif");

    if (e['desnivel'] != null) {
      sb.writeln(
          "• **Desnivel:** +${e['desnivel']['positivo_m']}m / -${e['desnivel']['negativo_m']}m");
    } else if (e['perfil_tecnico'] != null) {
      sb.writeln(
          "• **Desnivel:** +${e['perfil_tecnico']['desnivel_positivo']}m / -${e['perfil_tecnico']['desnivel_negative']}m");
      sb.writeln(
          "• **Superficie predominante:** ${e['perfil_tecnico']['superficie_predominante']}");
    }

    if (e['resumen_trazado'] != null) {
      sb.writeln("\n🗺️ **DETALLES DEL TRAZADO**");
      for (var t in (e['resumen_trazado'] as List)) sb.writeln("• $t");
    }

    if (e['patrimonio_historico'] != null &&
        e['patrimonio_historico']['hitos'] != null) {
      sb.writeln("\n🏛️ **PATRIMONIO E HITOS**");
      for (var hito in (e['patrimonio_historico']['hitos'] as List)) {
        sb.writeln("• **${hito['nombre']}**");
      }
    }

    if (e['nodos_servicios_localidad'] != null) {
      sb.writeln("\n📍 **PUNTOS DE INTERÉS Y SERVICIOS**");
      for (var nodo in (e['nodos_servicios_localidad'] as List)) {
        String svs = (nodo['servicios_disponibles'] as List).join(", ");
        sb.writeln(
            "• **${nodo['localidad']}** (km ${s(nodo['km_punto'])}): $svs");
      }
    }

    if (e['localidades'] != null) {
      sb.writeln("\n🏘️ **LOCALIDADES Y SERVICIOS**");
      for (var loc in (e['localidades'] as List)) {
        sb.writeln("\n📍 **${s(loc['nombre']).toUpperCase()}**");
        if (loc['patrimonio'] != null) {
          for (var p in (loc['patrimonio'] as List)) {
            sb.writeln("🏛️ **${p['nombre']}**: ${p['descripcion']}");
          }
        }
      }
    }

    var albergues = e['albergues'] ??
        e['ecosistema_alojamiento'] ??
        e['nodos_alojamiento_clave'];
    if (albergues != null) {
      sb.writeln("\n🏠 **ALOJAMIENTOS RECOMENDADOS**");
      for (var alb in (albergues as List)) {
        String nombreAlb =
            alb['nombre'] ?? alb['nombre_albergue'] ?? "Alojamiento";
        sb.writeln("\n🏠 **$nombreAlb**");
        if (alb['tipo'] != null) sb.writeln("    · Tipo: ${s(alb['tipo'])}");
        if (alb['valoracion_media'] != null)
          sb.writeln("    · Valoración: ⭐ ${alb['valoracion_media']}");
        if (alb['precio'] != null || alb['precio_aprox'] != null) {
          dynamic pMin = alb['precio'] != null
              ? alb['precio']['min']
              : alb['precio_aprox'];
          sb.writeln("    · Precio sugerido: $pMin€");
        }
      }
    }

    sb.writeln("\n⚠️ **CONSEJOS Y SEGURIDAD**");
    if (e['hidratacion'] != null)
      sb.writeln("• **Hidratación:** ${e['hidratacion']}");

    if (e['logistica_critica'] != null) {
      if (e['logistica_critica']['puntos_agua'] != null) {
        sb.writeln("• **Puntos de Agua:**");
        for (var agua in (e['logistica_critica']['puntos_agua'] as List)) {
          String nAgua = agua['nombre'] ?? agua['ubicacion'] ?? "Fuente";
          String kmA =
              agua['km_punto'] != null ? "(km ${agua['km_punto']})" : "";
          sb.writeln("  - $nAgua $kmA");
        }
      }
      if (e['logistica_critica']['tramos_peligrosos'] != null) {
        sb.writeln("\n🚨 **ALERTA DE SEGURIDAD:**");
        sb.writeln("${e['logistica_critica']['tramos_peligrosos']}");
      }
    }

    if (e['riesgos'] != null) {
      for (var r in (e['riesgos'] as List)) sb.writeln("• **Aviso:** $r");
    }

    if (mounted) {
      setState(() => aiSummary = sb.toString());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollResumen.hasClients) _scrollResumen.jumpTo(0.0);
      });
    }
  }

  Future<void> _localizar(Position pos) async {
    if (!estoyEnElCamino || baseEtapas.isEmpty) return;
    int mejorIdx = -1;
    double minD = double.infinity;
    int pointIdx = 0;

    for (int i = 0; i < baseEtapas.length; i++) {
      int n = baseEtapas[i]['numero'];
      if (!_cacheGpxCercanos.containsKey(n)) await _cargarEnCacheSiNoExiste(n);
      var pts = _cacheGpxCercanos[n];
      if (pts == null || pts.isEmpty) continue;
      for (int j = 0; j < pts.length; j++) {
        double d = _calcularDistancia(
            pos.latitude, pos.longitude, pts[j].latitude, pts[j].longitude);
        if (d < minD) {
          minD = d;
          mejorIdx = i;
          pointIdx = j;
        }
      }
    }

    if (mejorIdx != -1 && mejorIdx != indiceEtStageRealGps) {
      if (mounted)
        setState(() {
          indiceEtStageRealGps = mejorIdx;
          indiceEtapaActual = mejorIdx;
        });
      await _sincronizarEtapaConFirestore(baseEtapas[mejorIdx]['nombre']);
      await _cargarInformacionEtapa(baseEtapas[mejorIdx]['numero']);
    }

    if (mounted && indiceEtapaActual < baseEtapas.length) {
      setState(() {
        _fueraDeRuta =
            minD > 0.02; // Umbral de 20 metros (Ajustado por Tech Lead)
        _distanciaAlCamino = minD;
        _puntosGpxActual =
            _cacheGpxCercanos[baseEtapas[indiceEtapaActual]['numero']] ?? [];
        if (!_fueraDeRuta) {
          double kmQ = _calcularKmRestantesReales(pointIdx);
          _kmRestantes = kmQ.toStringAsFixed(1);
          double tot =
              (baseEtapas[indiceEtapaActual]['distancia'] as num).toDouble();
          _porcentajeProgreso = ((tot - kmQ) / tot).clamp(0.0, 1.0);
        } else {
          _kmRestantes = "--";
          _porcentajeProgreso = 1.0;
        }
      });
    }
  }

  void _escucharUsuario() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    uidUsuario = user.uid;
    _userSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uidUsuario)
        .snapshots()
        .listen((doc) async {
      if (doc.exists && mounted) {
        final data = doc.data() ?? {};
        String caminoFicha = data['caminoActual'] ??
            data['camino_seleccionado'] ??
            "Camino del Norte";
        bool estadoFicha = data['enCamino'] ?? data['haciendo_camino'] ?? false;

        if (CaminoManager().nombreVisual != caminoFicha || baseEtapas.isEmpty) {
          _positionSubscription?.cancel();
          _cacheGpxCercanos.clear();
          await CaminoManager().cambiarCamino(caminoFicha);
          _forzarReinicioDePantalla();
        }
        if (estadoFicha != estoyEnElCamino) {
          setState(() => estoyEnElCamino = estadoFicha);
          if (estoyEnElCamino)
            _iniciarSeguimientoGps();
          else {
            _positionSubscription?.cancel();
            _ultimaPosGPS = null;
          }
        }
        setState(() {
          final nombreFicha = data['nombre'] ?? data['name'];
          if (nombreFicha != null && nombreFicha.toString().isNotEmpty) {
            nombreUsuario = nombreFicha;
          } else {
            final genero = (data['genero'] ?? 'M').toString().toUpperCase();
            nombreUsuario = (genero == 'F' || genero == 'FEMENINO')
                ? "Peregrina"
                : "Peregrino";
          }
          tipoUsuario =
              (data['tipoUsuario'] ?? "PEREGRINO").toString().toUpperCase();
          fotoUrl = data['fotoUrl'] ?? data['photoUrl'];
        });
      }
    });
  }

  /**
   * INICIALIZACIÓN DE ASSETS (V3.2 TOTAL SCAN):
   * Escanea y consolida todos los archivos JSON de la carpeta hitos según 
   * la nomenclatura facilitada.
   */
  Future<void> _inicializarApp() async {
    try {
      final manager = CaminoManager();
      if (mounted)
        setState(() {
          baseEtapas = [];
          aiSummary = "Escaneando Camino...";
        });

      List<Map<String, dynamic>> listaAcumulada = [];
      List<String> bloques = [
        "1-5",
        "1-1",
        "6-10",
        "11-15",
        "16-20",
        "21-25",
        "26-30",
        "31-35",
        "1_1",
        "1_5",
        "6_10",
        "11_15",
        "16_20",
        "21_25",
        "26_30",
        "31_35",
        "1-6",
        "1_6"
      ];

      for (String b in bloques) {
        try {
          String carpeta = manager.carpetaHitos;
          if (!carpeta.endsWith('/')) carpeta += '/';
          final String rutaFull = "$carpeta$b.json";

          final String content = await rootBundle.loadString(rutaFull);
          final dynamic decoded = json.decode(content);

          List<dynamic> etapasRaw = [];
          if (decoded is List)
            etapasRaw = decoded;
          else if (decoded is Map && decoded['etapas'] != null)
            etapasRaw = decoded['etapas'];

          if (etapasRaw.isNotEmpty) {
            for (var e in etapasRaw) {
              double dist = 0.0;
              if (e['distancia_km'] != null)
                dist = (e['distancia_km'] as num).toDouble();
              else if (e['info_geografica'] != null)
                dist = (e['info_geografica']['distancia_km'] as num).toDouble();

              String nE = e['nombre'] ??
                  (e['info_geografica'] != null
                      ? "${e['info_geografica']['origen']} - ${e['info_geografica']['destino']}"
                      : "Etapa");

              listaAcumulada.add({
                'numero': e['numero'] ?? (listaAcumulada.length + 1),
                'nombre': nE,
                'distancia': dist,
                'raw_data': e,
                'camino_ref': manager.nombreVisual
              });
            }
          }
        } catch (_) {
          continue;
        }
      }

      if (mounted) {
        if (listaAcumulada.isNotEmpty) {
          setState(() {
            final ids = <int>{};
            baseEtapas =
                listaAcumulada.where((e) => ids.add(e['numero'])).toList();
            baseEtapas.sort(
                (a, b) => (a['numero'] as int).compareTo(b['numero'] as int));
          });
          await _cargarInformacionEtapa(baseEtapas[0]['numero']);
          _sincronizarEtapaConFirestore(baseEtapas[0]['nombre']);
        } else {
          setState(
              () => aiSummary = "No se encontraron hitos para este camino.");
        }
      }
    } catch (e) {
      debugPrint("[DEBUG] ERROR: $e");
    }
  }

  Future<void> _cargarInformacionEtapa(int num) async {
    if (baseEtapas.isEmpty) return;
    try {
      final etapaData = baseEtapas.firstWhere((e) => e['numero'] == num);
      await _cargarPuntosGpxEtapa(num);

      double? lat, lon;
      var raw = etapaData['raw_data'];
      if (raw['localidades'] != null &&
          (raw['localidades'] as List).isNotEmpty) {
        lat = raw['localidades'][0]['coordenadas']['lat'];
        lon = raw['localidades'][0]['coordenadas']['lon'];
      } else if (raw['info_geografica'] != null &&
          raw['info_geografica']['coordenadas_gps'] != null) {
        lat = raw['info_geografica']['coordenadas_gps']['inicio'][0];
        lon = raw['info_geografica']['coordenadas_gps']['inicio'][1];
      }

      if (lat != null && lon != null) _getClima(lat, lon);
      _formatearResumenCompleto(etapaData['raw_data'], num);
    } catch (_) {}
  }

  void _mostrarCensoPeregrinos(List<QueryDocumentSnapshot> docs) {
    Map<String, int> paises = {};
    for (var d in docs) {
      String p = (d.data() as Map<String, dynamic>)['nacionalidad'] ?? "ES";
      paises[p] = (paises[p] ?? 0) + 1;
    }
    showModalBottomSheet(
        context: context,
        backgroundColor: azulOficial,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
        builder: (c) => Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text("COMPAÑEROS EN ETAPA",
                  style: TextStyle(
                      color: amarilloOficial,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
              const Divider(color: Colors.white12, height: 40),
              ...paises.entries.map((e) => ListTile(
                  leading: Text(_getBandera(e.key),
                      style: const TextStyle(fontSize: 32)),
                  title: Text(e.key.toUpperCase(),
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w600)),
                  trailing: Text("${e.value}",
                      style: const TextStyle(
                          color: amarilloOficial,
                          fontWeight: FontWeight.w800,
                          fontSize: 18))))
            ])));
  }

  String _getBandera(String iso) {
    try {
      return iso.toUpperCase().replaceAllMapped(RegExp(r'[A-Z]'),
          (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) + 127397));
    } catch (_) {
      return "🌍";
    }
  }

  void _iniciarSeguimientoGps() {
    if (!estoyEnElCamino) return;
    _positionSubscription?.cancel();
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 15),
    ).listen((pos) {
      if (mounted) setState(() => _ultimaPosGPS = pos);
      _localizar(pos);
    });
    _actualizarGpsManual();
  }

  Future<void> _actualizarGpsManual() async {
    if (!estoyEnElCamino || baseEtapas.isEmpty) return;
    setState(() => _estaCargandoGps = true);
    try {
      Position pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      if (mounted)
        setState(() {
          _ultimaPosGPS = pos;
          indiceEtStageRealGps = -1;
        });
      await _localizar(pos);
      HapticFeedback.heavyImpact();
    } catch (_) {}
    if (mounted) setState(() => _estaCargandoGps = false);
  }

  Future<void> _cargarPuntosGpxEtapa(int num) async {
    await _cargarEnCacheSiNoExiste(num);
    if (mounted)
      setState(() {
        _puntosGpxActual = _cacheGpxCercanos[num] ?? [];
      });
  }

  Future<void> _cargarEnCacheSiNoExiste(int num) async {
    try {
      final manager = CaminoManager();
      String pb = manager.carpetaHitos.replaceAll('hitos/', '');
      if (!pb.endsWith('/')) pb += '/';
      final String rutaGpx = "$pb$num.gpx";
      final d = await rootBundle.loadString(rutaGpx);
      final doc = XmlDocument.parse(d);
      final pts = doc.findAllElements('trkpt');
      _cacheGpxCercanos[num] = pts
          .map((p) => LatLng(double.parse(p.getAttribute('lat')!),
              double.parse(p.getAttribute('lon')!)))
          .toList();
    } catch (_) {}
  }

  double _calcularKmRestantesReales(int idx) {
    if (_puntosGpxActual.isEmpty || idx >= _puntosGpxActual.length - 1)
      return 0.0;
    double d = 0.0;
    for (int i = idx; i < _puntosGpxActual.length - 1; i++) {
      d += _calcularDistancia(
          _puntosGpxActual[i].latitude,
          _puntosGpxActual[i].longitude,
          _puntosGpxActual[i + 1].latitude,
          _puntosGpxActual[i + 1].longitude);
    }
    return d;
  }

  double _calcularDistancia(double l1, double n1, double l2, double n2) {
    const p = 0.017453292519943295;
    var a = 0.5 -
        cos((l2 - l1) * p) / 2 +
        cos(l1 * p) * cos(l2 * p) * (1 - cos((n2 - n1) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  Future<void> _getClima(double lat, double lon) async {
    final url =
        "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current_weather=true&daily=weathercode,temperature_2m_max,temperature_2m_min&timezone=auto";
    try {
      final res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        final d = json.decode(res.body);
        List<Map<String, dynamic>> t = [];
        for (int i = 1; i <= 5; i++) {
          DateTime f = DateTime.now().add(Duration(days: i));
          t.add({
            'dia': DateFormat('EEEE', 'es_ES').format(f),
            'max': d['daily']['temperature_2m_max'][i],
            'min': d['daily']['temperature_2m_min'][i],
            'code': d['daily']['weathercode'][i]
          });
        }
        if (mounted)
          setState(() {
            temperaturaActual =
                "${d['current_weather']['temperature'].toStringAsFixed(0)}°C";
            pronostico5Dias = t;
          });
      }
    } catch (_) {}
  }

  Future<void> _cargarAvisosLeidos() async {
    final pr = await SharedPreferences.getInstance();
    setState(() =>
        avisosLeidosIds = pr.getStringList('avisos_leidos_$uidUsuario') ?? []);
  }

  @override
  Widget build(BuildContext context) {
    final manager = CaminoManager();
    if (baseEtapas.isNotEmpty &&
        manager.nombreVisual != baseEtapas[0]['camino_ref']) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _comprobarCambioRuta());
      return const Scaffold(
          backgroundColor: cremaFondo,
          body: Center(child: CircularProgressIndicator(color: azulOficial)));
    }

    return Scaffold(
      key: _homeKey,
      backgroundColor: cremaFondo,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 85,
        backgroundColor: azulOficial,
        flexibleSpace: Container(
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    colors: [azulDeep, azulOficial],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter))),
        title: Row(children: [
          GestureDetector(
            onTap: () async {
              await context.push('/profile');
              _comprobarCambioRuta();
            },
            child: Row(children: [
              Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                      color: amarilloOficial, shape: BoxShape.circle),
                  child: CircleAvatar(
                      radius: 22,
                      backgroundColor: azulOficial,
                      backgroundImage: (fotoUrl != null && fotoUrl!.isNotEmpty)
                          ? NetworkImage(fotoUrl!)
                          : null,
                      child: (fotoUrl == null || fotoUrl!.isEmpty)
                          ? const Icon(Icons.person, color: amarilloOficial)
                          : null)),
              const SizedBox(width: 16),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tipoUsuario,
                    style: const TextStyle(
                        color: amarilloOficial,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5)),
                Text(nombreUsuario.toUpperCase(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
                Text(
                    baseEtapas.isNotEmpty
                        ? (baseEtapas[0]['camino_ref'] ?? "Ruta")
                            .toString()
                            .toUpperCase()
                        : "Cargando...",
                    style: TextStyle(
                        color: amarilloOficial.withOpacity(0.9),
                        fontSize: 10,
                        fontWeight: FontWeight.w500)),
              ]),
            ]),
          ),
        ]),
        actions: [
          if (estoyEnElCamino)
            StreamBuilder<QuerySnapshot>(
                stream:
                    FirebaseFirestore.instance.collection('tablon').snapshots(),
                builder: (context, snapshot) {
                  if (_ultimaPosGPS == null)
                    return IconButton(
                        icon: const Icon(Icons.notifications_none,
                            color: amarilloOficial, size: 28),
                        onPressed: () => context.push('/tablon'));
                  List<Map<String, dynamic>> cercanos = [];
                  if (snapshot.hasData) {
                    for (var doc in snapshot.data!.docs) {
                      final data = doc.data() as Map<String, dynamic>;
                      if (data['autorId'] == uidUsuario) continue;
                      if (data['lat'] == null || data['lng'] == null) continue;
                      double d = _calcularDistancia(_ultimaPosGPS!.latitude,
                          _ultimaPosGPS!.longitude, data['lat'], data['lng']);
                      if (d <= distanciaRadar) cercanos.add({'id': doc.id});
                    }
                  }
                  bool hayNuevos =
                      cercanos.any((a) => !avisosLeidosIds.contains(a['id']));
                  return IconButton(
                      icon: Icon(
                          hayNuevos
                              ? Icons.notifications_active
                              : Icons.notifications_none,
                          color: amarilloOficial,
                          size: 28),
                      onPressed: () => context.push('/tablon'));
                }),
          IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.white70),
              onPressed: () => FirebaseAuth.instance
                  .signOut()
                  .then((_) => context.go('/login'))),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [
                const SizedBox(height: 20),
                _buildSwitch(),
                const SizedBox(height: 16),
                _buildStageCard(),
                const SizedBox(height: 16),
                Expanded(child: _buildInfoCard()),
                const SizedBox(height: 20),
              ]))),
    );
  }

  Widget _buildSwitch() {
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 20,
                  offset: const Offset(0, 8))
            ]),
        child: Row(children: [
          Icon(Icons.directions_walk_rounded,
              color: estoyEnElCamino ? Colors.green : Colors.grey[400]),
          const SizedBox(width: 12),
          const Text("ESTOY EN EL CAMINO",
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: azulOficial,
                  fontSize: 11)),
          const Spacer(),
          Switch.adaptive(
              value: estoyEnElCamino,
              activeColor: Colors.green,
              onChanged: (v) {
                FirebaseFirestore.instance
                    .collection('users')
                    .doc(uidUsuario)
                    .update({
                  'enCamino': v,
                  'ultimaConexion': FieldValue.serverTimestamp()
                });
                HapticFeedback.mediumImpact();
              })
        ]));
  }

  Widget _buildStageCard() {
    if (baseEtapas.isEmpty || indiceEtapaActual >= baseEtapas.length) {
      return const SizedBox(
          height: 150,
          child: Center(child: CircularProgressIndicator(color: azulOficial)));
    }
    int idx = indiceEtapaActual;
    var etapa = baseEtapas[idx];
    bool esStageGps = estoyEnElCamino && indiceEtStageRealGps == idx;
    bool esPasadaGps = estoyEnElCamino && idx < indiceEtStageRealGps;
    double valor = 0.0;
    String txt = "ETAPA PENDIENTE";
    Color colorBarra = amarilloOficial;

    if (esPasadaGps) {
      valor = 1.0;
      txt = "ETAPA COMPLETADA";
    } else if (esStageGps) {
      if (_fueraDeRuta) {
        valor = 1.0;
        colorBarra = Colors.redAccent;
        txt = "FUERA DE RUTA: ${_distanciaAlCamino.toStringAsFixed(2)} KM";
      } else {
        valor = _porcentajeProgreso;
        txt = "PROGRESO: ${(valor * 100).toStringAsFixed(0)}%";
      }
    }

    DateTime h24 = DateTime.now().subtract(const Duration(hours: 24));

    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
        decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [azulOficial, azulDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                  color: azulOficial.withOpacity(0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 8))
            ]),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            _CircleNavBtn(
                Icons.arrow_back_ios_new,
                idx > 0
                    ? () {
                        setState(() => indiceEtapaActual--);
                        _cargarInformacionEtapa(
                            baseEtapas[indiceEtapaActual]['numero']);
                      }
                    : null),
            Expanded(
              child: Column(children: [
                Text("ETAPA ${idx + 1}",
                    style: TextStyle(
                        color: amarilloOficial.withOpacity(0.7),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5)),
                const SizedBox(height: 6),
                Text(etapa['nombre'].toString().toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16)),
              ]),
            ),
            _CircleNavBtn(
                Icons.arrow_forward_ios,
                idx < baseEtapas.length - 1
                    ? () {
                        setState(() => indiceEtapaActual++);
                        _cargarInformacionEtapa(
                            baseEtapas[indiceEtapaActual]['numero']);
                      }
                    : null),
          ]),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _BtnPremium(
                Icons.location_searching, "CHECK-IN", _actualizarGpsManual),
            _BtnTemp(temperaturaActual, () {
              showModalBottomSheet(
                  context: context,
                  backgroundColor: azulOficial,
                  shape: const RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(32))),
                  builder: (c) => Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text("PRONÓSTICO PRÓXIMOS DÍAS",
                            style: TextStyle(
                                color: amarilloOficial,
                                fontWeight: FontWeight.bold,
                                fontSize: 14)),
                        const Divider(color: Colors.white12, height: 40),
                        ...pronostico5Dias.map((d) => ListTile(
                            leading: Icon(
                                d['code'] <= 3 ? Icons.wb_sunny : Icons.cloud,
                                color: amarilloOficial),
                            title: Text(d['dia'].toUpperCase(),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12)),
                            trailing: Text("${d['min']}° / ${d['max']}°",
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700))))
                      ])));
            }),
            StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .where('enCamino', isEqualTo: true)
                    .where('etapaActualNombre', isEqualTo: etapa['nombre'])
                    .where('ultimaConexion', isGreaterThan: h24)
                    .snapshots(),
                builder: (context, snap) {
                  int nP = snap.hasData ? snap.data!.docs.length : 0;
                  return _BtnPremium(Icons.people_outline, "$nP",
                      () => _mostrarCensoPeregrinos(snap.data?.docs ?? []));
                }),
            _BtnPremium(Icons.map_outlined, "MAPA", () async {
              await context.push('/mapa', extra: etapa['raw_data']);
            }),
          ]),
          const SizedBox(height: 20),
          Stack(alignment: Alignment.center, children: [
            ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: LinearProgressIndicator(
                    value: valor,
                    backgroundColor: Colors.white.withOpacity(0.1),
                    color: colorBarra,
                    minHeight: 24)),
            Text(txt,
                style: const TextStyle(
                    color: azulOficial,
                    fontSize: 11,
                    fontWeight: FontWeight.w900)),
          ]),
          if (esStageGps && !_fueraDeRuta && _kmRestantes != "--")
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text("FALTAN $_kmRestantes KM PARA LA META",
                    style: const TextStyle(
                        color: amarilloOficial,
                        fontSize: 12,
                        fontWeight: FontWeight.w600))),
        ]));
  }

  Widget _buildInfoCard() {
    return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 25,
                  offset: const Offset(0, 10))
            ]),
        child: Column(children: [
          Row(children: [
            const Icon(Icons.auto_awesome_outlined,
                color: azulOficial, size: 20),
            const SizedBox(width: 10),
            const Text("RESUMEN DE ETAPA",
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: azulOficial,
                    fontSize: 12,
                    letterSpacing: 1.5))
          ]),
          const Divider(height: 32, thickness: 0.5),
          Expanded(
              child: SingleChildScrollView(
                  controller: _scrollResumen,
                  child: _buildRichText(aiSummary))),
        ]));
  }

  Widget _buildRichText(String text) {
    List<InlineSpan> spans = [];
    final RegExp regExp = RegExp(r'\*\*(.*?)\*\*');
    int lastIndex = 0;
    for (var match in regExp.allMatches(text)) {
      if (match.start > lastIndex)
        spans.add(TextSpan(text: text.substring(lastIndex, match.start)));
      spans.add(TextSpan(
          text: match.group(1),
          style: const TextStyle(
              fontWeight: FontWeight.bold, color: azulOficial)));
      lastIndex = match.end;
    }
    if (lastIndex < text.length)
      spans.add(TextSpan(text: text.substring(lastIndex)));
    return RichText(
        text: TextSpan(
            style: const TextStyle(
                fontSize: 14,
                color: Colors.black54,
                height: 1.8,
                fontFamily: 'Roboto'),
            children: spans));
  }
}

class _BtnPremium extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _BtnPremium(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Icon(icon, color: amarilloOficial, size: 24),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700))
          ])));
}

class _BtnTemp extends StatelessWidget {
  final String temp;
  final VoidCallback onTap;
  const _BtnTemp(this.temp, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Text(temp,
                style: const TextStyle(
                    color: amarilloOficial,
                    fontSize: 18,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text("CLIMA",
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700))
          ])));
}

class _CircleNavBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _CircleNavBtn(this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => IconButton(
      onPressed: onTap,
      icon: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
              color: Colors.white.withOpacity(onTap == null ? 0.05 : 0.1),
              shape: BoxShape.circle),
          child: Icon(icon,
              color: onTap == null ? Colors.white24 : Colors.white, size: 12)));
}
