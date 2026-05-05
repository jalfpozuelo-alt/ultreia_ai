// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.

import 'dart:io';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_storage/firebase_storage.dart';

class MapaOfflineService {
  static final MapaOfflineService _instance = MapaOfflineService._internal();
  factory MapaOfflineService() => _instance;
  MapaOfflineService._internal();

  final Dio _dio = Dio();
  final Map<String, CancelToken> _cancelTokens = {};
  final Map<String, double> _cacheProgresos = {};

  final StreamController<Map<String, double>> _progresoController =
      StreamController<Map<String, double>>.broadcast();

  Stream<Map<String, double>> get progresoStream => _progresoController.stream;

  static Future<String> getLocalPath(String id) async {
    final directory = await getApplicationDocumentsDirectory();
    return "${directory.path}/${id.toLowerCase()}.mbtiles";
  }

  Future<void> descargarMapaConProgreso({
    required String urlStorage,
    required String etapaId,
    required Function alTerminar,
    required Function(String) alError,
  }) async {
    final finalPath = await getLocalPath(etapaId);
    final tempPath = "$finalPath.temp";

    final cancelToken = CancelToken();
    _cancelTokens[etapaId] = cancelToken;

    try {
      String cleanPath = urlStorage.trim();
      if (cleanPath.contains("firebasestorage.googleapis.com")) {
        cleanPath =
            Uri.decodeComponent(cleanPath.split('/o/')[1].split('?')[0]);
      }

      final ref = FirebaseStorage.instance.ref().child(cleanPath);
      final urlDescarga = await ref.getDownloadURL();

      await _dio.download(
        urlDescarga,
        tempPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            _cacheProgresos[etapaId] = received / total;
            _progresoController.add(Map.from(_cacheProgresos));
          }
        },
      );

      final tempFile = File(tempPath);
      if (await tempFile.exists()) {
        final oldFile = File(finalPath);
        if (await oldFile.exists()) await oldFile.delete();
        await tempFile.rename(finalPath);
      }

      _cancelTokens.remove(etapaId);
      _cacheProgresos.remove(etapaId);
      _progresoController.add(Map.from(_cacheProgresos));
      alTerminar();
    } catch (e) {
      if (await File(tempPath).exists()) await File(tempPath).delete();
      _cancelTokens.remove(etapaId);
      alError(e.toString());
    }
  }

  static Future<bool> existeMapaLocal(String id) async {
    final path = await getLocalPath(id);
    return await File(path).exists();
  }

  // CAMBIADO: Nombre corregido para que coincida con mapas_gestion_page.dart
  static Future<void> borrarMapaLocal(String id) async {
    final path = await getLocalPath(id);
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}
