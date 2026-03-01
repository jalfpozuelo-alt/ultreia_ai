import 'package:geolocator/geolocator.dart';
import '../data/caminos_completos.dart';

class LocationService {
  Future<String> findCurrentStage(String caminoSeleccionado) async {
    try {
      Position userPos = await Geolocator.getCurrentPosition();
      List<Map<String, dynamic>> etapas;

      // Seleccionamos la lista de datos según tu ficha
      if (caminoSeleccionado.contains("Madrid")) {
        etapas = CaminosData.madrid;
      } else if (caminoSeleccionado.contains("Norte")) {
        etapas = CaminosData.norte;
      } else if (caminoSeleccionado.contains("Portugués")) {
        etapas = CaminosData.portugues;
      } else if (caminoSeleccionado.contains("Primitivo")) {
        etapas = CaminosData.primitivo;
      } else {
        etapas = CaminosData.frances;
      }

      double closestDistance = double.infinity;
      String stageName = "Fuera de ruta";

      for (var etapa in etapas) {
        double distance = Geolocator.distanceBetween(
            userPos.latitude, userPos.longitude, etapa['lat'], etapa['lng']);
        if (distance < closestDistance) {
          closestDistance = distance;
          stageName = "Etapa ${etapa['orden']}: ${etapa['nombre']}";
        }
      }
      return stageName;
    } catch (e) {
      return "Activa el GPS para ubicarte";
    }
  }
}
