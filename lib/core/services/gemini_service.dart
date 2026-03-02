import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 USA UNA CLAVE NUEVA CREADA DESPUÉS DE HACER EL REPO PRIVADO
  final String _apiKey = "AIzaSyCfNM2mI3QUIwh75ZADz1vw-YlRv2SRtmU";

  late GenerativeModel _model;

  GeminiService() {
    // CORRECCIÓN 2026: Usamos gemini-3-flash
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
      print("❌ ERROR IA: $e");
      // Si ves el error de "not found" otra vez, es que la Key necesita refrescarse
      return "Error de conexión. Revisa la Key o el modelo en AI Studio.";
    }
  }
}
