// PATH: lib/features/auth/presentation/pages/login_page.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // AÑADIDO
import 'package:go_router/go_router.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart'; // AÑADIDO

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const Color azulOficial = Color(0xFF041E42);
  static const Color azulDeep = Color(0xFF021126);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color cremaFondo = Color(0xFFFDFCF0);
  static const Color grisInput = Color(0xFFF7F7F7);

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _storage = const FlutterSecureStorage();
  final AudioPlayer _audioPlayer = AudioPlayer(); // AÑADIDO

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadSavedCredentials() async {
    String? email = await _storage.read(key: "user_email");
    String? pass = await _storage.read(key: "user_pass");
    if (email != null && pass != null && mounted) {
      setState(() {
        _emailController.text = email;
        _passwordController.text = pass;
        _rememberMe = true;
      });
    }
  }

  // ================= BIENVENIDA Y REDIRECCIÓN (NUEVO) =================

  void _mostrarBienvenidaYPerfil(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: azulOficial,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text("¡BIENVENIDO PEREGRINO!",
            style: TextStyle(
                color: amarilloOficial,
                fontWeight: FontWeight.bold,
                fontSize: 18)),
        content: const Text(
          "Para que tu experiencia sea perfecta, vamos a revisar tu información antes de empezar el Camino.",
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final uid = FirebaseAuth.instance.currentUser?.uid;
              if (uid != null) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .update({'esNuevo': false});
              }

              try {
                _audioPlayer.play(AssetSource('sounds/campana.mp3'));
              } catch (_) {}

              Navigator.pop(context);
              context.push('/profile');
            },
            child: const Text("VAMOS A MI PERFIL",
                style: TextStyle(
                    color: amarilloOficial, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ================= AUTENTICACIÓN SOCIAL (CORREGIDO) =================

  Future<void> _loginWithGoogle() async {
    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();
    try {
      final GoogleSignIn googleService = GoogleSignIn();
      final GoogleSignInAccount? googleUser = await googleService.signIn();

      if (googleUser == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final User? user = userCredential.user;

      if (user != null) {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

        if (!userDoc.exists) {
          // Registro de nuevo usuario
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .set({
            'nombre': user.displayName ?? "Peregrino",
            'email': user.email,
            'fotoUrl': user.photoURL,
            'enCamino': false,
            'esNuevo': true,
            'caminoActual': "Camino de Uclés",
            'fechaRegistro': FieldValue.serverTimestamp(),
          });
          if (mounted) _mostrarBienvenidaYPerfil(context);
        } else {
          // Usuario existente
          if (mounted) context.go('/home');
        }
      }
    } catch (e) {
      _showError("Error con Google: Verifica tu conexión");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ================= LÓGICA DE LOGIN ESTÁNDAR (CON CHECK DE NUEVO) =================

  Future<void> _login() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      _showError("Por favor, rellena todos los campos");
      return;
    }

    setState(() => _isLoading = true);
    try {
      final UserCredential cred =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      if (_rememberMe) {
        await _storage.write(key: "user_email", value: _emailController.text);
        await _storage.write(key: "user_pass", value: _passwordController.text);
      }

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(cred.user!.uid)
          .get();

      if (mounted) {
        if (userDoc.exists && (userDoc.data()?['esNuevo'] ?? false)) {
          _mostrarBienvenidaYPerfil(context);
        } else {
          context.go('/home');
        }
      }
    } on FirebaseAuthException catch (e) {
      String msg = e.code == 'user-not-found'
          ? "Peregrino no encontrado"
          : e.code == 'wrong-password'
              ? "Contraseña incorrecta"
              : "Error al entrar";
      _showError(msg);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ... (Resto de métodos _showError, _recuperarPassword y build permanecen igual)

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _recuperarPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showError("Escribe tu email para la recuperación");
      return;
    }
    try {
      await FirebaseAuth.instance.setLanguageCode("es");
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Enlace enviado. Revisa tu email."),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating),
        );
      }
    } catch (e) {
      _showError(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cremaFondo,
      body: Stack(
        children: [
          Positioned(
            top: -50,
            left: -50,
            child: Opacity(
              opacity: 0.04,
              child: Image.asset('assets/images/concha.png', width: 300),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 40),
                  _buildHeader(),
                  const SizedBox(height: 40),
                  _buildInput(_emailController, "Correo electrónico",
                      Icons.email_outlined),
                  const SizedBox(height: 16),
                  _buildInput(
                    _passwordController,
                    "Contraseña",
                    Icons.lock_outline,
                    obscure: _obscurePassword,
                    suffix: IconButton(
                      icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: azulOficial.withOpacity(0.5)),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildSettingsRow(),
                  const SizedBox(height: 30),
                  _buildLoginButton(),
                  const SizedBox(height: 30),
                  _buildSocialDivider(),
                  const SizedBox(height: 30),
                  _buildSocialButtons(),
                  const SizedBox(height: 40),
                  _buildRegisterFooter(),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: Image.asset('assets/images/concha.png', height: 80)),
        const SizedBox(height: 24),
        const Text("Bienvenido al Camino",
            style: TextStyle(
                color: azulOficial,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5)),
        const SizedBox(height: 4),
        Text("Tu viaje comienza aquí. Retoma tu ruta.",
            style: TextStyle(
                color: azulOficial.withOpacity(0.6),
                fontSize: 16,
                fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildSettingsRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Transform.scale(
              scale: 0.8,
              child: Switch.adaptive(
                value: _rememberMe,
                activeColor: azulOficial,
                onChanged: (v) => setState(() => _rememberMe = v),
              ),
            ),
            const Text("Recordar",
                style: TextStyle(
                    color: azulOficial,
                    fontWeight: FontWeight.bold,
                    fontSize: 13)),
          ],
        ),
        TextButton(
          onPressed: _recuperarPassword,
          child: const Text("¿Olvidaste tu contraseña?",
              style: TextStyle(
                  color: azulOficial,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline)),
        ),
      ],
    );
  }

  Widget _buildLoginButton() {
    return Container(
      width: double.infinity,
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
              color: azulOficial.withOpacity(0.3),
              blurRadius: 15,
              offset: const Offset(0, 8))
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _login,
        style: ElevatedButton.styleFrom(
          backgroundColor: azulOficial,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          elevation: 0,
        ),
        child: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                    color: amarilloOficial, strokeWidth: 2))
            : const Text("RETOMAR EL CAMINO",
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    letterSpacing: 1.2)),
      ),
    );
  }

  Widget _buildSocialDivider() {
    return Row(
      children: [
        Expanded(
            child: Divider(color: azulOficial.withOpacity(0.1), thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text("O CONTINÚA CON",
              style: TextStyle(
                  color: azulOficial.withOpacity(0.4),
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                  letterSpacing: 1.5)),
        ),
        Expanded(
            child: Divider(color: azulOficial.withOpacity(0.1), thickness: 1)),
      ],
    );
  }

  Widget _buildSocialButtons() {
    return Column(
      children: [
        _buildSocialBtn(
          label: "Continuar con Google",
          iconPath: "assets/images/google_logo.png",
          color: Colors.white,
          textColor: Colors.black87,
          onTap: _loginWithGoogle,
        ),
      ],
    );
  }

  Widget _buildSocialBtn(
      {required String label,
      String? iconPath,
      required Color color,
      required Color textColor,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 55,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(30),
          border:
              color == Colors.white ? Border.all(color: Colors.black12) : null,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (iconPath != null) Image.asset(iconPath, height: 20),
            const SizedBox(width: 12),
            Text(label,
                style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _buildRegisterFooter() {
    return Center(
      child: TextButton(
        onPressed: () => context.push('/register'),
        child: RichText(
          text: const TextSpan(
            style: TextStyle(color: azulOficial, fontSize: 14),
            children: [
              TextSpan(text: "¿Nuevo peregrino? "),
              TextSpan(
                  text: "Empieza aquí",
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      decoration: TextDecoration.underline)),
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
        borderRadius: BorderRadius.circular(22),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(
            color: azulOficial, fontWeight: FontWeight.bold, fontSize: 15),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
              color: azulOficial.withOpacity(0.3), fontWeight: FontWeight.w500),
          prefixIcon: Icon(icon, color: azulOficial.withOpacity(0.5)),
          suffixIcon: suffix,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
        ),
      ),
    );
  }
}
