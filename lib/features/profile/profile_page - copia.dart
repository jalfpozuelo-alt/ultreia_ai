// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/features/profile/profile_page.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:flutter/services.dart';
import 'mapas_gestion_page.dart'; // Importación vital para la navegación

/**
 * ############################################################################
 * MÓDULO: ProfilePage - Excelencia en Identidad (v3.7 - ANTI-FLICKER)
 * ############################################################################
 * - UI ELEGANTE: Separación total de la gestión de mapas pesados.
 * - ESTABILIDAD: Eliminación de lógicas asíncronas que causaban parpadeos.
 * ############################################################################
 */

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // --- PALETA DE COLORES OFICIAL ---
  static const Color azulOficial = Color(0xFF041E42);
  static const Color azulDeep = Color(0xFF021126);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color cremaFondo = Color(0xFFFDFCF0);
  static const Color grisSuave = Color(0xFFF7F8FA);
  static const Color rojoAlerta = Color(0xFFE53935);

  // --- CONTROLADORES ---
  final _nombreController = TextEditingController();
  final _passController = TextEditingController();
  final _phoneController = TextEditingController();

  // --- ESTADO ---
  String? _selectedCamino;
  String? _fotoUrlActual;
  String _isoCode = 'ES';
  String _fullPhoneNumber = "";
  String _genero = 'h';
  bool _visibleEnMapa = true;
  bool _loading = false;
  bool _obscurePass = true;

  List<String> _caminosFirebase = [];

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  Future<void> _cargarPerfil() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _loading = true);
    try {
      // Cargar lista de rutas para el selector
      final caminosSnap =
          await FirebaseFirestore.instance.collection('listaCaminos').get();
      _caminosFirebase = caminosSnap.docs
          .map((doc) => doc.data()['camino'] as String)
          .toList();

      // Cargar datos específicos del usuario
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        setState(() {
          _nombreController.text = data['nombre'] ?? '';
          _selectedCamino = data['caminoActual'];
          _fotoUrlActual = data['fotoUrl'];
          _fullPhoneNumber = data['telefono'] ?? '';
          _isoCode = data['nacionalidad'] ?? 'ES';
          _genero = data['genero'] ?? 'h';
          _visibleEnMapa = data['mostrarEnMapa'] ?? true;
          if (_fullPhoneNumber.isNotEmpty) {
            _phoneController.text = data['numeroSolo'] ?? "";
          }
        });
      }
    } catch (e) {
      debugPrint("Error inicializando perfil: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _guardarPerfil() async {
    if (_selectedCamino == null || _selectedCamino!.isEmpty) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("¡ATENCIÓN! Selecciona un camino."),
        backgroundColor: rojoAlerta,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }

    setState(() => _loading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({
          'nombre': _nombreController.text,
          'caminoActual': _selectedCamino,
          'telefono': _fullPhoneNumber,
          'numeroSolo': _phoneController.text,
          'nacionalidad': _isoCode,
          'genero': _genero,
          'mostrarEnMapa': _visibleEnMapa,
        });

        if (_passController.text.isNotEmpty) {
          await user.updatePassword(_passController.text);
        }

        // Actualizar el manager de rutas global
        await CaminoManager().cambiarCamino(_selectedCamino!);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Perfil actualizado con éxito"),
              backgroundColor: azulOficial));
        }
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedCamino != null && _selectedCamino!.isNotEmpty,
      child: Scaffold(
        backgroundColor: cremaFondo,
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: azulOficial))
            : SafeArea(
                top: false,
                child: Column(
                  children: [
                    _buildCompactHeader(),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 15),
                        child: Column(
                          children: [
                            // SECCIÓN 1: DATOS PERSONALES
                            _buildSectionCard(
                              title: "Identidad del Peregrino",
                              icon: Icons.badge_outlined,
                              children: [
                                _buildInput(_nombreController,
                                    "Nombre completo", Icons.person_outline),
                                const SizedBox(height: 10),
                                _buildPhoneInput(),
                                const SizedBox(height: 10),
                                _buildGeneroToggle(),
                              ],
                            ),

                            // SECCIÓN 2: GESTIÓN DE MAPAS (EL LANZADOR)
                            _buildSectionCard(
                              title: "Cartografía Offline",
                              icon: Icons.map_outlined,
                              children: [
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const CircleAvatar(
                                    backgroundColor: grisSuave,
                                    child: Icon(Icons.download_for_offline,
                                        color: azulOficial),
                                  ),
                                  title: const Text("Gestión de Mapas",
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: azulOficial)),
                                  subtitle: const Text(
                                      "Descarga el mapa base de España (1.25 GB)",
                                      style: TextStyle(fontSize: 11)),
                                  trailing: const Icon(Icons.arrow_forward_ios,
                                      size: 16, color: azulOficial),
                                  onTap: () {
                                    // Navegamos a la página que creamos para evitar parpadeos
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (context) =>
                                              const MapasGestionPage()),
                                    );
                                  },
                                ),
                              ],
                            ),

                            // SECCIÓN 3: CONFIGURACIÓN DE RUTA
                            _buildSectionCard(
                              title: "Ruta y Privacidad",
                              icon: Icons.settings_outlined,
                              children: [
                                _buildCaminoDropdown(),
                                const SizedBox(height: 10),
                                _buildVisibilidadToggle(),
                              ],
                            ),

                            // SECCIÓN 4: SEGURIDAD
                            _buildSectionCard(
                              title: "Seguridad",
                              icon: Icons.lock_outline,
                              children: [
                                _buildInput(_passController,
                                    "Actualizar contraseña", Icons.key_outlined,
                                    isPass: true),
                              ],
                            ),

                            const SizedBox(height: 20),
                            _buildSaveButton(),
                            const SizedBox(height: 30),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  // --- COMPONENTES UI AUXILIARES ---

  Widget _buildCompactHeader() {
    return Container(
      height: 200,
      width: double.infinity,
      decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [azulDeep, azulOficial])),
      child: Stack(
        children: [
          Positioned(
              top: 50,
              right: 15,
              child: Row(children: [
                IconButton(
                    icon: const Icon(Icons.qr_code_scanner,
                        color: amarilloOficial, size: 28),
                    onPressed: _mostrarQR),
                IconButton(
                    icon:
                        const Icon(Icons.logout_rounded, color: Colors.white70),
                    onPressed: _logout),
              ])),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildHeaderAvatar(),
                const SizedBox(height: 10),
                Text(
                    _nombreController.text.isEmpty
                        ? "Peregrino"
                        : _nombreController.text,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                Text(_selectedCamino ?? "RUTA NO SELECCIONADA",
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.6), fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderAvatar() {
    return CircleAvatar(
        radius: 40,
        backgroundColor: amarilloOficial,
        backgroundImage:
            _fotoUrlActual != null ? NetworkImage(_fotoUrlActual!) : null,
        child: _fotoUrlActual == null
            ? const Icon(Icons.person, size: 40, color: azulOficial)
            : null);
  }

  Widget _buildSectionCard(
      {required String title,
      required IconData icon,
      required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(15),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10)
          ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: azulOficial),
          const SizedBox(width: 8),
          Text(title.toUpperCase(),
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1))
        ]),
        const SizedBox(height: 12),
        ...children,
      ]),
    );
  }

  Widget _buildInput(TextEditingController ctrl, String label, IconData icon,
      {bool isPass = false}) {
    return TextField(
      controller: ctrl,
      obscureText: isPass ? _obscurePass : false,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: label,
        filled: true,
        fillColor: grisSuave,
        prefixIcon: Icon(icon, size: 18, color: azulOficial),
        suffixIcon: isPass
            ? IconButton(
                icon: Icon(
                    _obscurePass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscurePass = !_obscurePass))
            : null,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.all(12),
      ),
    );
  }

  Widget _buildPhoneInput() {
    return IntlPhoneField(
      controller: _phoneController,
      initialCountryCode: _isoCode,
      decoration: InputDecoration(
          hintText: 'Teléfono',
          filled: true,
          fillColor: grisSuave,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide.none)),
      onChanged: (phone) {
        _fullPhoneNumber = phone.completeNumber;
        _isoCode = phone.countryISOCode;
      },
    );
  }

  Widget _buildCaminoDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          color: grisSuave, borderRadius: BorderRadius.circular(8)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: (_selectedCamino != null &&
                  _caminosFirebase.contains(_selectedCamino))
              ? _selectedCamino
              : null,
          isExpanded: true,
          items: _caminosFirebase
              .map((c) => DropdownMenuItem(
                  value: c,
                  child: Text(c, style: const TextStyle(fontSize: 14))))
              .toList(),
          onChanged: (v) => setState(() => _selectedCamino = v),
        ),
      ),
    );
  }

  Widget _buildVisibilidadToggle() {
    return SwitchListTile.adaptive(
      title: const Text("Visible en el mapa", style: TextStyle(fontSize: 14)),
      activeColor: azulOficial,
      value: _visibleEnMapa,
      onChanged: (v) => setState(() => _visibleEnMapa = v),
    );
  }

  Widget _buildGeneroToggle() {
    return Row(children: [
      Expanded(child: _generoButton("PEREGRINO", 'h')),
      const SizedBox(width: 10),
      Expanded(child: _generoButton("PEREGRINA", 'm')),
    ]);
  }

  Widget _generoButton(String label, String code) {
    bool isSel = _genero == code;
    return ElevatedButton(
      onPressed: () => setState(() => _genero = code),
      style: ElevatedButton.styleFrom(
          backgroundColor: isSel ? azulOficial : grisSuave,
          foregroundColor: isSel ? amarilloOficial : azulOficial,
          elevation: 0),
      child: Text(label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
            onPressed: _guardarPerfil,
            style: ElevatedButton.styleFrom(
                backgroundColor: amarilloOficial,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25))),
            child: const Text("GUARDAR CAMBIOS",
                style: TextStyle(
                    color: azulOficial, fontWeight: FontWeight.bold))));
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) context.go('/login');
  }

  void _mostrarQR() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    showDialog(
        context: context,
        builder: (_) => AlertDialog(
              title: const Text("Credencial Digital",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: azulOficial, fontWeight: FontWeight.bold)),
              content: SizedBox(
                  width: 200,
                  height: 200,
                  child: QrImageView(
                      data: user.uid, version: QrVersions.auto, size: 200.0)),
            ));
  }
}
