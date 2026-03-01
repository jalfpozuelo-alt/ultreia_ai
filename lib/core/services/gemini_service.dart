import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

class GeminiService {
  final String apiKey = "AIzaSyA2QBe5F21H-1IFIFTv2xvVMLSuxPpc_3I";

  // Usamos el modelo que ya sabemos que funciona: gemini-3-flash-preview
  final String _url =
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-3-flash-preview:generateContent";

  Future<String> enviarMensaje(String mensaje) async {
    try {
      final response = await http.post(
        Uri.parse("$_url?key=$apiKey"),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "contents": [
            {
              "parts": [
                {
                  "text":
                      "Eres Ultreia AI, hospitalero de Alfonso. Responde breve: $mensaje"
                }
              ]
            }
          ]
        }),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['candidates'][0]['content']['parts'][0]['text'];
      }
      return "Error en la conexión.";
    } catch (e) {
      return "Error de red.";
    }
  }

  // NUEVO MÉTODO PARA EL RESUMEN DE LA ETAPA
  Future<String> obtenerResumenEtapa(String etapa) async {
    try {
      final response = await http.post(
        Uri.parse("$_url?key=$apiKey"),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "contents": [
            {
              "parts": [
                {
                  "text":
                      "Eres un experto historiador y guía del Camino de Santiago. Describe de forma evocadora, práctica y breve (máximo 150 palabras) la etapa del Camino de Madrid: $etapa. Destaca la belleza, el terreno y un consejo clave. Termina con ¡Buen Camino!"
                }
              ]
            }
          ]
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['candidates'][0]['content']['parts'][0]['text'];
      }
      return "No se pudo cargar el resumen de la etapa.";
    } catch (e) {
      return "Error al conectar con el hospitalero virtual.";
    }
  }
}
