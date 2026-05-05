// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/features/auth/presentation/pages/register_page.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

/// [RegisterPage] es el componente de entrada para nuevos usuarios.
/// Implementa un flujo de registro vinculado a Firebase Auth y Firestore,
/// con captura de datos biométricos (imagen).
/// ACTUALIZACIÓN v2.50: Se elimina la selección de ruta inicial para obligar
/// la elección dinámica en la ficha del peregrino.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  // --- PALETA DE COLORES OFICIAL ---
  static const Color azulOficial = Color(0xFF041E42);
  static const Color azulDeep = Color(0xFF021126);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color cremaFondo = Color(0xFFFDFCF0);
  static const Color grisInput = Color(0xFFF7F7F7);

  // --- CONTROLADORES ---
  final _emailController = TextEditingController();
  final _passController = TextEditingController();
  final _confirmPassController = TextEditingController();
  final _nameController = TextEditingController();

  // --- ESTADO LOCAL ---
  File? _profileImage;
  bool _isLoading = false;
  String _phoneNumber = "";
  String _isoCountryCode = "ES";
  String _genero = 'm';

  bool _obscurePass = true;
  bool _obscureConfirm = true;

  /// Gestiona la selección de imágenes desde cámara o galería.
  Future<void> _pickImage(ImageSource source) async {
    final picked =
        await ImagePicker().pickImage(source: source, imageQuality: 50);
    if (picked != null) {
      setState(() => _profileImage = File(picked.path));
      HapticFeedback.lightImpact();
    }
  }

  /// Lógica principal de registro.
  /// 1. Valida coherencia de credenciales.
  /// 2. Crea el usuario en Firebase Auth.
  /// 3. Persiste el perfil en Firestore y redirige a /profile.
  Future<void> _register() async {
    if (_passController.text != _confirmPassController.text) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Las contraseñas no coinciden"),
          behavior: SnackBarBehavior.floating));
      return;
    }
    if (_nameController.text.isEmpty || _emailController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Rellena nombre y correo"),
          behavior: SnackBarBehavior.floating));
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isLoading = true);
    try {
      // Registro en Firebase Authentication
      UserCredential userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
              email: _emailController.text.trim(),
              password: _passController.text.trim());

      // Persistencia en Cloud Firestore - El caminoActual se inicializa vacío.
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'nombre': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'telefono': _phoneNumber,
        'nacionalidad': _isoCountryCode,
        'caminoActual': "", // Obligatorio elegir en el perfil
        'genero': _genero,
        'enCamino': false,
        'fechaRegistro': FieldValue.serverTimestamp(),
      });

      if (mounted) context.go('/profile');
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cremaFondo,
      body: Stack(
        children: [
          Positioned(
            bottom: -50,
            right: -50,
            child: Opacity(
              opacity: 0.04,
              child: Image.asset('assets/images/concha.png', width: 350),
            ),
          ),
          CustomScrollView(
            slivers: [
              _buildAppBar(),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
                  child: Column(
                    children: [
                      _buildWelcomeBlock(),
                      const SizedBox(height: 30),
                      _buildCardBlock(
                        children: [
                          _buildAvatarSection(),
                          const SizedBox(height: 24),
                          _buildGenderSelector(),
                        ],
                      ),
                      _buildCardBlock(
                        title: "Tus datos",
                        children: [
                          _buildInput(_nameController, "Nombre y Apellidos",
                              Icons.person_outline),
                          const SizedBox(height: 16),
                          _buildInput(_emailController, "Correo Electrónico",
                              Icons.email_outlined),
                          const SizedBox(height: 16),
                          _buildPhoneInput(),
                        ],
                      ),
                      _buildCardBlock(
                        title: "Seguridad",
                        children: [
                          _buildInput(
                              _passController, "Contraseña", Icons.lock_outline,
                              obscure: _obscurePass,
                              suffix: IconButton(
                                  icon: Icon(
                                      _obscurePass
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      size: 20),
                                  onPressed: () => setState(
                                      () => _obscurePass = !_obscurePass))),
                          const SizedBox(height: 16),
                          _buildInput(_confirmPassController,
                              "Repetir Contraseña", Icons.lock_reset,
                              obscure: _obscureConfirm,
                              suffix: IconButton(
                                  icon: Icon(
                                      _obscureConfirm
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      size: 20),
                                  onPressed: () => setState(() =>
                                      _obscureConfirm = !_obscureConfirm))),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildRegisterButton(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 80,
      backgroundColor: azulOficial,
      elevation: 0,
      pinned: true,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new,
            color: amarilloOficial, size: 20),
        onPressed: () => context.pop(),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [azulDeep, azulOficial],
            ),
          ),
        ),
      ),
      centerTitle: true,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/images/concha.png', height: 22),
          const SizedBox(width: 12),
          const Text("REGISTRO",
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 2)),
        ],
      ),
    );
  }

  Widget _buildWelcomeBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        const Text("Empieza tu Camino",
            style: TextStyle(
                color: azulOficial,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5)),
        const SizedBox(height: 4),
        Text("Crea tu perfil de peregrino para comenzar la aventura.",
            style: TextStyle(
                color: azulOficial.withOpacity(0.6),
                fontSize: 14,
                fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildCardBlock({String? title, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 20,
              offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(title.toUpperCase(),
                style: const TextStyle(
                    color: azulOficial,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5)),
            const SizedBox(height: 20),
          ],
          ...children,
        ],
      ),
    );
  }

  Widget _buildAvatarSection() {
    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: _showImagePicker,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: amarilloOficial, width: 3),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.1), blurRadius: 10)
                    ],
                  ),
                  child: CircleAvatar(
                    radius: 55,
                    backgroundColor: grisInput,
                    backgroundImage: _profileImage != null
                        ? FileImage(_profileImage!)
                        : null,
                    child: _profileImage == null
                        ? const Icon(Icons.person_add_rounded,
                            size: 40, color: Colors.grey)
                        : null,
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                        color: azulOficial, shape: BoxShape.circle),
                    child: const Icon(Icons.camera_alt,
                        color: amarilloOficial, size: 18),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text("Añade tu foto",
              style: TextStyle(
                  color: azulOficial.withOpacity(0.5),
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  void _showImagePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Wrap(children: [
            ListTile(
                leading:
                    const Icon(Icons.camera_alt_rounded, color: azulOficial),
                title: const Text('Hacer una foto',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                }),
            ListTile(
                leading:
                    const Icon(Icons.photo_library_rounded, color: azulOficial),
                title: const Text('Elegir de la galería',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                }),
          ]),
        ),
      ),
    );
  }

  Widget _buildGenderSelector() {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: grisInput,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          _genderPill("m", "PEREGRINO", Icons.male_rounded),
          _genderPill("f", "PEREGRINA", Icons.female_rounded),
        ],
      ),
    );
  }

  Widget _genderPill(String code, String label, IconData icon) {
    bool isSelected = _genero == code;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _genero = code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? azulOficial : Colors.transparent,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  color: isSelected
                      ? amarilloOficial
                      : azulOficial.withOpacity(0.4),
                  size: 18),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : azulOficial.withOpacity(0.4),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInput(
      TextEditingController controller, String hint, IconData icon,
      {bool obscure = false, Widget? suffix}) {
    return Container(
      decoration: BoxDecoration(
        color: grisInput,
        borderRadius: BorderRadius.circular(20),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(
            color: azulOficial, fontWeight: FontWeight.bold, fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
              color: azulOficial.withOpacity(0.3),
              fontSize: 14,
              fontWeight: FontWeight.w500),
          prefixIcon: Icon(icon, color: azulOficial.withOpacity(0.5), size: 20),
          suffixIcon: suffix,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        ),
      ),
    );
  }

  Widget _buildPhoneInput() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: grisInput,
        borderRadius: BorderRadius.circular(20),
      ),
      child: IntlPhoneField(
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(
            color: azulOficial, fontWeight: FontWeight.bold, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Teléfono móvil',
          hintStyle: TextStyle(
              color: azulOficial.withOpacity(0.3),
              fontSize: 14,
              fontWeight: FontWeight.w500),
          border: InputBorder.none,
          counterText: "",
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        initialCountryCode: 'ES',
        onChanged: (phone) {
          _phoneNumber = phone.completeNumber;
          _isoCountryCode = phone.countryISOCode;
        },
      ),
    );
  }

  Widget _buildRegisterButton() {
    return Container(
      width: double.infinity,
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
              color: azulOficial.withOpacity(0.3),
              blurRadius: 15,
              offset: const Offset(0, 8)),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _register,
        style: ElevatedButton.styleFrom(
          backgroundColor: azulOficial,
          foregroundColor: amarilloOficial,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          elevation: 0,
        ),
        child: _isLoading
            ? const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(
                    color: amarilloOficial, strokeWidth: 3))
            : const Text("INICIAR MI CAMINO",
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    letterSpacing: 1.5)),
      ),
    );
  }
}
