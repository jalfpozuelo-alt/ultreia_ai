// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gpx/gpx.dart';
import 'package:latlong2/latlong.dart';
import 'package:mbtiles/mbtiles.dart' as mbt;
import 'package:path_provider/path_provider.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';

class MapaRealPage extends StatefulWidget {
  final Map<String, dynamic>? etapaSeleccionada;
  const MapaRealPage({super.key, this.etapaSeleccionada});

  @override
  State<MapaRealPage> createState() => _MapaRealPageState();
}

class _MapaRealPageState extends State<MapaRealPage>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<CompassEvent>? _compassStream;
  StreamSubscription<QuerySnapshot>? _socialStream;
  StreamSubscription<QuerySnapshot>? _peregrinosStream;

  List<Polyline> _polylinesFondoAzul = [];
  List<Polyline> _polylineEtapaAmarilla = [];
  List<FlSpot> _puntosElevacionEtapa = [];
  List<Wpt> _puntosGpxRaw = [];
  List<Marker> _mensajesMarkers = [];
  List<Marker> _peregrinosMarkers = [];

  double _minEle = 0, _maxEle = 0, _distanciaEtapaTotal = 0;
  double _miRumbo = 0.0;
  FlSpot? _miSpotEnPerfil;

  bool _cargandoSistema = true;
  bool _autoGuiar = true;
  LatLng _miPosicion = const LatLng(40.4167, -3.7033);
  Position? _ultimaPosicionGrabada;

  List<mbt.MbTiles> _repositoriosOffline = [];
  bool _usoMapaOffline = false;
  String _diagLog = "Iniciando escaneo...";

  final String _urlMapTiler =
      "https://api.maptiler.com/maps/basic-v2/256/{z}/{x}/{y}.png?key=mpUsjvBHTJvbD7RLwkHD";

  static const Color azulOficial = Color(0xFF041E42);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color rojoAlerta = Color(0xFFE53935);
  static const Color grisProyeccion = Color(0xFF333333);

  @override
  void initState() {
    super.initState();
    _inicializarMandoGeografico();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _compassStream?.cancel();
    _socialStream?.cancel();
    _peregrinosStream?.cancel();
    for (var repo in _repositoriosOffline) {
      repo.dispose();
    }
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _inicializarMandoGeografico() async {
    await _prepararMotorMapasHibrido();
    await _cargarTrackFondoAzul();
    await _cargarTrackEtapaAmarillo();
    if (mounted) setState(() => _cargandoSistema = false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_diagLog),
        backgroundColor: azulOficial,
        duration: const Duration(seconds: 5),
      ));
      _activarRadarSocial();
      _activarRadarPeregrinos();
      _obtenerPrimeraPosicionReal();
    });
  }

  Future<void> _prepararMotorMapasHibrido() async {
    print("--------------------------------------------------");
    print("DEBUG MAPAS: Iniciando escaneo profundo...");

    try {
      final Directory dir = await getApplicationDocumentsDirectory();
      print("DEBUG MAPAS: Ruta de documentos: ${dir.path}");

      List<mbt.MbTiles> reposTemp = [];
      List<String> nombresArchivosVistos = [];

      if (!dir.existsSync()) {
        print("DEBUG MAPAS: ERROR - El directorio no existe.");
      } else {
        final List<FileSystemEntity> entities = dir.listSync();
        print("DEBUG MAPAS: Total de archivos encontrados: ${entities.length}");

        for (var entity in entities) {
          if (entity is File) {
            String fullPath = entity.path;
            String name = fullPath.split('/').last;
            nombresArchivosVistos.add(name);

            print("DEBUG MAPAS: Analizando: $name");

            if (name.toLowerCase().endsWith('.mbtiles')) {
              print("DEBUG MAPAS: ¡Mapa detectado! Intentando conectar...");
              try {
                final mbt.MbTiles repo = mbt.MbTiles(mbtilesPath: fullPath);
                // FIX: Usamos getMetadata() en lugar de metadata()
                final meta = repo.getMetadata();
                print("DEBUG MAPAS: OK -> $name. Nombre interno: ${meta.name}");
                reposTemp.add(repo);
              } catch (e) {
                print("DEBUG MAPAS: ERROR al abrir MBTiles ($name): $e");
              }
            } else {
              print("DEBUG MAPAS: Ignorado: $name");
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _repositoriosOffline = reposTemp;
          _usoMapaOffline = _repositoriosOffline.isNotEmpty;
          _diagLog = _usoMapaOffline
              ? "OFFLINE ACTIVO: ${_repositoriosOffline.length} mapas."
              : "Vistos ${nombresArchivosVistos.length} archivos. Ningún mapa válido.";
        });
      }
      print("DEBUG MAPAS: Escaneo finalizado.");
      print("--------------------------------------------------");
    } catch (e) {
      print("DEBUG MAPAS: FALLO CRÍTICO: $e");
      setState(() => _diagLog = "Error en escáner: $e");
    }
  }

  Future<void> _obtenerPrimeraPosicionReal() async {
    try {
      Position pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.bestForNavigation,
          timeLimit: const Duration(seconds: 5));
      _procesarNuevaUbicacion(pos);
    } catch (_) {
      Position? last = await Geolocator.getLastKnownPosition();
      if (last != null) _procesarNuevaUbicacion(last);
    }
    _activarTelemetriaHibrida();
  }

  void _activarTelemetriaHibrida() {
    _positionStream = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 2),
    ).listen((Position p) {
      if (!mounted) return;
      LatLng nuevaPos = LatLng(p.latitude, p.longitude);
      if (p.speed > 0.6) _miRumbo = _calcularBearing(_miPosicion, nuevaPos);
      setState(() {
        _miPosicion = nuevaPos;
        _ultimaPosicionGrabada = p;
        _sincronizarAltimetria(_miPosicion);
      });
      if (_autoGuiar)
        _mapController.move(_miPosicion, _mapController.camera.zoom);
    });

    _compassStream = FlutterCompass.events?.listen((event) {
      if (!mounted || !_autoGuiar || (_ultimaPosicionGrabada?.speed ?? 0) > 0.5)
        return;
      if (event.heading != null) {
        setState(() => _miRumbo = event.heading!);
        try {
          _mapController.rotate(-_miRumbo);
        } catch (_) {}
      }
    });
  }

  double _calcularBearing(LatLng start, LatLng end) {
    double lat1 = start.latitude * math.pi / 180;
    double lon1 = start.longitude * math.pi / 180;
    double lat2 = end.latitude * math.pi / 180;
    double lon2 = end.longitude * math.pi / 180;
    double dLon = lon2 - lon1;
    double y = math.sin(dLon) * math.cos(lat2);
    double x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  Future<void> _cargarTrackFondoAzul() async {
    try {
      final manager = CaminoManager();
      final String response = await rootBundle.loadString(manager.rutaTrack);
      final dynamic data = json.decode(response);
      List<Polyline> temp = [];
      if (data is Map && data.containsKey('features')) {
        for (var f in data['features']) {
          List coords = f['geometry']['coordinates'];
          List<LatLng> pts = coords
              .map((c) => LatLng(c[1].toDouble(), c[0].toDouble()))
              .toList();
          temp.add(Polyline(
              points: pts,
              color: azulOficial.withOpacity(0.4),
              strokeWidth: 4,
              strokeJoin: StrokeJoin.round));
        }
      }
      setState(() => _polylinesFondoAzul = temp);
    } catch (_) {}
  }

  Future<void> _cargarTrackEtapaAmarillo() async {
    try {
      final manager = CaminoManager();
      final int n = widget.etapaSeleccionada?['numero'] ?? 1;
      String folder = manager.carpetaHitos.split('/data/')[1].split('/')[0];
      final String xml =
          await rootBundle.loadString('assets/data/$folder/$n.gpx');
      final gpx = GpxReader().fromString(xml);
      _puntosGpxRaw = gpx.trks.first.trksegs.first.trkpts;
      List<LatLng> ptsMapa = [];
      List<FlSpot> spots = [];
      double dAcum = 0;
      for (int i = 0; i < _puntosGpxRaw.length; i++) {
        Wpt p = _puntosGpxRaw[i];
        ptsMapa.add(LatLng(p.lat!, p.lon!));
        if (p.ele != null) {
          if (i > 0)
            dAcum += Geolocator.distanceBetween(_puntosGpxRaw[i - 1].lat!,
                    _puntosGpxRaw[i - 1].lon!, p.lat!, p.lon!) /
                1000;
          spots.add(FlSpot(dAcum, p.ele!));
          if (i == 0) {
            _minEle = p.ele!;
            _maxEle = p.ele!;
          }
          _minEle = math.min(_minEle, p.ele!);
          _maxEle = math.max(_maxEle, p.ele!);
        }
      }
      setState(() {
        _polylineEtapaAmarilla = [
          Polyline(
              points: ptsMapa,
              color: amarilloOficial,
              strokeWidth: 6,
              strokeJoin: StrokeJoin.round)
        ];
        _puntosElevacionEtapa = spots;
        _distanciaEtapaTotal = dAcum;
      });
    } catch (_) {}
  }

  void _sincronizarAltimetria(LatLng p) {
    if (_puntosGpxRaw.isEmpty) return;
    double dMin = double.infinity;
    int idx = -1;
    for (int i = 0; i < _puntosGpxRaw.length; i++) {
      double d = Geolocator.distanceBetween(p.latitude, p.longitude,
          _puntosGpxRaw[i].lat!, _puntosGpxRaw[i].lon!);
      if (d < dMin) {
        dMin = d;
        idx = i;
      }
    }
    setState(() => _miSpotEnPerfil =
        (dMin < 50 && idx != -1) ? _puntosElevacionEtapa[idx] : null);
  }

  void _activarRadarSocial() {
    _socialStream = FirebaseFirestore.instance
        .collection('tablon')
        .where('fecha',
            isGreaterThan: DateTime.now().subtract(const Duration(days: 3)))
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      setState(() => _mensajesMarkers = snap.docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return Marker(
                point: LatLng(data['lat'], data['lng']),
                child: const Icon(Icons.flag, color: rojoAlerta));
          }).toList());
    });
  }

  void _activarRadarPeregrinos() {
    _peregrinosStream = FirebaseFirestore.instance
        .collection('users')
        .where('enCamino', isEqualTo: true)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      List<Marker> temp = [];
      for (var doc in snap.docs) {
        final data = doc.data() as Map<String, dynamic>;
        if (data['ultimaPosicion'] != null) {
          GeoPoint gp = data['ultimaPosicion'];
          String n = (data['nacionalidad'] ?? "").toString().toUpperCase();
          String flag = n.contains("ES")
              ? "🇪🇸"
              : n.contains("FR")
                  ? "🇫🇷"
                  : "🚩";
          temp.add(Marker(
              point: LatLng(gp.latitude, gp.longitude),
              child: Text(flag, style: const TextStyle(fontSize: 24))));
        }
      }
      setState(() => _peregrinosMarkers = temp);
    });
  }

  void _procesarNuevaUbicacion(Position p) {
    LatLng nPos = LatLng(p.latitude, p.longitude);
    setState(() {
      _miPosicion = nPos;
      _ultimaPosicionGrabada = p;
      _sincronizarAltimetria(_miPosicion);
    });
    if (_autoGuiar) _mapController.move(nPos, 16.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text("MAPA ETAPA ${widget.etapaSeleccionada?['numero'] ?? ''}",
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
        backgroundColor: azulOficial,
        foregroundColor: amarilloOficial,
        centerTitle: true,
        elevation: 0,
      ),
      body: _cargandoSistema
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              _buildPanelGrafico(),
              Expanded(child: _buildCuerpoMapa())
            ]),
    );
  }

  Widget _buildPanelGrafico() {
    return Container(
      height: 180,
      padding: const EdgeInsets.all(10),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(widget.etapaSeleccionada?['nombre'] ?? "",
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                  color: azulOficial)),
          Text("${_distanciaEtapaTotal.toStringAsFixed(1)} KM",
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                  color: azulOficial)),
        ]),
        const SizedBox(height: 10),
        Expanded(child: LineChart(_getChartData())),
      ]),
    );
  }

  LineChartData _getChartData() {
    return LineChartData(
      minX: 0,
      maxX: _distanciaEtapaTotal,
      minY: _minEle - 50,
      maxY: _maxEle + 50,
      titlesData: const FlTitlesData(
          topTitles: AxisTitles(), rightTitles: AxisTitles()),
      lineBarsData: [
        LineChartBarData(
          spots: _puntosElevacionEtapa,
          isCurved: true,
          color: azulOficial,
          barWidth: 2,
          dotData: FlDotData(
              show: true,
              getDotPainter: (s, pc, bd, idx) => (_miSpotEnPerfil != null &&
                      (s.x - _miSpotEnPerfil!.x).abs() < 0.1)
                  ? FlDotCirclePainter(radius: 4, color: rojoAlerta)
                  : FlDotCirclePainter(radius: 0)),
          belowBarData:
              BarAreaData(show: true, color: azulOficial.withOpacity(0.1)),
        )
      ],
    );
  }

  Widget _buildCuerpoMapa() {
    return Stack(children: [
      FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _miPosicion,
          initialZoom: 16,
          onPositionChanged: (pos, hasGesture) {
            if (hasGesture) setState(() => _autoGuiar = false);
          },
        ),
        children: [
          TileLayer(urlTemplate: _urlMapTiler),
          for (var repo in _repositoriosOffline)
            TileLayer(tileProvider: MbTilesTileProvider(mbtiles: repo)),
          PolylineLayer(
              polylines: [..._polylinesFondoAzul, ..._polylineEtapaAmarilla]),
          MarkerLayer(markers: [..._mensajesMarkers, ..._peregrinosMarkers]),
          MarkerLayer(markers: [
            Marker(
                point: _miPosicion,
                width: 80,
                height: 80,
                child: Transform.rotate(
                    angle: (_miRumbo * math.pi / 180),
                    child: _buildMarcadorDireccional()))
          ]),
        ],
      ),
      if (_usoMapaOffline)
        Positioned(top: 10, left: 10, child: _buildBadgeOffline()),
      Positioned(
          bottom: 20,
          right: 20,
          child: FloatingActionButton(
              backgroundColor: azulOficial,
              child: Icon(Icons.my_location,
                  color: _autoGuiar ? amarilloOficial : Colors.white),
              onPressed: () => setState(() => _autoGuiar = true))),
    ]);
  }

  Widget _buildBadgeOffline() {
    return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: azulOficial, borderRadius: BorderRadius.circular(10)),
        child: const Text("OFFLINE",
            style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold)));
  }

  Widget _buildMarcadorDireccional() {
    return Stack(alignment: Alignment.center, children: [
      // FIX: Pasamos el color directamente al pintor
      CustomPaint(
          size: const Size(80, 80),
          painter: VisionConePainter(color: grisProyeccion)),
      const Icon(Icons.circle, color: azulOficial, size: 15),
    ]);
  }
}

class VisionConePainter extends CustomPainter {
  final Color color;
  VisionConePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    // FIX: Usamos el color pasado por parámetro
    final paint = Paint()
      ..shader = ui.Gradient.radial(Offset(size.width / 2, size.height / 2),
          size.width / 2, [color.withOpacity(0.3), Colors.transparent]);
    final path = ui.Path()
      ..moveTo(size.width / 2, size.height / 2)
      ..arcTo(
          Rect.fromCircle(
              center: Offset(size.width / 2, size.height / 2),
              radius: size.width / 2),
          -math.pi / 2 - math.pi / 6,
          math.pi / 3,
          false)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(CustomPainter old) => false;
}
