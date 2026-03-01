import 'package:cloud_firestore/cloud_firestore.dart';

class DatabaseSeeder {
  static Future<void> seedCaminos() async {
    final db = FirebaseFirestore.instance;

    // Definimos las etapas del Camino Francés (Ejemplo de las primeras 5)
    final List<Map<String, dynamic>> etapasFrances = [
      {
        "orden": 1,
        "nombre": "St-Jean-Pied-de-Port -> Roncesvalles",
        "inicio_lat": 43.1636,
        "inicio_lng": -1.2358,
        "fin_lat": 43.0092,
        "fin_lng": -1.3195,
      },
      {
        "orden": 2,
        "nombre": "Roncesvalles -> Zubiri",
        "inicio_lat": 43.0092,
        "inicio_lng": -1.3195,
        "fin_lat": 42.9308,
        "fin_lng": -1.5039,
      },
      {
        "orden": 3,
        "nombre": "Zubiri -> Pamplona",
        "inicio_lat": 42.9308,
        "inicio_lng": -1.5039,
        "fin_lat": 42.8125,
        "fin_lng": -1.6458,
      },
      {
        "orden": 4,
        "nombre": "Pamplona -> Puente la Reina",
        "inicio_lat": 42.8125,
        "inicio_lng": -1.6458,
        "fin_lat": 42.6744,
        "fin_lng": -1.8128,
      }
    ];

    // Subimos los datos a Firestore
    final caminoRef = db.collection('caminos').doc('frances');
    await caminoRef.set({"nombre": "Camino Francés"});

    for (var etapa in etapasFrances) {
      await caminoRef
          .collection('etapas')
          .doc('etapa_${etapa['orden']}')
          .set(etapa);
    }

    print("¡Caminos cargados con éxito!");
  }
}
