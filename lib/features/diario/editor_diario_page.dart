// PATH: lib/features/diario/editor_diario_page.dart
// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// v9.1 - PERSISTENT IMAGE ACTIONS + PROFESSIONAL COLLAGE

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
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
  final FocusNode _textFocusNode = FocusNode();

  DateTime _fechaSeleccionada = DateTime.now();
  List<File> _selectedFiles = [];
  bool _usarGps = true;
  String? _etapaSeleccionada;
  bool _abriendoCamara = false;
  bool _estaGuardandoIA = false;

  bool _esModoSello = false;
  bool _yaExistiaESello = false;

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;

  @override
  void initState() {
    super.initState();
    if (CaminoManager().etapas.isEmpty) {
      CaminoManager().init().then((_) {
        if (mounted) setState(() {});
      });
    }

    if (widget.entradaExistente != null) {
      final data = widget.entradaExistente!.data() as Map<String, dynamic>;
      _textController.text = data['contenido'] ?? "";
      _ubicacionController.text = data['etapaNombre'] ?? "";
      _tituloController.text = data['tituloPersonalizado'] ?? "";
      _fechaSeleccionada = (data['fecha'] is Timestamp)
          ? (data['fecha'] as Timestamp).toDate()
          : DateTime.now();

      if (data.containsKey('fotosUrls') && data['fotosUrls'] is List) {
        List<dynamic> rutas = data['fotosUrls'];
        _selectedFiles = rutas.map((path) => File(path.toString())).toList();
      } else if (data['fotoUrl'] != null) {
        _selectedFiles = [File(data['fotoUrl'])];
      }

      _usarGps = data['esGps'] ?? false;
      _esModoSello = data['esSello'] ?? false;
      _yaExistiaESello = _esModoSello;
    } else {
      _obtenerLugarGPS();
    }
  }

  @override
  void dispose() {
    _textFocusNode.dispose();
    _textController.dispose();
    _tituloController.dispose();
    _ubicacionController.dispose();
    super.dispose();
  }

  // --- MOTOR IA: CONEXIÓN CON VERTEX AI ---
  Future<void> _guardarConIA() async {
    String textoFinal = _textController.text;
    String tituloFinal = _tituloController.text.trim();

    if (!_esModoSello && textoFinal.isNotEmpty) {
      setState(() => _estaGuardandoIA = true);
      try {
        final result =
            await FirebaseFunctions.instanceFor(region: 'europe-west1')
                .httpsCallable('mejorarCronista')
                .call({'texto': textoFinal});

        final String resIA = result.data['resultado'] ?? "";

        if (resIA.isNotEmpty) {
          if (tituloFinal.isEmpty && resIA.contains('---')) {
            final partes = resIA.split('---');
            tituloFinal =
                partes[0].trim().replaceAll('#', '').replaceAll('*', '');
            textoFinal = partes[1].trim();
          } else {
            textoFinal = resIA.replaceAll('---', '').trim();
          }
        }
      } catch (e) {
        debugPrint("Error de Vertex AI: $e");
      }
    }

    if (mounted) {
      Navigator.pop(context, {
        'contenido': textoFinal,
        'tituloPersonalizado': tituloFinal,
        'fecha': _fechaSeleccionada,
        'etapaNombre': _ubicacionController.text,
        'imageFiles': _selectedFiles,
        'fotosUrls': _selectedFiles.map((f) => f.path).toList(),
        'fotoUrlExistente':
            _selectedFiles.isNotEmpty ? _selectedFiles[0].path : null,
        'docReference': widget.entradaExistente?.reference,
        'esGps': _usarGps,
        'esSello': _esModoSello,
      });
    }
  }

  void _escucharVoz() async {
    bool available = await _speech.initialize();
    if (available) {
      setState(() => _isListening = true);
      _speech.listen(onResult: (val) {
        setState(() {
          _textController.text = val.recognizedWords;
          if (val.finalResult) _isListening = false;
        });
      });
    }
  }

  Future<void> _seleccionarFecha(BuildContext context) async {
    if (_yaExistiaESello) return;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _fechaSeleccionada,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: Color(0xFF0D3B66))),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _fechaSeleccionada = picked);
  }

  @override
  Widget build(BuildContext context) {
    const Color azul = Color(0xFF0D3B66);
    const Color amarillo = Color(0xFFFFCC00);

    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xFFF4F1E1),
          appBar: AppBar(
            title: Text(_esModoSello ? "SELLADO" : "RECUERDO"),
            backgroundColor: azul,
            foregroundColor: Colors.white,
            actions: [
              if (!_yaExistiaESello)
                IconButton(
                  icon:
                      const Icon(Icons.check_circle, size: 32, color: amarillo),
                  onPressed: _estaGuardandoIA ? null : _guardarConIA,
                )
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(children: [
              if (widget.entradaExistente == null) _buildTypeSelector(azul),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _buildImagePreview(azul),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(children: [
                  _buildDateTile(azul),
                  const SizedBox(height: 8),
                  if (!_esModoSello) _buildGpsManualSelector(azul),
                ])),
              ]),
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
            ]),
          ),
        ),
        if (_estaGuardandoIA)
          Container(
            color: Colors.black54,
            child: Center(
              child: Card(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                child: const Padding(
                  padding: EdgeInsets.all(30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: azul),
                      SizedBox(height: 20),
                      Text("Vertex AI procesando...",
                          style: TextStyle(
                              fontWeight: FontWeight.bold, color: azul)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // --- COMPONENTES DE UI ---

  Widget _buildTypeSelector(Color azul) => Container(
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(15)),
        child: Row(children: [
          _typeTab("RECUERDO", Icons.edit_note, !_esModoSello,
              () => setState(() => _esModoSello = false)),
          _typeTab("SELLADO", Icons.qr_code_scanner, _esModoSello, () {
            setState(() => _esModoSello = true);
            _obtenerLugarGPS();
          }),
        ]),
      );

  Widget _typeTab(
          String label, IconData icon, bool active, VoidCallback onTap) =>
      Expanded(
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
                color: active ? const Color(0xFF0D3B66) : Colors.transparent,
                borderRadius: BorderRadius.circular(14)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: active ? Colors.white : Colors.grey),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      color: active ? Colors.white : Colors.grey,
                      fontWeight: FontWeight.bold,
                      fontSize: 12))
            ]),
          ),
        ),
      );

  Widget _buildImagePreview(Color azul) {
    if (_selectedFiles.isEmpty) {
      return Container(
          width: 110,
          height: 110,
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: azul.withOpacity(0.1))),
          child:
              const Icon(Icons.camera_enhance, color: Colors.grey, size: 30));
    }
    return Stack(
      children: [
        Container(
          width: 110,
          height: 110,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              color: Colors.black, borderRadius: BorderRadius.circular(18)),
          child: _selectedFiles.length == 3
              ? _buildThreeImageCollage()
              : _buildStandardCollage(),
        ),
        Positioned(
          right: 4,
          top: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: azul, borderRadius: BorderRadius.circular(10)),
            child: Text("${_selectedFiles.length}/4",
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildThreeImageCollage() {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 1.0),
            child: Image.file(_selectedFiles[0], fit: BoxFit.cover),
          ),
        ),
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 1.0),
                  child: Image.file(_selectedFiles[1], fit: BoxFit.cover),
                ),
              ),
              Expanded(
                child: Image.file(_selectedFiles[2], fit: BoxFit.cover),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStandardCollage() {
    if (_selectedFiles.length == 1) {
      return Image.file(_selectedFiles[0], fit: BoxFit.cover);
    }
    return GridView.builder(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 1,
            mainAxisSpacing: 1,
            childAspectRatio: _selectedFiles.length == 2 ? 0.5 : 1),
        itemCount: _selectedFiles.length,
        itemBuilder: (context, index) =>
            Image.file(_selectedFiles[index], fit: BoxFit.cover));
  }

  Widget _buildTitleField(Color azul) => TextField(
        controller: _tituloController,
        enabled: !_esModoSello && !_yaExistiaESello,
        style:
            TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: azul),
        decoration: InputDecoration(
            hintText: _esModoSello ? "Ubicación del Sello" : "Título",
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none),
            prefixIcon: const Icon(Icons.location_on_outlined)),
      );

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
                  style: const TextStyle(fontWeight: FontWeight.bold))
            ])),
      );

  Widget _buildGpsManualSelector(Color azul) => Row(children: [
        Expanded(
            child: _miniTab(
                "GPS", _usarGps, () => setState(() => _usarGps = true))),
        const SizedBox(width: 4),
        Expanded(
            child: _miniTab(
                "Manual", !_usarGps, () => setState(() => _usarGps = false)))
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
                      fontWeight: FontWeight.bold)))));

  Widget _buildLocationDisplay(Color azul) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.my_location, size: 18, color: Colors.grey),
        const SizedBox(width: 8),
        Expanded(
            child: Text(_ubicacionController.text,
                style: const TextStyle(fontSize: 11, color: Colors.grey)))
      ]));

  Widget _buildEtapaDropdown(Color azul) {
    final etapas = CaminoManager()
        .etapas
        .where((e) => e != null && e['nombre'] != null)
        .map((e) => e['nombre']?.toString() ?? "")
        .toList();
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: DropdownButtonFormField<String>(
            value:
                etapas.contains(_etapaSeleccionada) ? _etapaSeleccionada : null,
            decoration: const InputDecoration(
                border: InputBorder.none, prefixIcon: Icon(Icons.map)),
            items: etapas
                .map((e) => DropdownMenuItem(
                    value: e,
                    child: Text(e, style: const TextStyle(fontSize: 12))))
                .toList(),
            onChanged: (v) => setState(() {
                  _etapaSeleccionada = v;
                  _ubicacionController.text = v ?? "";
                })));
  }

  Widget _buildWritingArea(Color azul) {
    return Container(
      height: 250,
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(15)),
      padding: const EdgeInsets.all(12),
      child: Stack(
        children: [
          TextField(
            controller: _textController,
            focusNode: _textFocusNode,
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
              onPressed: _estaGuardandoIA ? null : _escucharVoz,
              child: Icon(_isListening ? Icons.mic : Icons.mic_none,
                  color: Colors.white),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildActionButtons(Color azul) {
    if (_yaExistiaESello) return const SizedBox();
    if (_esModoSello) {
      return SizedBox(
        width: double.infinity,
        child: AppButton(
          onPressed: () => _pickImage(ImageSource.camera),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.camera_alt, color: Colors.white),
              SizedBox(width: 10),
              Text("CAPTURAR SELLO",
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );
    }

    // --- BOTONES SIEMPRE ACTIVOS (CAMBIO v9.1) ---
    return Row(children: [
      Expanded(
          child: AppButton(
              onPressed: () => _pickImage(ImageSource.camera),
              child: const Icon(Icons.camera_alt, color: Colors.white))),
      const SizedBox(width: 12),
      Expanded(
          child: AppButton(
              onPressed: () => _pickImage(ImageSource.gallery),
              color: Colors.grey[200],
              child: Icon(Icons.photo_library, color: azul))),
    ]);
  }

  Future<void> _obtenerLugarGPS() async {
    try {
      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      List<Placemark> placemarks =
          await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        String direccion = "${placemarks[0].locality}";
        setState(() {
          _ubicacionController.text = direccion;
          if (_esModoSello) _tituloController.text = direccion;
        });
      }
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_abriendoCamara) return;
    final picker = ImagePicker();
    setState(() => _abriendoCamara = true);
    try {
      if (source == ImageSource.gallery && !_esModoSello) {
        // Al seleccionar de galería, reemplazamos lo anterior para permitir cambiar orden/selección
        final List<XFile> images =
            await picker.pickMultiImage(maxWidth: 1200, imageQuality: 70);
        if (images.isNotEmpty) {
          setState(() {
            _selectedFiles = images.take(4).map((x) => File(x.path)).toList();
          });
        }
      } else {
        final XFile? image = await picker.pickImage(
            source: source, maxWidth: 1200, imageQuality: 70);
        if (image != null) {
          setState(() {
            if (_esModoSello) {
              _selectedFiles = [File(image.path)];
            } else {
              // Si ya hay 4, reemplazamos la última o simplemente no añadimos más
              // Para cámara, solemos añadir hasta 4
              if (_selectedFiles.length < 4) {
                _selectedFiles.add(File(image.path));
              } else {
                // Opcional: reemplazar la última foto si se hace una quinta con cámara
                _selectedFiles[3] = File(image.path);
              }
            }
          });
        }
      }
    } finally {
      setState(() => _abriendoCamara = false);
    }
  }
}
