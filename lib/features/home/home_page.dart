import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:math' show cos, sqrt, asin;

// Importación de datos y servicios
import 'package:ultreia_ai/core/data/caminos_completos.dart';
import 'package:ultreia_ai/core/services/gemini_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final GeminiService _gemini = GeminiService();
  final FlutterTts _tts = FlutterTts();

  // DATOS DEL USUARIO
  String nombreUsuario = "Peregrino";
  String caminoUsuario = "Camino Aragonés";

  // ESTADO
  bool estoyEnElCamino = false;
  bool isLoadingAI = false;
  bool tieneNotificaciones = false;
  String aiSummary = "Esperando a que actives tu ubicación...";

  // DATOS DE RUTA
  List<Map<String, dynamic>> etapasDelCamino = [];
  int indiceEtapaActual = 0;

  @override
  void initState() {
    super.initState();
    _obtenerDatosUsuario();
  }

  // 1. CARGA DE DATOS DESDE FIRESTORE
  Future<void> _obtenerDatosUsuario() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists) {
          setState(() {
            nombreUsuario = doc.data()?['nombre'] ?? "Peregrino";
            caminoUsuario = doc.data()?['camino'] ?? "Camino Aragonés";
            _asignarEtapasSegunCamino();
          });
        } else {
          _asignarEtapasSegunCamino(); // Fallback si no hay doc
        }
      } catch (e) {
        _asignarEtapasSegunCamino(); // Fallback si falla Firestore
      }
    }
  }

  void _asignarEtapasSegunCamino() {
    setState(() {
      if (caminoUsuario.contains("Norte")) {
        etapasDelCamino = CaminosData.norte;
      } else if (caminoUsuario.contains("Francés")) {
        etapasDelCamino = CaminosData.frances;
      } else if (caminoUsuario.contains("Aragonés")) {
        etapasDelCamino = CaminosData.aragones;
      } else if (caminoUsuario.contains("Portugués")) {
        etapasDelCamino = CaminosData.portugues;
      } else if (caminoUsuario.contains("Primitivo")) {
        etapasDelCamino = CaminosData.primitivo;
      } else {
        etapasDelCamino = CaminosData.aragones;
      }
    });
  }

  // 2. GEOLOCALIZACIÓN AUTOMÁTICA
  Future<void> _ubicarPeregrino() async {
    setState(() {
      isLoadingAI = true;
      aiSummary = "Localizando tu posición real...";
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => aiSummary = "GPS desactivado. Actívalo en tu iPhone.");
        isLoadingAI = false;
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => aiSummary = "Sin permiso de ubicación.");
          isLoadingAI = false;
          return;
        }
      }

      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);

      double minDato = double.infinity;
      int indexMasCercano = 0;

      if (etapasDelCamino.isEmpty) _asignarEtapasSegunCamino();

      for (int i = 0; i < etapasDelCamino.length; i++) {
        double dist = _calcularDistancia(position.latitude, position.longitude,
            etapasDelCamino[i]['lat'], etapasDelCamino[i]['lng']);
        if (dist < minDato) {
          minDato = dist;
          indexMasCercano = i;
        }
      }

      setState(() {
        indiceEtapaActual = indexMasCercano;
        tieneNotificaciones = true;
      });

      _consultarHospitaleroIA();
    } catch (e) {
      setState(() {
        aiSummary = "Error al obtener ubicación. Revisa los ajustes de Safari.";
        isLoadingAI = false;
      });
    }
  }

  double _calcularDistancia(
      double lat1, double lon1, double lat2, double lon2) {
    var p = 0.017453292519943295;
    var c = cos;
    var a = 0.5 -
        c((lat2 - lat1) * p) / 2 +
        c(lat1 * p) * c(lat2 * p) * (1 - c((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  // 3. MAPAS Y NAVEGACIÓN
  Future<void> _abrirMapaExterno() async {
    if (etapasDelCamino.isEmpty) return;
    final etapa = etapasDelCamino[indiceEtapaActual];
    final String url =
        "https://www.google.com/maps/search/?api=1&query=${etapa['lat']},${etapa['lng']}";
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _consultarHospitaleroIA() async {
    if (etapasDelCamino.isEmpty) return;
    setState(() => isLoadingAI = true);
    final etapa = etapasDelCamino[indiceEtapaActual];
    try {
      final prompt =
          "Eres el Hospitalero de $nombreUsuario. Estás en la etapa: ${etapa["nombre"]}. Distancia: ${etapa["distancia"]} km. Haz un resumen solemne de 80 palabras sobre esta ubicación.";
      final res = await _gemini.enviarMensaje(prompt);
      setState(() {
        aiSummary = res;
        isLoadingAI = false;
      });
    } catch (e) {
      setState(() {
        aiSummary = "Error de conexión con Ana. Revisa tus llaves API.";
        isLoadingAI = false;
      });
    }
  }

  void _navegar(int salto) {
    int nuevo = indiceEtapaActual + salto;
    if (nuevo >= 0 && nuevo < etapasDelCamino.length) {
      setState(() => indiceEtapaActual = nuevo);
      _consultarHospitaleroIA();
    }
  }

  // 4. INTERFAZ DE USUARIO (UI)
  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF0D3B66);
    const Color yellowCamino = Color(0xFFFFCC00);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(primaryColor),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _buildCredencialArrow(yellowCamino),
                  const SizedBox(height: 10),
                  _buildToggleCamino(primaryColor),
                  const SizedBox(height: 20),

                  // BLINDAJE CONTRA PANTALLAZO BLANCO
                  if (!estoyEnElCamino)
                    _buildMensajeInactivo()
                  else if (etapasDelCamino.isNotEmpty) ...[
                    _buildStageCard(etapasDelCamino[indiceEtapaActual],
                        primaryColor, yellowCamino),
                    const SizedBox(height: 12),
                    _buildLargeAIBox(primaryColor),
                  ] else
                    const Center(child: CircularProgressIndicator()),

                  const SizedBox(height: 20),
                  _buildBotoneraGrid(primaryColor, yellowCamino),
                  const SizedBox(height: 25),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.push('/profile'),
            child:
                Image.asset('assets/images/concha.png', height: 42, width: 42),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("¡Ultreia!",
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                        fontWeight: FontWeight.bold)),
                Text(nombreUsuario.toUpperCase(),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: color)),
              ],
            ),
          ),
          if (estoyEnElCamino)
            IconButton(
                icon: const Icon(Icons.notifications_active_outlined),
                onPressed: _abrirAvisos),
          IconButton(
            icon: const Icon(Icons.power_settings_new, color: Colors.redAccent),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              context.go('/login');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildToggleCamino(Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
              color: estoyEnElCamino ? Colors.green : Colors.grey.shade300,
              width: 2)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text("ESTOY EN EL CAMINO",
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: estoyEnElCamino ? Colors.green : Colors.grey)),
          Switch(
            value: estoyEnElCamino,
            activeColor: Colors.green,
            onChanged: (val) {
              setState(() => estoyEnElCamino = val);
              if (val) _ubicarPeregrino();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMensajeInactivo() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: const Column(
        children: [
          Icon(Icons.map_outlined, size: 60, color: Colors.grey),
          SizedBox(height: 15),
          Text("¡Buen camino, peregrino!",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          SizedBox(height: 10),
          Text("Activa el interruptor para localizarte.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildStageCard(
      Map<String, dynamic> etapa, Color color, Color yellow) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                  icon:
                      const Icon(Icons.arrow_back_ios_new, color: Colors.white),
                  onPressed: () => _navegar(-1)),
              Expanded(
                  child: Text(etapa["nombre"],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold))),
              IconButton(
                  icon:
                      const Icon(Icons.arrow_forward_ios, color: Colors.white),
                  onPressed: () => _navegar(1)),
            ],
          ),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _Stat(Icons.straighten, "${etapa["distancia"]} km"),
            _Stat(Icons.terrain, etapa["desnivel"]),
            _Stat(Icons.psychology, etapa["dificultad"]),
          ]),
          const SizedBox(height: 15),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: yellow,
                foregroundColor: Colors.black,
                minimumSize: const Size(double.infinity, 45)),
            onPressed: _abrirMapaExterno,
            icon: const Icon(Icons.map_outlined),
            label: const Text("VER EN MAPA",
                style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  Widget _buildLargeAIBox(Color color) {
    return Container(
      height: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.1))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text("INFORME DE ANA (IA)",
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                    color: Colors.grey)),
            IconButton(
                onPressed: () => _tts.speak(aiSummary),
                icon: Icon(Icons.volume_up, color: color, size: 20)),
          ]),
          const Divider(),
          Expanded(
              child: SingleChildScrollView(
                  child: isLoadingAI
                      ? const Center(child: CircularProgressIndicator())
                      : Text(aiSummary,
                          style:
                              const TextStyle(fontStyle: FontStyle.italic)))),
        ],
      ),
    );
  }

  Widget _buildBotoneraGrid(Color color, Color yellow) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.1,
      children: [
        _OpBtn(Icons.campaign, "TABLÓN", color, yellow, '/tablon'),
        _OpBtn(Icons.wallet, "GASTOS", color, yellow, '/gastos'),
        _OpBtn(Icons.forum, "CHAT IA", color, yellow, '/chat'),
        _OpBtn(Icons.auto_stories, "DIARIO", color, yellow, '/diario'),
      ],
    );
  }

  Widget _buildCredencialArrow(Color yellow) {
    return InkWell(
      onTap: () => context.push('/credencial'),
      child: Row(children: [
        Icon(Icons.double_arrow, color: yellow, size: 30),
        const SizedBox(width: 8),
        Text("CREDENCIAL",
            style: TextStyle(
                color: yellow, fontWeight: FontWeight.w900, fontSize: 16)),
      ]),
    );
  }

  void _abrirAvisos() {
    showModalBottomSheet(
        context: context,
        builder: (context) =>
            const Center(child: Text("Cargando avisos de Jaca...")));
  }
}

class _OpBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color yellow;
  final String route;
  const _OpBtn(this.icon, this.label, this.color, this.yellow, this.route);
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push(route),
      child: Container(
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border(bottom: BorderSide(color: yellow, width: 4))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w900, fontSize: 12))
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String val;
  const _Stat(this.icon, this.val);
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Icon(icon, color: const Color(0xFFFFCC00), size: 20),
      Text(val,
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
    ]);
  }
}
