import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 PON AQUÍ TU API KEY NUEVA (ASEGÚRATE DE QUE NO TENGA ESPACIOS)
  final String _apiKey = "AIzaSyDsEnlFKWsdHyTQKm8R5BSNkt5cqjykGSE";

  late GenerativeModel _model;

  GeminiService() {
    // Usamos el modelo real: gemini-1.5-flash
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
      print("❌ ERROR IA: $e");
      return "Error de conexión con el Hospitalero IA. Revisa tu conexión o la Key.";
    }
  }
}
