import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:ultreia_ai/core/services/gemini_service.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GeminiService _gemini = GeminiService();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final ImagePicker _picker = ImagePicker();

  bool _isListening = false;
  bool _isLoading = false;
  File? _imagePreview;
  String nombreUsuario = "Peregrino";

  final List<Map<String, dynamic>> _messages = [
    {
      'role': 'bot',
      'text':
          '¡Ultreia! Soy el Hospitalero Mayor. ¿Qué consulta técnica tienes hoy?'
    }
  ];

  @override
  void initState() {
    super.initState();
    _obtenerNombre();
  }

  Future<void> _obtenerNombre() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        setState(() => nombreUsuario = doc.data()?['nombre'] ?? "Peregrino");
      }
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final pickedFile = await _picker.pickImage(source: source);
    if (pickedFile != null)
      setState(() => _imagePreview = File(pickedFile.path));
  }

  void _listen() async {
    if (!_isListening) {
      bool available = await _speech.initialize();
      if (available) {
        setState(() => _isListening = true);
        _speech.listen(
            onResult: (val) =>
                setState(() => _controller.text = val.recognizedWords));
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
    }
  }

  Future<void> _sendMessage() async {
    if (_controller.text.trim().isEmpty && _imagePreview == null) return;
    final userText = _controller.text.trim();
    final File? attachedImage = _imagePreview;

    _controller.clear();
    setState(() {
      _messages.add({'role': 'user', 'text': userText, 'image': attachedImage});
      _imagePreview = null;
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      final prompt =
          "Analiza esto para el peregrino $nombreUsuario: $userText. Eres el Hospitalero Mayor. Responde directo, técnico, sin adornos. Máximo 80 palabras.";
      final response = await _gemini.enviarMensaje(prompt);
      setState(() {
        _messages.add({'role': 'bot', 'text': response});
        _isLoading = false;
      });
      _scrollToBottom();
    } catch (e) {
      setState(() {
        _messages
            .add({'role': 'bot', 'text': 'Error de conexión en el tramo.'});
        _isLoading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const Color azulNoche = Color(0xFF003366);
    const Color cremaPapel = Color(0xFFFDF5E6);
    const Color amarilloFlecha = Color(0xFFFFCC00);

    return Scaffold(
      backgroundColor: cremaPapel,
      appBar: AppBar(
        title: const Text("HOSPITALERO MAYOR",
            style: TextStyle(
                fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 16)),
        backgroundColor: azulNoche,
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 15),
            child: Image.asset('assets/images/concha.png', height: 30),
          )
        ],
      ),
      body: Stack(
        children: [
          Center(
            child: Opacity(
              opacity: 0.03,
              child: Image.asset('assets/images/concha.png', width: 250),
            ),
          ),
          Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 20),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final msg = _messages[index];
                    final isUser = msg['role'] == 'user';
                    return _buildPilgrimBubble(
                        msg, isUser, azulNoche, amarilloFlecha);
                  },
                ),
              ),
              if (_imagePreview != null) _buildImagePreview(azulNoche),
              if (_isLoading)
                const LinearProgressIndicator(
                    backgroundColor: Colors.transparent, color: amarilloFlecha),
              _buildModernInputBar(azulNoche, amarilloFlecha),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPilgrimBubble(
      Map<String, dynamic> msg, bool isUser, Color azul, Color amarillo) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isUser ? amarillo : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isUser ? 20 : 0),
                bottomRight: Radius.circular(isUser ? 0 : 20),
              ),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 5,
                    offset: const Offset(0, 2))
              ],
              border: isUser ? null : Border.all(color: azul.withOpacity(0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (msg['image'] != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(msg['image'],
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover),
                    ),
                  ),
                Text(
                  msg['text'] ?? '',
                  style: TextStyle(
                    color: isUser ? azul : Colors.black87,
                    fontWeight: isUser ? FontWeight.bold : FontWeight.normal,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 5, right: 5),
            child: Text(
              isUser ? "Tú" : "Hospitalero Mayor",
              style: TextStyle(
                  fontSize: 10,
                  color: azul.withOpacity(0.5),
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreview(Color azul) {
    return Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: azul.withOpacity(0.1))),
      child: Row(
        children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(_imagePreview!, height: 60)),
          const Spacer(),
          IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => _imagePreview = null)),
        ],
      ),
    );
  }

  Widget _buildModernInputBar(Color azul, Color amarillo) {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 10, 15, 25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, -5))
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _pickImage(ImageSource.camera),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: azul.withOpacity(0.05), shape: BoxShape.circle),
              child: Icon(Icons.camera_alt_rounded, color: azul, size: 22),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _controller,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: "Pregunta al Hospitalero...",
                hintStyle: TextStyle(color: azul.withOpacity(0.3)),
                filled: true,
                fillColor: const Color(0xFFF7F7F7),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                    borderSide: BorderSide.none),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _listen,
            child: Icon(_isListening ? Icons.mic : Icons.mic_none_rounded,
                color: _isListening ? Colors.red : azul, size: 26),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              // CORRECCIÓN AQUÍ: Eliminado 'const' para permitir el uso de la variable 'azul'
              decoration: BoxDecoration(color: azul, shape: BoxShape.circle),
              child: Icon(Icons.send_rounded, color: amarillo, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
