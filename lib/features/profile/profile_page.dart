// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/features/profile/profile_page.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:flutter/services.dart';
import 'mapas_gestion_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const Color azulOficial = Color(0xFF041E42);
  static const Color azulDeep = Color(0xFF021126);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color cremaFondo = Color(0xFFFDFCF0);
  static const Color grisSuave = Color(0xFFF7F8FA);

  final _nombreController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passController = TextEditingController();

  String? _selectedCamino;
  String? _fotoUrlActual;
  String _isoCode = 'ES';
  String _fullPhoneNumber = "";
  String _genero = 'M';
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
      final caminosSnap =
          await FirebaseFirestore.instance.collection('listaCaminos').get();
      _caminosFirebase = caminosSnap.docs
          .map((doc) => doc.data()['camino'] as String)
          .toList();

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
          // Aseguramos que el estado del botón se refresque correctamente
          _genero = (data['genero'] == 'F') ? 'F' : 'M';
          _visibleEnMapa = data['mostrarEnMapa'] ?? true;
          _phoneController.text = data['numeroSolo'] ?? "";
        });
      }
    } catch (e) {
      debugPrint("Error al cargar: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Genera el contenido del QR en formato VCard con el cambio solicitado
  String _generarVCard() {
    return "BEGIN:VCARD\n"
        "VERSION:3.0\n"
        "FN:${_nombreController.text}\n"
        "TEL;TYPE=CELL:${_fullPhoneNumber}\n"
        "NOTE:Nos conocimos en: ${_selectedCamino ?? 'El Camino'}\n"
        "END:VCARD";
  }

  Future<void> _seleccionarImagen(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source, imageQuality: 50);
    if (pickedFile == null) return;

    setState(() => _loading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final ref = FirebaseStorage.instance
          .ref()
          .child('user_photos')
          .child('${user.uid}.jpg');
      await ref.putFile(File(pickedFile.path));
      final url = await ref.getDownloadURL();
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'fotoUrl': url});
      setState(() => _fotoUrlActual = url);
    } catch (e) {
      debugPrint("Error imagen: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _mostrarOpcionesFoto() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera, color: azulOficial),
              title: const Text('Cámara'),
              onTap: () {
                Navigator.pop(context);
                _seleccionarImagen(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: azulOficial),
              title: const Text('Galería'),
              onTap: () {
                Navigator.pop(context);
                _seleccionarImagen(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _guardarPerfil() async {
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
        if (_passController.text.isNotEmpty)
          await user.updatePassword(_passController.text);
        if (_selectedCamino != null)
          await CaminoManager().cambiarCamino(_selectedCamino!);

        HapticFeedback.mediumImpact();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Perfil actualizado"),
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
    return Scaffold(
      backgroundColor: cremaFondo,
      extendBodyBehindAppBar: true,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: azulOficial))
          : SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeaderCompacto(),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSection([
                          _buildInput(_nombreController, "Nombre",
                              Icons.person_outline),
                          const SizedBox(height: 10),
                          _buildPhoneInput(),
                          const SizedBox(height: 10),
                          _buildGeneroToggle(),
                        ]),
                        _buildSection([
                          _buildCaminoDropdown(),
                          _buildVisibilidadToggle(),
                        ]),
                        _buildSection([
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            leading: const Icon(Icons.map_outlined,
                                color: azulOficial, size: 20),
                            title: const Text("Gestión de Mapas Offline",
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: azulOficial)),
                            trailing: const Icon(Icons.arrow_forward_ios,
                                size: 14, color: azulOficial),
                            onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) =>
                                        const MapasGestionPage())),
                          ),
                        ]),
                        _buildSection([
                          _buildInput(_passController, "Nueva Contraseña",
                              Icons.lock_outline,
                              isPass: true),
                        ]),
                        const SizedBox(height: 15),
                        _buildSaveButton(),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildHeaderCompacto() {
    String articulo = _genero == 'M' ? 'DEL' : 'DE LA';
    String sustantivo = _genero == 'M' ? 'PEREGRINO' : 'PEREGRINA';

    return Container(
      padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 8,
          bottom: 12,
          left: 16,
          right: 8),
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [azulDeep, azulOficial]),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: _mostrarOpcionesFoto,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: amarilloOficial,
                  backgroundImage: _fotoUrlActual != null
                      ? NetworkImage(_fotoUrlActual!)
                      : null,
                  child: _fotoUrlActual == null
                      ? const Icon(Icons.person, size: 28, color: azulOficial)
                      : null,
                ),
                const CircleAvatar(
                    radius: 9,
                    backgroundColor: azulOficial,
                    child: Icon(Icons.edit, size: 10, color: Colors.white)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("FICHA $articulo",
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.w300,
                      letterSpacing: 1.2)),
              Text(sustantivo,
                  style: const TextStyle(
                      color: amarilloOficial,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8)),
            ],
          ),
          const Spacer(),
          IconButton(
              icon:
                  const Icon(Icons.qr_code_2, color: amarilloOficial, size: 26),
              onPressed: () {
                showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text("Credencial Digital",
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: azulOficial,
                                    fontSize: 18)),
                            const SizedBox(height: 15),
                            QrImageView(
                              data: _generarVCard(),
                              size: 200,
                              foregroundColor: azulOficial,
                            ),
                            const SizedBox(height: 10),
                            const Text("Escanea para guardar contacto",
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey)),
                          ],
                        )));
              }),
          const SizedBox(width: 12),
          IconButton(
              icon: const Icon(Icons.logout, color: Colors.white70, size: 24),
              onPressed: () => FirebaseAuth.instance
                  .signOut()
                  .then((_) => context.go('/login'))),
        ],
      ),
    );
  }

  Widget _buildSection(List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 4)
          ]),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children),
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
        prefixIcon: Icon(icon, size: 20, color: azulOficial),
        suffixIcon: isPass
            ? IconButton(
                icon: Icon(
                    _obscurePass ? Icons.visibility_off : Icons.visibility,
                    size: 20,
                    color: azulOficial),
                onPressed: () => setState(() => _obscurePass = !_obscurePass))
            : null,
        filled: true,
        fillColor: grisSuave,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      ),
    );
  }

  Widget _buildPhoneInput() {
    return IntlPhoneField(
      controller: _phoneController,
      initialCountryCode: _isoCode,
      showCountryFlag: true,
      showDropdownIcon: false,
      disableLengthCheck: true,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Teléfono',
        filled: true,
        fillColor: grisSuave,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      ),
      onChanged: (phone) {
        _fullPhoneNumber = phone.completeNumber;
        _isoCode = phone.countryISOCode;
      },
    );
  }

  Widget _buildGeneroToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: _btnGen("PEREGRINO", 'M')),
        const SizedBox(width: 8),
        Expanded(child: _btnGen("PEREGRINA", 'F')),
      ]),
    );
  }

  Widget _btnGen(String label, String code) {
    bool sel = _genero == code;
    return ElevatedButton(
      onPressed: () => setState(() => _genero = code),
      style: ElevatedButton.styleFrom(
          backgroundColor: sel ? azulOficial : grisSuave,
          foregroundColor: sel ? amarilloOficial : azulOficial,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 8),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
      child: Text(label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildCaminoDropdown() {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        alignment: AlignmentDirectional.centerStart,
        value: (_selectedCamino != null &&
                _caminosFirebase.contains(_selectedCamino))
            ? _selectedCamino
            : null,
        isExpanded: true,
        icon: const Icon(Icons.arrow_drop_down, color: azulOficial),
        hint: const Text("Seleccionar Camino",
            style: TextStyle(fontSize: 14, color: azulOficial)),
        items: _caminosFirebase
            .map((c) => DropdownMenuItem(
                value: c, child: Text(c, style: const TextStyle(fontSize: 14))))
            .toList(),
        onChanged: (v) => setState(() => _selectedCamino = v),
      ),
    );
  }

  Widget _buildVisibilidadToggle() {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: const Text("Visible en el mapa",
          style: TextStyle(fontSize: 14, color: azulOficial)),
      activeColor: azulOficial,
      value: _visibleEnMapa,
      onChanged: (v) => setState(() => _visibleEnMapa = v),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
            onPressed: _guardarPerfil,
            style: ElevatedButton.styleFrom(
                backgroundColor: amarilloOficial,
                elevation: 2,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
            child: const Text("GUARDAR CAMBIOS",
                style: TextStyle(
                    color: azulOficial,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1))));
  }
}
