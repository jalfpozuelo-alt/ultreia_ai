import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _nombreController = TextEditingController();
  final _telefonoController = TextEditingController();
  String _selectedCamino = 'Camino del Norte';
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  // Carga los datos actuales del usuario desde Firestore
  Future<void> _cargarDatos() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        setState(() {
          _nombreController.text = doc.data()?['nombre'] ?? '';
          _telefonoController.text = doc.data()?['telefono'] ?? '';
          _selectedCamino = doc.data()?['camino'] ?? 'Camino del Norte';
        });
      }
    }
  }

  // Guarda los cambios en la base de datos
  Future<void> _guardar() async {
    if (_nombreController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("El nombre no puede estar vacío")));
      return;
    }

    setState(() => _isUpdating = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .update({
        'nombre': _nombreController.text.trim(),
        'telefono': _telefonoController.text.trim(),
        'camino': _selectedCamino,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("✅ Ficha de peregrino actualizada")));
        context.pop(); // Regresa a la Home
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color azul = Color(0xFF0D3B66);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      appBar: AppBar(
        title: const Text("MI FICHA DE PEREGRINO",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: azul,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          children: [
            const Icon(Icons.account_circle, size: 80, color: azul),
            const SizedBox(height: 30),
            _buildInput(
                _nombreController, "Nombre completo", Icons.person_outline),
            const SizedBox(height: 15),
            _buildInput(_telefonoController, "Teléfono de contacto",
                Icons.phone_android_outlined),
            const SizedBox(height: 15),

            // Selector de Camino (Solo los tres permitidos)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.black12)),
              child: DropdownButton<String>(
                value: _selectedCamino,
                isExpanded: true,
                underline: const SizedBox(),
                items: ['Camino del Norte', 'Camino Aragonés', 'Camino Francés']
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCamino = v!),
              ),
            ),
            const SizedBox(height: 40),

            ElevatedButton(
              onPressed: _isUpdating ? null : _guardar,
              style: ElevatedButton.styleFrom(
                backgroundColor: azul,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 60),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25)),
              ),
              child: _isUpdating
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("GUARDAR CAMBIOS",
                      style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInput(
      TextEditingController controller, String hint, IconData icon) {
    return Container(
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.black12)),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: hint,
          prefixIcon: Icon(icon, color: const Color(0xFF0D3B66)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }
}
