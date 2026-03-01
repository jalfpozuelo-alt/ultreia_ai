import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:go_router/go_router.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  // --- MOVEMOS EL COLOR AQUÍ PARA QUE TODO EL ARCHIVO LO VEA ---
  static const Color primaryColor = Color(0xFF003366);

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nombreController = TextEditingController();

  String _fullPhoneNumber = "";
  String _selectedPais = "España";
  String _selectedCamino = 'Camino del Norte';
  final List<String> _caminos = [
    'Camino del Norte',
    'Camino Aragonés',
    'Camino Francés'
  ];

  String _selectedRole = 'Peregrino';
  bool _isLoading = false;
  bool _obscurePassword = true;

  Future<void> _register() async {
    if (_emailController.text.isEmpty ||
        _nombreController.text.isEmpty ||
        _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Nombre, Email y Contraseña son obligatorios")),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      UserCredential userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'nombre': _nombreController.text.trim(),
        'email': _emailController.text.trim(),
        'telefono': _fullPhoneNumber,
        'pais': _selectedPais,
        'camino': _selectedCamino,
        'rol': _selectedRole,
        'fechaRegistro': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        context.go('/home');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      appBar: AppBar(
        title: const Text("NUEVO PEREGRINO",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          children: [
            const Icon(Icons.person_add_alt_1, size: 80, color: primaryColor),
            const SizedBox(height: 20),
            _buildInput(
                controller: _nombreController,
                hint: "Nombre completo",
                icon: Icons.badge_outlined),
            const SizedBox(height: 15),
            _buildInput(
                controller: _emailController,
                hint: "Tu email",
                icon: Icons.email_outlined),
            const SizedBox(height: 15),
            _buildInput(
              controller: _passwordController,
              hint: "Crea una contraseña",
              icon: Icons.lock_outline,
              obscure: _obscurePassword,
              suffix: IconButton(
                icon: Icon(
                    _obscurePassword ? Icons.visibility : Icons.visibility_off),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            const SizedBox(height: 15),
            IntlPhoneField(
              decoration: InputDecoration(
                hintText: 'Tu móvil',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none),
              ),
              initialCountryCode: 'ES',
              onChanged: (phone) => _fullPhoneNumber = phone.completeNumber,
            ),
            const SizedBox(height: 10),
            _buildDropdownWrapper(
              child: DropdownButton<String>(
                value: _selectedCamino,
                isExpanded: true,
                underline: const SizedBox(),
                items: _caminos
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCamino = v!),
              ),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _isLoading ? null : _register,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 60),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("UNIRSE AL CAMINO",
                      style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // AHORA ESTE MÉTODO SÍ RECONOCE 'primaryColor'
  Widget _buildInput(
      {required TextEditingController controller,
      required String hint,
      required IconData icon,
      bool obscure = false,
      Widget? suffix}) {
    return Container(
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10)
          ]),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: primaryColor),
            suffixIcon: suffix,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 20)),
      ),
    );
  }

  Widget _buildDropdownWrapper({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10)
          ]),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: child,
    );
  }
}
