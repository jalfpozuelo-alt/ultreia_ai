import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 1. Genera una clave NUEVA en AI Studio (https://aistudio.google.com/)
  // 🔑 2. Pégala aquí dentro de las comillas:
  final String _apiKey = "AIzaSyDLta8BDFSOsTjuy9UHJ4RIgMo2nhrKzPM";

  late GenerativeModel _model;

  GeminiService() {
    // ACTUALIZACIÓN 2026: Usamos gemini-3-flash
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
        return "El Hospitalero IA está en silencio... prueba de nuevo.";
      }
    } catch (e) {
      // Si falla, nos devolverá el error real para saber qué pasa
      print("❌ ERROR IA: $e");
      return "Error: Modelo no encontrado o Key inválida. Revisa AI Studio.";
    }
  }
}
