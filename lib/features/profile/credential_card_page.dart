import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

class CredentialCardPage extends StatefulWidget {
  const CredentialCardPage({super.key});
  @override
  State<CredentialCardPage> createState() => _CredentialCardPageState();
}

class _CredentialCardPageState extends State<CredentialCardPage> {
  String nombre = "Cargando...";
  String telefono = "";
  String pais = "España";
  String caminoActual =
      "Madrid"; // Solo el nombre (ej: Madrid, Norte, Salvador)
  String rol = "Peregrino";
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _cargarDatosUsuario();
  }

  // --- LÓGICA DE FORMATO DE TEXTO (DE / DEL) ---
  String get caminoFormateado {
    // Si ya incluye la palabra "Camino", lo dejamos como está
    if (caminoActual.toLowerCase().startsWith("camino")) return caminoActual;

    // Lista de caminos que suelen usar "del"
    const caminosConDel = ['Norte', 'Salvador', 'Baztán', 'Sureste'];

    if (caminosConDel.contains(caminoActual)) {
      return "Camino del $caminoActual";
    } else {
      return "Camino de $caminoActual";
    }
  }

  Future<void> _cargarDatosUsuario() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists && mounted) {
          final data = doc.data()!;
          setState(() {
            nombre = data['nombre'] ?? "Peregrino";
            telefono = data['telefono'] ?? "";
            pais = data['pais'] ?? "España";
            caminoActual = data['camino'] ?? "Madrid";
            rol = data['rol'] ?? "Peregrino";
            isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _mostrarQR(BuildContext context) {
    // Texto compartido con el formato correcto de "de" o "del"
    final String vCardData = "BEGIN:VCARD\n"
        "VERSION:3.0\n"
        "FN:$nombre\n"
        "TEL:$telefono\n"
        "NOTE:$rol de $pais haciendo el $caminoFormateado\n"
        "END:VCARD";

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      backgroundColor: Colors.white,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("TU CONTACTO PEREGRINO",
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: Color(0xFF0D3B66))),
            const SizedBox(height: 10),
            Text("Compartiendo $caminoFormateado",
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 25),
            QrImageView(
              data: vCardData,
              version: QrVersions.auto,
              size: 200.0,
              eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.circle, color: Color(0xFF8B0000)),
              dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.circle,
                  color: Color(0xFF0D3B66)),
            ),
            const SizedBox(height: 25),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("CERRAR")),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const colorP = Color(0xFF8B0000);
    const colorB = Color(0xFF0D3B66); // Azul Oscuro (Mismo que Opciones)

    return Scaffold(
      backgroundColor: const Color(0xFFFDF6E3),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: colorP))
          : Column(
              children: [
                // CABECERA PREMIUM
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(15, 60, 25, 40),
                  decoration: const BoxDecoration(
                    color: colorB,
                    borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(30),
                        bottomRight: Radius.circular(30)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new,
                            color: Colors.white),
                        onPressed: () => context.pop(),
                      ),
                      const Expanded(
                        child: Text(
                          "IDENTIDAD PEREGRINA",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(25),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 20,
                              offset: const Offset(0, 10))
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(30),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                  color: colorP, shape: BoxShape.circle),
                              child: const CircleAvatar(
                                  radius: 50,
                                  backgroundColor: Colors.white,
                                  child: Icon(Icons.person,
                                      size: 60, color: colorB)),
                            ),
                            const SizedBox(height: 20),
                            Text(nombre.toUpperCase(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: colorB)),
                            Text("${rol.toUpperCase()} DE $pais",
                                style: const TextStyle(
                                    color: colorP,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
                            const Divider(height: 40, thickness: 1),

                            _buildInfo(Icons.map, "ESTÁS HACIENDO EL",
                                caminoFormateado), // Usa la lógica dinámica
                            const SizedBox(height: 15),
                            _buildInfo(
                                Icons.phone_android, "TU TELÉFONO", telefono),

                            const SizedBox(height: 40),
                            ElevatedButton.icon(
                              onPressed: () => _mostrarQR(context),
                              icon: const Icon(Icons.qr_code_scanner),
                              label: const Text("COMPARTIR CONTACTO"),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colorP,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 55),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildInfo(IconData icon, String label, String value) {
    return Row(children: [
      Icon(icon, color: Colors.grey[400], size: 22),
      const SizedBox(width: 15),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(
                fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
        Text(value,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87)),
      ]),
    ]);
  }
}
