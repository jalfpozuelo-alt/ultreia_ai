// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/core/services/map_download_service.dart

import 'dart:io';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';

/**
 * ############################################################################
 * MÓDULO: MapDownloadService - Gestor de Cartografía Offline v1.0
 * ############################################################################
 * - BUFFER 25KM: Calcula el Bounding Box expandido para seguridad total.
 * - MBTILES GESTIÓN: Verifica, descarga y valida paquetes vectoriales.
 * - DIO ENGINE: Descarga asíncrona con reporte de progreso para la UI.
 * - PERSISTENCIA: Almacenamiento en directorio seguro de la aplicación.
 * ############################################################################
 */

class MapDownloadService {
  static final MapDownloadService _instance = MapDownloadService._internal();
  factory MapDownloadService() => _instance;
  MapDownloadService._internal();

  final Dio _dio = Dio();

  // Base URL donde se alojarán los paquetes de mapas (A configurar por Alfonso Pozuelo)
  final String _baseUrlMapas = "https://tu-servidor-de-mapas.com/mbtiles";

  /// Obtiene la ruta local donde se guardará el mapa del camino actual.
  Future<String> getLocalMapPath() async {
    final directory = await getApplicationDocumentsDirectory();
    final caminoId = CaminoManager().caminoActivo;
    return "${directory.path}/maps/$caminoId" + "_25km.mbtiles";
  }

  /// Verifica si el mapa del camino actual ya existe localmente.
  Future<bool> existeMapaOffline() async {
    final path = await getLocalMapPath();
    return File(path).existsSync();
  }

  /**
   * CÁLCULO DE BUFFER DE SEGURIDAD (25 KM)
   * Analiza el track.json y expande los límites geográficos.
   * Aproximadamente 1 grado latitud = 111km. 
   * Buffer 25km ≈ 0.225 grados.
   */
  Future<Map<String, double>> calcularBoundingBoxConBuffer() async {
    try {
      final String response =
          await rootBundle.loadString(CaminoManager().rutaTrack);
      final data = json.decode(response);

      double minLat = 90.0, maxLat = -90.0;
      double minLng = 180.0, maxLng = -180.0;

      // Extracción de coordenadas extremas del GeoJSON
      if (data['features'] != null) {
        for (var feature in data['features']) {
          var geometry = feature['geometry'];
          if (geometry['type'] == 'LineString') {
            for (var coord in geometry['coordinates']) {
              if (coord[1] < minLat) minLat = coord[1];
              if (coord[1] > maxLat) maxLat = coord[1];
              if (coord[0] < minLng) minLng = coord[0];
              if (coord[0] > maxLng) maxLng = coord[0];
            }
          }
        }
      }

      const double bufferGrados = 0.225; // Equivale a ~25km

      return {
        'minLat': minLat - bufferGrados,
        'maxLat': maxLat + bufferGrados,
        'minLng': minLng - bufferGrados,
        'maxLng': maxLng + bufferGrados,
      };
    } catch (e) {
      debugPrint("Error calculando Buffer 25km: $e");
      return {};
    }
  }

  /**
   * MOTOR DE DESCARGA DIO
   * Gestiona la transferencia del paquete MBTiles con feedback.
   */
  Future<void> descargarMapaOffline({
    required Function(double) onProgress,
    required VoidCallback onComplete,
    required Function(String) onError,
  }) async {
    try {
      final caminoId = CaminoManager().caminoActivo;
      final savePath = await getLocalMapPath();

      // Asegurar que el directorio existe
      final file = File(savePath);
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }

      // URL de descarga específica para el camino y el buffer de 25km
      final String urlDescarga = "$_baseUrlMapas/$caminoId" + "_25km.mbtiles";

      await _dio.download(
        urlDescarga,
        savePath,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            double progress = received / total;
            onProgress(progress);
          }
        },
      );

      onComplete();
    } catch (e) {
      onError("Error al descargar el mapa offline: $e");
    }
  }

  /// Elimina el mapa local si el usuario cambia de camino para ahorrar espacio.
  Future<void> limpiarMapasAntiguos() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final mapDir = Directory("${directory.path}/maps");
      if (mapDir.existsSync()) {
        mapDir.deleteSync(recursive: true);
      }
    } catch (e) {
      debugPrint("Error limpiando mapas: $e");
    }
  }
}
