import 'dart:convert';
import 'package:http/http.dart' as http;

class WeatherService {
  // RECUERDA: Pon tu API KEY de OpenWeatherMap aquí
  final String apiKey = "734fff290ca64fbb7ff63b3864254dc0";

  Future<double?> fetchTemperature() async {
    const city = "Arganda del Rey";
    final url = Uri.parse(
        'https://api.openweathermap.org/data/2.5/weather?q=$city&units=metric&appid=$apiKey&lang=es');

    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return (data['main']['temp'] as num).toDouble();
      }
      return null; // Si el servidor falla, devolvemos null
    } catch (e) {
      return null; // Si hay error de red, devolvemos null
    }
  }
}
