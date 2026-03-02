import 'package:google_generative_ai/google_generative_ai.dart';

class GeminiService {
  // 🔑 PEGA AQUÍ LA LLAVE NUEVA QUE ACABAS DE CREAR
  final String _apiKey = "AIzaSyDLta8BDFSOsTjuy9UHJ4RIgMo2nhrKzPM";

  late GenerativeModel _model;

  GeminiService() {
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
        return "El Hospitalero IA está en silencio...";
      }
    } catch (e) {
      // 🕵️ Esto nos dirá el error real en la pantalla
      String errorMsg = e.toString();
      if (errorMsg.contains('API_KEY_INVALID'))
        return "Error: Llave no válida.";
      if (errorMsg.contains('PERMISSION_DENIED'))
        return "Error: Google ha bloqueado esta llave.";
      return "Error de conexión: ${errorMsg.split(':').last}";
    }
  }
}
