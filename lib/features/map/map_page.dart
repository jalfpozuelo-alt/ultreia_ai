import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
// EXCELENCIA: Ruta de datos confirmada
import 'package:ultreia_ai/core/data/caminos_completos.dart';

class MapPage extends StatelessWidget {
  final bool modoCaminoActivo;

  const MapPage({super.key, this.modoCaminoActivo = false});

  /// Abre el GPS externo apuntando al final de la etapa 1 del Norte (San Sebastián)
  Future<void> _abrirMapaExterno() async {
    try {
      // Coordenadas de San Sebastián desde CaminosData.norte
      final double lat = CaminosData.norte[1]["lat"];
      final double lng = CaminosData.norte[1]["lng"];

      final Uri googleMapsUrl =
          Uri.parse("google.navigation:q=$lat,$lng&mode=w");
      final Uri appleMapsUrl =
          Uri.parse("http://maps.apple.com/?daddr=$lat,$lng&dirflg=w");

      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
      } else if (await canLaunchUrl(appleMapsUrl)) {
        await launchUrl(appleMapsUrl, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("Error abriendo mapa: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF0D3B66);
    const Color accentColor = Color(0xFFFF9800);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text("Navegación GPS",
            style: TextStyle(color: Colors.white, fontSize: 18)),
        backgroundColor: primaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(30.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 45,
                backgroundColor: accentColor.withOpacity(0.1),
                child: const Icon(Icons.near_me, size: 45, color: accentColor),
              ),
              const SizedBox(height: 25),
              const Text(
                "SISTEMA DE NAVEGACIÓN",
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: primaryColor),
              ),
              const SizedBox(height: 12),
              const Text(
                "Para garantizar la fluidez, Ultreia AI utiliza el motor de mapas profesional de tu dispositivo móvil.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, height: 1.4),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton.icon(
                  onPressed: _abrirMapaExterno,
                  icon: const Icon(Icons.map, color: Colors.white),
                  label: const Text("ABRIR EN GOOGLE MAPS",
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentColor,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              Text(
                "Destino: ${CaminosData.norte[0]["nombre"].split(' - ')[1]}",
                style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
