import 'package:cloud_firestore/cloud_firestore.dart';
import '../data/caminos_completos.dart'; // Importante para leer las etapas

class DatabaseSeeder {
  static Future<void> seedAllCaminos() async {
    final FirebaseFirestore db = FirebaseFirestore.instance;

    // Diccionario con todas las rutas que hemos programado
    Map<String, List<Map<String, dynamic>>> todosLosCaminos = {
      'frances': CaminosData.frances,
      'norte': CaminosData.norte,
      'portugues': CaminosData.portugues,
      'primitivo': CaminosData.primitivo,
      'madrid': CaminosData.madrid,
    };

    print("--- 🏁 Iniciando carga de etapas en Firebase ---");

    try {
      for (var entry in todosLosCaminos.entries) {
        String caminoId = entry.key;
        List<Map<String, dynamic>> etapas = entry.value;

        // Crea el documento principal de cada camino
        await db.collection('caminos').doc(caminoId).set({
          'nombre': _getNombreAmigable(caminoId),
          'ultima_actualizacion': FieldValue.serverTimestamp(),
        });

        // Sube cada etapa como un documento dentro de su subcolección
        for (var etapa in etapas) {
          await db
              .collection('caminos')
              .doc(caminoId)
              .collection('etapas')
              .doc('etapa_${etapa['orden']}')
              .set(etapa);
        }
        print("✅ $caminoId cargado.");
      }
      print("--- ✨ ¡Éxito! Base de datos lista para el peregrino ---");
    } catch (e) {
      print("❌ Error en la carga: $e");
    }
  }

  static String _getNombreAmigable(String id) {
    switch (id) {
      case 'frances':
        return "Camino Francés";
      case 'norte':
        return "Camino del Norte";
      case 'portugues':
        return "Camino Portugués (Oporto)";
      case 'primitivo':
        return "Camino Primitivo";
      case 'madrid':
        return "Camino de Madrid";
      default:
        return id;
    }
  }
}
