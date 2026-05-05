// PATH: lib/features/diario/editor_diario_page.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:intl/intl.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:ultreia_ai/widgets/app_button.dart';

class EditorDiarioPage extends StatefulWidget {
  final DocumentSnapshot? entradaExistente;
  final String? etapaSugerida;

  const EditorDiarioPage(
      {super.key, this.entradaExistente, this.etapaSugerida});

  @override
  State<EditorDiarioPage> createState() => _EditorDiarioPageState();
}

class _EditorDiarioPageState extends State<EditorDiarioPage> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _tituloController = TextEditingController();
  final TextEditingController _ubicacionController = TextEditingController();

  DateTime _fechaSeleccionada = DateTime.now();
  File? _imageFile;
  String? _fotoRutaExistente;
  bool _usarGps = true;
  String? _etapaSeleccionada;
  bool _abriendoCamara = false;
  bool _buscandoDireccion = false;

  bool _esModoSello = false;
  bool _yaExistiaESello = false;

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;

  @override
  void initState() {
    super.initState();
    if (widget.entradaExistente != null) {
      final data = widget.entradaExistente!.data() as Map<String, dynamic>;
      _textController.text = data['contenido'] ?? "";
      _ubicacionController.text = data['etapaNombre'] ?? "";
      _tituloController.text = data['tituloPersonalizado'] ?? "";
      _fechaSeleccionada = (data['fecha'] is Timestamp)
          ? (data['fecha'] as Timestamp).toDate()
          : DateTime.now();
      _fotoRutaExistente = data['fotoUrl'];
      _usarGps = data['esGps'] ?? false;
      _esModoSello = data['esSello'] ?? false;
      _yaExistiaESello = _esModoSello;
    } else {
      _obtenerLugarGPS();
    }
  }

  // MÉTODO AÑADIDO: Selector de fecha
  Future<void> _seleccionarFecha(BuildContext context) async {
    if (_yaExistiaESello) return; // Bloquear si es un sello ya verificado

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _fechaSeleccionada,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: Color(0xFF0D3B66)),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _fechaSeleccionada) {
      setState(() => _fechaSeleccionada = picked);
    }
  }

  Future<void> _obtenerLugarGPS() async {
    if (!mounted) return;
    setState(() => _buscandoDireccion = true);
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      List<Placemark> placemarks =
          await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        String direccion = "${place.street ?? ''}, ${place.locality ?? ''}";
        if (mounted) {
          setState(() {
            _ubicacionController.text = direccion;
            if (_esModoSello) _tituloController.text = direccion;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _ubicacionController.text = "Ubicación GPS");
    } finally {
      if (mounted) setState(() => _buscandoDireccion = false);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_abriendoCamara) return;
    setState(() => _abriendoCamara = true);
    try {
      final XFile? image = await ImagePicker()
          .pickImage(source: source, maxWidth: 1200, imageQuality: 70);
      if (image != null) {
        setState(() {
          _imageFile = File(image.path);
          _fotoRutaExistente = null;
        });
      }
    } finally {
      setState(() => _abriendoCamara = false);
    }
  }

  void _escucharVoz() async {
    bool available = await _speech.initialize();
    if (available) {
      setState(() => _isListening = true);
      _speech.listen(onResult: (val) {
        if (val.finalResult) {
          setState(() {
            _textController.text += " ${val.recognizedWords}";
            _isListening = false;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color azul = Color(0xFF0D3B66);
    const Color amarillo = Color(0xFFFFCC00);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F1E1),
      appBar: AppBar(
        title: Text(_esModoSello ? "SELLADO" : "RECUERDO"),
        backgroundColor: azul,
        foregroundColor: Colors.white,
        actions: [
          if (!_yaExistiaESello)
            IconButton(
              icon: const Icon(Icons.check_circle, size: 32, color: amarillo),
              onPressed: () {
                if (_esModoSello &&
                    _imageFile == null &&
                    _fotoRutaExistente == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text("Foto del sello obligatoria")));
                  return;
                }
                Navigator.pop(context, {
                  'contenido': _esModoSello
                      ? "Sellado Credencial"
                      : _textController.text,
                  'tituloPersonalizado': _tituloController.text.trim(),
                  'fecha': _fechaSeleccionada,
                  'etapaNombre': _ubicacionController.text,
                  'imageFile': _imageFile,
                  'fotoUrlExistente': _fotoRutaExistente,
                  'docReference': widget.entradaExistente?.reference,
                  'esGps': _usarGps,
                  'esSello': _esModoSello,
                });
              },
            )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            if (widget.entradaExistente == null) _buildTypeSelector(azul),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildImagePreview(azul),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      _buildDateTile(azul), // Ahora permite edición
                      const SizedBox(height: 8),
                      if (!_esModoSello) _buildGpsManualSelector(azul),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildTitleField(azul),
            const SizedBox(height: 12),
            if (!_esModoSello) ...[
              _usarGps
                  ? _buildLocationDisplay(azul)
                  : _buildEtapaDropdown(azul),
              const SizedBox(height: 12),
              _buildWritingArea(azul),
            ],
            const SizedBox(height: 20),
            _buildActionButtons(azul),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeSelector(Color azul) {
    return Container(
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(15)),
      child: Row(
        children: [
          _typeTab("RECUERDO", Icons.edit_note, !_esModoSello,
              () => setState(() => _esModoSello = false)),
          _typeTab("SELLADO", Icons.qr_code_scanner, _esModoSello, () {
            setState(() => _esModoSello = true);
            _obtenerLugarGPS();
          }),
        ],
      ),
    );
  }

  Widget _typeTab(
      String label, IconData icon, bool active, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF0D3B66) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: active ? Colors.white : Colors.grey),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      color: active ? Colors.white : Colors.grey,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreview(Color azul) {
    ImageProvider? provider;
    if (_imageFile != null)
      provider = FileImage(_imageFile!);
    else if (_fotoRutaExistente != null)
      provider = FileImage(File(_fotoRutaExistente!));

    return Container(
      width: 110,
      height: 110,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        image: provider != null
            ? DecorationImage(image: provider, fit: BoxFit.cover)
            : null,
        border: Border.all(color: azul.withOpacity(0.1)),
      ),
      child: provider == null
          ? const Icon(Icons.camera_enhance, color: Colors.grey, size: 30)
          : null,
    );
  }

  Widget _buildTitleField(Color azul) {
    return TextField(
      controller: _tituloController,
      enabled: !_esModoSello && !_yaExistiaESello,
      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: azul),
      decoration: InputDecoration(
        hintText: _esModoSello ? "Ubicación del Sello" : "Título",
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
        prefixIcon: const Icon(Icons.location_on_outlined),
      ),
    );
  }

  Widget _buildWritingArea(Color azul) {
    return Container(
      height: 180,
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(15)),
      padding: const EdgeInsets.all(12),
      child: Stack(
        children: [
          TextField(
            controller: _textController,
            maxLines: null,
            expands: true,
            style: const TextStyle(fontSize: 15),
            decoration: const InputDecoration(
                hintText: "¿Qué quieres recordar hoy?",
                border: InputBorder.none),
          ),
          Positioned(
            bottom: 0,
            right: 0,
            child: FloatingActionButton(
              mini: true,
              heroTag: "voice",
              backgroundColor: _isListening ? Colors.red : azul,
              onPressed: _escucharVoz,
              child: Icon(_isListening ? Icons.mic : Icons.mic_none,
                  color: Colors.white),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildActionButtons(Color azul) {
    if (_yaExistiaESello)
      return const Center(
          child: Text("Sellado verificado (No editable)",
              style:
                  TextStyle(fontStyle: FontStyle.italic, color: Colors.grey)));

    return Row(
      children: [
        Expanded(
            child: AppButton(
                onPressed: () => _pickImage(ImageSource.camera),
                child: const Icon(Icons.camera_alt))),
        if (!_esModoSello) ...[
          const SizedBox(width: 12),
          Expanded(
              child: AppButton(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  color: Colors.grey[200],
                  child: Icon(Icons.photo_library, color: azul))),
        ],
      ],
    );
  }

  // MÉTODO ACTUALIZADO: Ahora envuelto en InkWell para edición
  Widget _buildDateTile(Color azul) => InkWell(
        onTap: () => _seleccionarFecha(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.calendar_today, size: 16, color: azul),
            const SizedBox(width: 8),
            Text(DateFormat('dd/MM/yyyy').format(_fechaSeleccionada),
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        ),
      );

  Widget _buildGpsManualSelector(Color azul) => Row(children: [
        Expanded(
            child: _miniTab(
                "GPS", _usarGps, () => setState(() => _usarGps = true))),
        const SizedBox(width: 4),
        Expanded(
            child: _miniTab(
                "Manual", !_usarGps, () => setState(() => _usarGps = false))),
      ]);

  Widget _miniTab(String label, bool active, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
              color: active ? const Color(0xFF0D3B66) : Colors.white,
              borderRadius: BorderRadius.circular(8)),
          child: Center(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 10,
                      color: active ? Colors.white : Colors.grey,
                      fontWeight: FontWeight.bold))),
        ),
      );

  Widget _buildLocationDisplay(Color azul) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.my_location, size: 18, color: Colors.grey),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_ubicacionController.text,
                  style: const TextStyle(fontSize: 11, color: Colors.grey))),
        ]),
      );

  Widget _buildEtapaDropdown(Color azul) {
    final etapas = CaminoManager()
        .etapasMemorizadas
        .map((e) => e['nombre'] as String)
        .toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: DropdownButtonFormField<String>(
        value: etapas.contains(_etapaSeleccionada) ? _etapaSeleccionada : null,
        decoration: const InputDecoration(
            border: InputBorder.none, prefixIcon: Icon(Icons.map)),
        items: etapas
            .map((e) => DropdownMenuItem(
                value: e, child: Text(e, style: const TextStyle(fontSize: 12))))
            .toList(),
        onChanged: (v) => setState(() {
          _etapaSeleccionada = v;
          _ubicacionController.text = v ?? "";
        }),
      ),
    );
  }
}
