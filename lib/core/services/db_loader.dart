import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DbLoader {
  static final List<String> _caminosLocales = [
    "frances",
    "norte",
    "primitivo",
    "madrid"
  ];

  static Future<void> cargarTodosLosCaminos() async {
    final db = FirebaseFirestore.instance;
    print("--- 🏁 INICIANDO CARGA CON OPTIMIZACIÓN DE TAMAÑO ---");

    for (var nombre in _caminosLocales) {
      try {
        print("⏳ Leyendo: $nombre.json...");
        final String response =
            await rootBundle.loadString('assets/data/$nombre.json');
        final data = json.decode(response);

        List<Map<String, double>> puntosBrutos = [];
        var features = data['features'] as List;

        for (var feature in features) {
          var geometry = feature['geometry'];
          var type = geometry['type'];
          var coords = geometry['coordinates'];

          if (type == 'LineString') {
            for (var coord in coords) {
              puntosBrutos.add({
                "lat": (coord[1] as num).toDouble(),
                "lng": (coord[0] as num).toDouble()
              });
            }
          } else if (type == 'MultiLineString') {
            for (var linea in coords) {
              for (var coord in linea) {
                puntosBrutos.add({
                  "lat": (coord[1] as num).toDouble(),
                  "lng": (coord[0] as num).toDouble()
                });
              }
            }
          }
        }

        // --- ALGORITMO DE OPTIMIZACIÓN (EXCELENCIA) ---
        // Firestore limita a 1MB. 10.000 puntos es el "punto dulce" de seguridad.
        List<Map<String, double>> puntosFinales = [];
        int totalBrutos = puntosBrutos.length;

        if (totalBrutos > 10000) {
          print(
              "⚠️ $nombre tiene $totalBrutos puntos. Simplificando para Firebase...");
          int saltos = (totalBrutos / 10000).ceil();
          for (int i = 0; i < totalBrutos; i += saltos) {
            puntosFinales.add(puntosBrutos[i]);
          }
          // Aseguramos que el último punto siempre esté para no cortar el camino
          puntosFinales.add(puntosBrutos.last);
        } else {
          puntosFinales = puntosBrutos;
        }

        if (puntosFinales.isNotEmpty) {
          print(
              "📤 Subiendo ${puntosFinales.length} puntos optimizados de $nombre...");
          await db.collection('trazos_caminos').doc(nombre).set({
            'nombre': nombre.toUpperCase(),
            'puntos': puntosFinales,
            'total_puntos': puntosFinales.length,
            'ultima_actualizacion': FieldValue.serverTimestamp(),
          });
          print("✅ ¡$nombre inyectado con éxito!");
        }
      } catch (e) {
        print("❌ Error en '$nombre': $e");
      }
    }
    print("--- 🏁 PROCESO FINALIZADO ---");
  }
}
