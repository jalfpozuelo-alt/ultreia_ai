import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class GeminiService {
  // 🔑 Tu clave API confirmada
  final String _apiKey = "AIzaSyBRCQd5rQ5nD6k-PKo_sxEAcm45uBxkZdM";
  late GenerativeModel _model;

  GeminiService() {
    // Usamos el modelo que te funciona. Si el diagnóstico da uno mejor, lo cambiaremos.
    _model = GenerativeModel(
      model: 'gemini-3-flash-preview',
      apiKey: _apiKey,
    );
  }

  // 🕵️ DIAGNÓSTICO: Esto nos dirá en la consola qué modelos puedes usar
  Future<void> listarModelosDisponibles() async {
    try {
      final response = await http.get(Uri.parse(
          "https://generativelanguage.googleapis.com/v1beta/models?key=$_apiKey"));
      print("📋 MODELOS DISPONIBLES PARA TU LLAVE:");
      print(response.body);
    } catch (e) {
      print("❌ Error en diagnóstico: $e");
    }
  }

  Future<String> enviarMensaje(String prompt) async {
    try {
      // Inyectamos las instrucciones aquí para evitar errores de versión de API
      final fullPrompt = """
      Eres el Hospitalero Mayor de ULTRE.IA. Experto en el Camino de Santiago.
      REGLAS: 
      1. Responde en el MISMO IDIOMA que te hablen. 
      2. Sé directo y conciso.
      
      Pregunta del peregrino: $prompt
      """;

      final content = [Content.text(fullPrompt)];
      final response = await _model.generateContent(content);

      return response.text ?? "El Hospitalero no tiene respuesta ahora mismo.";
    } catch (e) {
      print("❌ ERROR GEMINI: $e");
      return "Error: ${e.toString().split(':').last}";
    }
  }
}
