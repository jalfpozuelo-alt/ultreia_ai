import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 USA LA CLAVE DEL PROYECTO NUEVO QUE ACABAS DE CREAR
  final String _apiKey = "AIzaSyBRCQd5rQ5nD6k-PKo_sxEAcm45uBxkZdM";

  late GenerativeModel _model;

  GeminiService() {
    // AJUSTE 2026: Usamos gemini-2.0-flash (el motor más fiable actualmente)
    _model = GenerativeModel(
      model: 'gemini-2.0-flash',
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
        return "El Hospitalero IA está en silencio... prueba de nuevo.";
      }
    } catch (e) {
      // Este mensaje te dirá exactamente qué pasa en la pantalla del móvil
      return "Error: ${e.toString().contains('403') ? 'Google bloquea esta Key' : 'Fallo de modelo'}";
    }
  }
}
