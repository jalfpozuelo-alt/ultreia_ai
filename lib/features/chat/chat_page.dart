// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/features/chat/chat_page.dart

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:ultreia_ai/core/services/gemini_service.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';

/**
 * ############################################################################
 * MÓDULO: ChatPage - Hospitalero Mayor v3.2.1 (HOTFIX HAPTIC)
 * ############################################################################
 * Refactorización para geolocalización a petición del usuario.
 * * ACTUALIZACIÓN v3.2.1:
 * - Hotfix: Corregido HapticFeedback.successOverwhelmingImpact por .vibrate().
 * - On-Demand Trigger: Se mantiene la carga manual vía AppBar.
 * - Privacy First: El usuario controla cuándo se envían sus coordenadas.
 * ############################################################################
 */

enum TtsState { playing, paused, stopped }

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const Color azulOficial = Color(0xFF041E42);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color cremaFondo = Color(0xFFFDFCF0);
  static const Color blancoChat = Colors.white;

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GeminiService _gemini = GeminiService();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _flutterTts = FlutterTts();

  bool _isLoading = false;
  bool _isLocating = false;
  TtsState _ttsState = TtsState.stopped;
  String? _idMensajeHablando;

  // Variables de Contexto de Excelencia
  String nombreUsuario = "Peregrino";
  String etapaActualNombre = "ESPERANDO UBICACIÓN";
  String? _ubicacionActualContexto;
  String? _direccionFormateada;
  double _precisionGps = 0.0;
  double _headingGps = 0.0;

  final List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _initMotores();
    _inicializarChat();
  }

  @override
  void dispose() {
    _flutterTts.stop();
    _speech.stop();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _initMotores() async {
    await _speech.initialize();
    await _flutterTts.setLanguage("es-ES");
    await _flutterTts.setSpeechRate(0.5);
    _flutterTts.setStartHandler(() {
      if (mounted) setState(() => _ttsState = TtsState.playing);
    });
    _flutterTts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _ttsState = TtsState.stopped;
          _idMensajeHablando = null;
        });
      }
    });
  }

  Future<void> _inicializarChat() async {
    setState(() => _isLoading = true);

    await _cargarDatosUsuario();

    final welcomeMsg =
        "¡Ultreia, $nombreUsuario! El Hospitalero Mayor te saluda. "
        "Estoy listo para guiarte en tu etapa de $etapaActualNombre. "
        "Si necesitas que te ayude con servicios cercanos, pulsa el icono de ubicación arriba a la derecha.";

    setState(() {
      _messages.add({
        'id': "init_${DateTime.now().millisecondsSinceEpoch}",
        'role': 'bot',
        'text': welcomeMsg,
        'time': DateTime.now(),
      });
      _isLoading = false;
    });
  }

  /**
   * PROTOCOLO DE LOCALIZACIÓN COMERCIAL v3.1 (ON-DEMAND)
   * Ráfaga de lecturas de 11 segundos con filtrado de precisión horizontal.
   */
  Future<void> _localizarConExcelencia() async {
    if (_isLocating) return;

    setState(() => _isLocating = true);
    HapticFeedback.mediumImpact();

    debugPrint("🛰️ Iniciando Protocolo de Ultra-Precisión v3.1...");

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() => _isLocating = false);
        return;
      }
    }

    final List<Position> lecturas = [];
    StreamSubscription<Position>? positionStream;
    final Completer<void> localizationCompleter = Completer<void>();

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );

    positionStream =
        Geolocator.getPositionStream(locationSettings: locationSettings)
            .listen((Position position) {
      if (position.accuracy <= 50) {
        lecturas.add(position);
        debugPrint(
            "📍 Muestreo: Accuracy ${position.accuracy.toStringAsFixed(1)}m | Heading: ${position.heading.toStringAsFixed(1)}");
      }

      if (lecturas.length >= 8) {
        if (!localizationCompleter.isCompleted)
          localizationCompleter.complete();
      }
    });

    Timer(const Duration(seconds: 11), () {
      if (!localizationCompleter.isCompleted) localizationCompleter.complete();
    });

    await localizationCompleter.future;
    await positionStream.cancel();

    if (lecturas.isNotEmpty) {
      lecturas.sort((a, b) => a.accuracy.compareTo(b.accuracy));
      final mejorLectura = lecturas.first;

      setState(() {
        _ubicacionActualContexto =
            "${mejorLectura.latitude}, ${mejorLectura.longitude}";
        _precisionGps = mejorLectura.accuracy;
        _headingGps = mejorLectura.heading;
      });

      debugPrint("✅ Excelencia alcanzada: $_precisionGps metros de error.");

      try {
        List<Placemark> placemarks = await placemarkFromCoordinates(
            mejorLectura.latitude, mejorLectura.longitude);
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          String calle = p.thoroughfare ?? "";
          String localidad = p.locality ?? "";
          setState(() {
            _direccionFormateada =
                (calle.isNotEmpty) ? "$calle, $localidad" : localidad;
          });
          debugPrint("🏠 Dirección identificada: $_direccionFormateada");
        }
      } catch (e) {
        debugPrint("❌ Error en Geocoding: $e");
      }
    } else {
      Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        setState(() {
          _ubicacionActualContexto =
              "${lastKnown.latitude}, ${lastKnown.longitude}";
          _precisionGps = lastKnown.accuracy;
          _headingGps = lastKnown.heading;
        });
        debugPrint("📡 Fallback activo: Usando posición histórica de caché.");
      }
    }

    setState(() => _isLocating = false);
    // HOTFIX v3.2.1: Sustitución de método inexistente por vibrate()
    HapticFeedback.vibrate();
  }

  Future<void> _cargarDatosUsuario() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = userDoc.data();
      setState(() {
        nombreUsuario = data?['nombre'] ?? "Peregrino";
        etapaActualNombre = data?['etapaActualNombre'] ?? "tu etapa actual";
      });
    } catch (_) {}
  }

  String _generarPromptContextualizado() {
    String camino = CaminoManager().nombreVisual;

    return """
    IDENTIDAD: Tu creador es Alfonso Pozuelo.
    SITUACIÓN: Peregrino $nombreUsuario en el camino $camino, etapa $etapaActualNombre.
    DATOS GEOGRÁFICOS DE ALTA PRECISIÓN:
    - Coordenadas: ${_ubicacionActualContexto ?? "No proporcionadas por el usuario"}.
    - Dirección física estimada: ${_direccionFormateada ?? "Desconocida (el usuario no ha pulsado el botón de GPS)"}.
    - Rumbo actual (Heading): ${_headingGps.toStringAsFixed(1)}°.
    - Margen de error GPS: ${_precisionGps.toStringAsFixed(1)} metros.
    
    INSTRUCCIÓN: Eres el Hospitalero Mayor. Si el usuario no ha pulsado el botón de GPS (coordenadas no proporcionadas), dile amablemente que para ser más preciso necesitas que pulse el icono de la brújula. Si ya las tienes, úsalas para dar detalles exactos.
    REGLA: No menciones datos técnicos (coordenadas/grados) a menos que se te pida.""";
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();
    final userMsgId = "user_${DateTime.now().millisecondsSinceEpoch}";

    setState(() {
      _messages.add({
        'id': userMsgId,
        'role': 'user',
        'text': text,
        'time': DateTime.now()
      });
      _isLoading = true;
      _controller.clear();
    });
    _scrollToBottom();

    try {
      final contextoFinal = _generarPromptContextualizado();
      final response = await _gemini
          .enviarMensaje("CONTEXTO: $contextoFinal. PREGUNTA: $text");

      if (mounted) {
        setState(() {
          _messages.add({
            'id': "bot_${DateTime.now().millisecondsSinceEpoch}",
            'role': 'bot',
            'text': response,
            'time': DateTime.now()
          });
          _isLoading = false;
        });
        _scrollToBottom();
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _controlarVoz(String id, String texto) async {
    String textoLimpio = texto.replaceAll(RegExp(r'[*#_]'), '').trim();
    if (_idMensajeHablando == id) {
      if (_ttsState == TtsState.playing) {
        await _flutterTts.stop();
        setState(() => _ttsState = TtsState.stopped);
      } else {
        await _flutterTts.speak(textoLimpio);
        setState(() => _ttsState = TtsState.playing);
      }
    } else {
      await _flutterTts.stop();
      setState(() {
        _idMensajeHablando = id;
        _ttsState = TtsState.playing;
      });
      await _flutterTts.speak(textoLimpio);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cremaFondo,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: azulOficial,
        centerTitle: true,
        elevation: 0,
        title: Column(
          children: [
            Text("HOSPITALERO MAYOR",
                style: GoogleFonts.montserrat(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 1.1)),
            Text(etapaActualNombre.toUpperCase(),
                style: GoogleFonts.montserrat(
                    fontSize: 9,
                    color: amarilloOficial,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_isLocating)
                  const SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(
                      color: amarilloOficial,
                      strokeWidth: 2,
                    ),
                  ),
                IconButton(
                  icon: Icon(
                    _direccionFormateada != null
                        ? Icons.location_on
                        : Icons.location_searching,
                    color: _isLocating
                        ? amarilloOficial.withOpacity(0.5)
                        : amarilloOficial,
                  ),
                  tooltip: "Actualizar ubicación actual",
                  onPressed: _isLocating ? null : _localizarConExcelencia,
                ),
              ],
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Center(
              child: Opacity(
                  opacity: 0.05,
                  child: Image.asset('assets/images/concha.png',
                      width: MediaQuery.of(context).size.width * 0.7))),
          Column(
            children: [
              Expanded(
                  child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) =>
                          _buildBubble(_messages[index]))),
              if (_isLoading)
                const LinearProgressIndicator(
                    color: amarilloOficial,
                    backgroundColor: Colors.transparent),
              _buildInputArea(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(Map<String, dynamic> msg) {
    bool isBot = msg['role'] == 'bot';
    bool isSpeaking = _idMensajeHablando == msg['id'];
    return Align(
      alignment: isBot ? Alignment.centerLeft : Alignment.centerRight,
      child: Column(
        crossAxisAlignment:
            isBot ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(14),
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.8),
            decoration: BoxDecoration(
              color: isBot ? blancoChat : amarilloOficial,
              borderRadius: BorderRadius.circular(20).copyWith(
                  bottomLeft: Radius.circular(isBot ? 0 : 20),
                  bottomRight: Radius.circular(isBot ? 20 : 0)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2))
              ],
            ),
            child: isBot
                ? MarkdownBody(
                    data: msg['text'],
                    styleSheet: MarkdownStyleSheet(
                        p: GoogleFonts.merriweather(
                            color: azulOficial, fontSize: 14, height: 1.5),
                        strong: const TextStyle(fontWeight: FontWeight.bold)))
                : Text(msg['text'],
                    style: GoogleFonts.montserrat(
                        color: azulOficial,
                        fontSize: 14,
                        fontWeight: FontWeight.w500)),
          ),
          if (isBot)
            GestureDetector(
              onTap: () => _controlarVoz(msg['id'], msg['text']),
              child: Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 12, top: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      isSpeaking && _ttsState == TtsState.playing
                          ? Icons.pause_circle_outline
                          : Icons.play_circle_outline,
                      color: azulOficial.withOpacity(0.35),
                      size: 20),
                  const SizedBox(width: 5),
                  Text(
                      isSpeaking && _ttsState == TtsState.playing
                          ? "PAUSAR"
                          : "ESCUCHAR",
                      style: GoogleFonts.montserrat(
                          color: azulOficial.withOpacity(0.4),
                          fontSize: 9,
                          fontWeight: FontWeight.w800)),
                ]),
              ),
            )
        ],
      ),
    );
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 35),
      decoration: BoxDecoration(
          color: blancoChat,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 15,
                offset: const Offset(0, -5))
          ]),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                  color: cremaFondo, borderRadius: BorderRadius.circular(25)),
              child: TextField(
                controller: _controller,
                style: GoogleFonts.montserrat(color: azulOficial, fontSize: 14),
                decoration: InputDecoration(
                    hintText: "Pregunta al Hospitalero...",
                    hintStyle: GoogleFonts.montserrat(
                        color: azulOficial.withOpacity(0.3), fontSize: 14),
                    border: InputBorder.none),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(_speech.isListening ? Icons.mic : Icons.mic_none,
                color: _speech.isListening ? Colors.red : azulOficial,
                size: 28),
            onPressed: () async {
              if (!_speech.isListening) {
                HapticFeedback.mediumImpact();
                await _speech.listen(
                    onResult: (result) {
                      setState(() => _controller.text = result.recognizedWords);
                      if (result.finalResult) {
                        _sendMessage();
                      }
                    },
                    localeId: "es_ES",
                    listenMode: stt.ListenMode.confirmation);
              } else {
                await _speech.stop();
              }
              setState(() {});
            },
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                    color: azulOficial, shape: BoxShape.circle),
                child: const Icon(Icons.send_rounded,
                    color: amarilloOficial, size: 22)),
          ),
        ],
      ),
    );
  }
}
