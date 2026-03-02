import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 Pega aquí tu clave nueva (la que no tiene el aviso amarillo)
  final String _apiKey = "AIzaSyBRCQd5rQ5nD6k-PKo_sxEAcm45uBxkZdM";

  late GenerativeModel _model;

  GeminiService() {
    // 🚀 MODELO CONFIRMADO: gemini-3-flash-preview
    _model = GenerativeModel(
      model: 'gemini-3-flash-preview',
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
        return "El Hospitalero está pensando su respuesta...";
      }
    } catch (e) {
      // 🕵️ Diagnóstico: Si falla, nos dirá si es la Key, el Modelo o la Red.
      print("❌ ERROR TÉCNICO: $e");
      return "Error: ${e.toString().split(':').last}";
    }
  }
}
