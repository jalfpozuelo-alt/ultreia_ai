import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart'; // <--- Crucial para el salto a la Home

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  // --- LÓGICA DE ACCESO AL CAMINO ---
  Future<void> _signIn() async {
    // Validamos que no haya campos vacíos
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Indica tus credenciales de peregrino")),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. Intentamos entrar en Firebase
      debugPrint(
          "--- Intentando entrar con: ${_emailController.text.trim()} ---");
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // 2. ¡ÉXITO! Navegamos a la Home
      // Usamos context.go porque es una ruta principal
      if (mounted) {
        debugPrint("✅ Usuario reconocido. Entrando en el Camino...");
        context.go('/home');
      }
    } on FirebaseAuthException catch (e) {
      // Captura de errores específicos de Firebase
      String errorMsg = "El Camino aún no reconoce estas credenciales";

      if (e.code == 'user-not-found') {
        errorMsg = "Este peregrino no está registrado.";
      } else if (e.code == 'wrong-password') {
        errorMsg = "La clave secreta no es correcta.";
      } else if (e.code == 'invalid-email') {
        errorMsg = "El formato del correo es incorrecto.";
      } else if (e.code == 'network-request-failed') {
        errorMsg = "Sin conexión a Internet.";
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: const Color(0xFF8B0000), // Rojo institucional
          ),
        );
      }
    } catch (e) {
      // Si ocurre el error de 'PigeonUserDetails', forzamos la entrada
      if (e.toString().contains('PigeonUserDetails')) {
        debugPrint("⚠️ Ignorando error de casting interno. Navegando...");
        if (mounted) context.go('/home');
      } else {
        debugPrint("🚨 ERROR INESPERADO: $e");
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const colorFondo = Color(0xFFFDF5E6);
    const colorPrimario = Color(0xFF003366);

    return Scaffold(
      backgroundColor: colorFondo,
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            colors: [Colors.white.withOpacity(0.5), colorFondo],
            radius: 1.5,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 40.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 30),
                // Logo con la Concha
                Hero(
                  tag: 'logo',
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: colorPrimario.withOpacity(0.1),
                          blurRadius: 40,
                          spreadRadius: 10,
                        )
                      ],
                    ),
                    child: Image.asset('assets/images/concha.png', height: 130),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  "ULTREIA AI",
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    color: colorPrimario,
                    letterSpacing: 4,
                  ),
                ),
                const Text(
                  "SIENTE EL CAMINO",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: colorPrimario,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2.5,
                  ),
                ),
                const SizedBox(height: 50),

                // Campo de Email
                _buildModernInput(
                  controller: _emailController,
                  hint: "Tu correo electrónico",
                  icon: Icons.alternate_email,
                ),
                const SizedBox(height: 15),

                // Campo de Password
                _buildModernInput(
                  controller: _passwordController,
                  hint: "Tu clave secreta",
                  icon: Icons.fingerprint,
                  obscure: _obscurePassword,
                  suffix: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: colorPrimario.withOpacity(0.5),
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                const SizedBox(height: 35),

                // Botón Principal
                SizedBox(
                  width: double.infinity,
                  height: 65,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _signIn,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorPrimario,
                      foregroundColor: Colors.white,
                      elevation: 10,
                      shadowColor: colorPrimario.withOpacity(0.4),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25)),
                    ),
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            "RETOMAR EL CAMINO",
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5),
                          ),
                  ),
                ),
                const SizedBox(height: 25),

                // Link a Registro
                TextButton(
                  onPressed: () => context.push('/register'),
                  child: RichText(
                    text: const TextSpan(
                      style: TextStyle(color: colorPrimario, fontSize: 16),
                      children: [
                        TextSpan(text: "¿Nuevo peregrino? "),
                        TextSpan(
                          text: "Obtén tu acceso",
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.underline),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 60),

                // Flecha amarilla al fondo
                Image.asset('assets/images/flecha.png', height: 70),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffix,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 15,
              offset: const Offset(0, 8))
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(icon, color: const Color(0xFF003366)),
          suffixIcon: suffix,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 22),
        ),
      ),
    );
  }
}
