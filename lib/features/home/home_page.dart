import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:math' show cos, sqrt, asin;
import 'dart:async';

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
  StreamSubscription? _userSubscription;

  // DATOS DEL USUARIO
  String nombreUsuario = "Peregrino";
  String caminoUsuario = "Camino Aragonés";

  // ESTADO DE LA APP
  bool estoyEnElCamino = false;
  bool isLoadingAI = false;
  bool tieneNotificaciones = true;
  bool _primeraCargaRealizada = false; // Para evitar geolocalización infinita
  String aiSummary = "Consultando al Hospitalero IA...";

  // DATOS DE LA RUTA
  List<Map<String, dynamic>> etapasDelCamino = [];
  int indiceEtapaActual = 0;

  @override
  void initState() {
    super.initState();
    _escucharDatosUsuario();
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    super.dispose();
  }

  // 1. ESCUCHA EN TIEMPO REAL Y PERSISTENCIA
  void _escucharDatosUsuario() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _userSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen((doc) {
        if (doc.exists && mounted) {
          bool estadoPrevio = estoyEnElCamino;

          setState(() {
            nombreUsuario = doc.data()?['nombre'] ?? "Peregrino";
            caminoUsuario = doc.data()?['camino'] ?? "Camino Aragonés";
            // LEER EL ESTADO GUARDADO
            estoyEnElCamino = doc.data()?['enCamino'] ?? false;
            _asignarEtapasSegunCamino();
          });

          // SI ESTÁ ACTIVADO: Geolocalización automática al entrar o al cambiar a true
          if (estoyEnElCamino &&
              (!_primeraCargaRealizada || (!estadoPrevio && estoyEnElCamino))) {
            _primeraCargaRealizada = true;
            _ubicarPeregrino();
          }
        }
      });
    }
  }

  void _asignarEtapasSegunCamino() {
    if (caminoUsuario.contains("Norte")) {
      etapasDelCamino = CaminosData.norte;
    } else if (caminoUsuario.contains("Francés")) {
      etapasDelCamino = CaminosData.frances;
    } else if (caminoUsuario.contains("Aragonés")) {
      etapasDelCamino = CaminosData.aragones;
    } else if (caminoUsuario.contains("Portugués")) {
      etapasDelCamino = CaminosData.portugues;
    } else {
      etapasDelCamino = CaminosData.aragones;
    }
  }

  // 2. GEOLOCALIZACIÓN Y HOSPITALERO IA
  Future<void> _ubicarPeregrino() async {
    if (!mounted) return;
    setState(() {
      isLoadingAI = true;
      aiSummary = "Localizando tu posición en el Camino...";
    });

    try {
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

      if (mounted) {
        setState(() {
          indiceEtapaActual = indexMasCercano;
        });
        await _consultarHospitaleroIA();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          aiSummary = "Error de GPS. Asegúrate de tener la ubicación activa.";
          isLoadingAI = false;
        });
      }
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

  Future<void> _consultarHospitaleroIA() async {
    if (etapasDelCamino.isEmpty) return;
    setState(() => isLoadingAI = true);
    final etapa = etapasDelCamino[indiceEtapaActual];
    try {
      // PROMPT ACTUALIZADO CON EL NUEVO NOMBRE
      final prompt =
          "Actúa como el Hospitalero IA del Camino. Saluda a $nombreUsuario. Estás en la etapa de ${etapa["nombre"]}. Distancia: ${etapa["distancia"]} km. Haz un resumen místico y práctico de 60 palabras.";

      final res = await _gemini.enviarMensaje(prompt);

      if (!mounted) return;
      setState(() {
        aiSummary = res;
        isLoadingAI = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          aiSummary =
              "El Hospitalero IA está descansando. Inténtalo más tarde.";
          isLoadingAI = false;
        });
      }
    }
  }

  // 3. INTERFAZ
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
          GestureDetector(
            onTap: _abrirAvisos,
            child: Stack(
              children: [
                const Icon(Icons.notifications_active_outlined,
                    color: Colors.black54, size: 30),
                if (tieneNotificaciones)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            icon: const Icon(Icons.power_settings_new,
                color: Colors.redAccent, size: 28),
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
            onChanged: (val) async {
              setState(() => estoyEnElCamino = val);
              // GUARDAR ESTADO EN FIREBASE
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .update({'enCamino': val});
              }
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
          Text("¡Buen camino!",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          Text("Activa el interruptor para ubicarte.",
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
            const Text("INFORME HOSPITALERO IA", // NOMBRE ACTUALIZADO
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
    setState(() => tieneNotificaciones = false);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFFDFCF0),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => const Padding(
        padding: EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("ESTADO DEL CAMINO",
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            Divider(height: 30),
            ListTile(
                leading: Icon(Icons.wb_sunny, color: Colors.orange),
                title: Text("Somport: Despejado, precaución con el viento.")),
            ListTile(
                leading: Icon(Icons.hotel, color: Colors.blue),
                title: Text("Albergues Jaca: Abierto y con plazas.")),
            SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _navegar(int salto) {
    int nuevo = indiceEtapaActual + salto;
    if (nuevo >= 0 && nuevo < etapasDelCamino.length) {
      setState(() => indiceEtapaActual = nuevo);
      _consultarHospitaleroIA();
    }
  }

  Future<void> _abrirMapaExterno() async {
    final etapa = etapasDelCamino[indiceEtapaActual];
    final String url =
        "https://www.google.com/maps/search/?api=1&query=${etapa['lat']},${etapa['lng']}";
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

// COMPONENTES AUXILIARES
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
