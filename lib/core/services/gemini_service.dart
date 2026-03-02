import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 PEGA AQUÍ LA CLAVE DEL PROYECTO NUEVO
  final String _apiKey = "AIzaSyBRCQd5rQ5nD6k-PKo_sxEAcm45uBxkZdM";

  late GenerativeModel _model;

  GeminiService() {
    // ACTUALIZACIÓN MARZO 2026: El modelo estable es gemini-3-flash
    _model = GenerativeModel(
      model: 'gemini-3-flash',
      apiKey: _apiKey,
    );
  }

  Future<String> enviarMensaje(String prompt) async {
    try {
      final content = [Content.text(prompt)];
      final response = await _model.generateContent(content);

      if (response.text != null) {
        return response.text!;
      } else {
        return "El Hospitalero IA está descansando un momento...";
      }
    } catch (e) {
      // 🕵️ Diagnóstico directo al móvil
      String errorFull = e.toString();
      if (errorFull.contains('404'))
        return "Error: Modelo gemini-3-flash no encontrado.";
      if (errorFull.contains('403'))
        return "Error: Google ha bloqueado la clave (Permiso denegado).";
      return "Error de conexión: ${errorFull.split(':').last}";
    }
  }
}
