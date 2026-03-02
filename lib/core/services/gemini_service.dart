import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 Tu llave actual (¡recuerda lo del repositorio privado!)
  final String _apiKey = "AIzaSyCxQ7-lZuQcykNvqIjtv4r5i3tOarvZerQ";

  late GenerativeModel _model;

  GeminiService() {
    // Usamos gemini-1.5-flash: es rápido, gratuito y estable
    _model = GenerativeModel(
      model: 'gemini-1.5-flash',
      apiKey: _apiKey,
    );
  }

  // Método principal que usa tu Home Page
  Future<String> enviarMensaje(String prompt) async {
    try {
      final content = [Content.text(prompt)];
      final response = await _model.generateContent(content);

      if (response.text != null) {
        return response.text!;
      } else {
        return "El Hospitalero IA está en silencio... prueba de nuevo.";
      }
    } catch (e) {
      print("❌ ERROR IA: $e");

      // Mensajes de ayuda según el error
      if (e.toString().contains('API_KEY_INVALID')) {
        return "Error: Clave bloqueada por seguridad. Genera una nueva.";
      }
      return "Error de conexión con el Hospitalero IA.";
    }
  }

  // Método extra por si lo usas en otras pantallas
  Future<String> obtenerResumenEtapa(String etapa) async {
    return enviarMensaje(
        "Eres un experto guía del Camino. Describe brevemente la etapa: $etapa. Da un consejo y termina con ¡Buen Camino!");
  }
}
