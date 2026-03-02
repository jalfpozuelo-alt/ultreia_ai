import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 PASO VITAL: Pega aquí tu clave nueva de Google AI Studio
  final String _apiKey = "AIzaSyAYWYYnrot_xcLz6sur3Oivpewrsz6WsJQ";

  late GenerativeModel _model;

  GeminiService() {
    // Usamos el modelo 'gemini-1.5-flash', que es el más estable y gratuito.
    _model = GenerativeModel(
      model: 'gemini-1.5-flash',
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
      // Si hay error, lo veremos en la consola del ordenador
      print("❌ ERROR IA: $e");
      return "Error de conexión. Revisa la Key en Google AI Studio.";
    }
  }
}
