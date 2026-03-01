import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../home/home_page.dart';

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _emailController = TextEditingController();
  final _passController = TextEditingController();
  final _nombreController = TextEditingController();
  bool _isLoading = false;

  Future<void> _registrarse() async {
    setState(() => _isLoading = true);
    try {
      UserCredential userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passController.text.trim(),
      );

      // Guardamos la ficha completa en Firestore
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'nombre': _nombreController.text.trim(),
        'email': _emailController.text.trim(),
        'rol': 'Peregrino',
        'camino': 'Madrid',
        'pais': 'España',
        'telefono': '',
        'fechaRegistro': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        // CORRECCIÓN: Navegación limpia sin parámetros sobrantes
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const HomePage()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF5E6),
      appBar: AppBar(
          title: const Text("NUEVO REGISTRO"),
          backgroundColor: const Color(0xFF003366),
          foregroundColor: Colors.white),
      body: Padding(
        padding: const EdgeInsets.all(30.0),
        child: Column(
          children: [
            TextField(
                controller: _nombreController,
                decoration: const InputDecoration(labelText: "Nombre")),
            TextField(
                controller: _emailController,
                decoration: const InputDecoration(labelText: "Email")),
            TextField(
                controller: _passController,
                obscureText: true,
                decoration: const InputDecoration(labelText: "Contraseña")),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _isLoading ? null : _registrarse,
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003366),
                  foregroundColor: Colors.white),
              child: _isLoading
                  ? const CircularProgressIndicator()
                  : const Text("Registrarse"),
            ),
          ],
        ),
      ),
    );
  }
}
