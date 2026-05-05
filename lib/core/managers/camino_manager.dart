// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:latlong2/latlong.dart'; // Cambio a LatLng de flutter_map

/**
 * ############################################################################
 * MÓDULO: CaminoManager - v34.0 (OFFLINE MBTILES EDITION)
 * ############################################################################
 * - MBTILES ENGINE: Descarga archivos .mbtiles desde Firebase Storage.
 * - PERSISTENCIA LOCAL: Guarda los mapas en el directorio de documentos.
 * - HYBRID LOGIC: Verifica la existencia del mapa antes de cargar.
 * ############################################################################
 */

class CaminoManager extends ChangeNotifier {
  static final CaminoManager _instance = CaminoManager._internal();
  factory CaminoManager() => _instance;
  CaminoManager._internal();

  String _caminoActivo = "camino_de_ucles";
  List<Map<String, dynamic>> _etapasCargadas = [];
  List<Map<String, dynamic>> etapasMemorizadas = [];

  final Map<String, String> nombresCaminos = {
    "camino_del_norte": "Camino del Norte",
    "camino_ingles": "Camino Inglés",
    "camino_de_madrid": "Camino de Madrid",
    "camino_de_ucles": "Camino de Uclés",
    "jorgeada": "Jorgeada",
  };

  String get caminoActivo => _caminoActivo;
  String get nombreVisual =>
      nombresCaminos[_caminoActivo] ?? "Camino Seleccionado";
  List<Map<String, dynamic>> get etapas => _etapasCargadas;
  String get rutaTrack => "assets/data/$_caminoActivo/track.json";
  String get carpetaHitos => "assets/data/$_caminoActivo/hitos/";

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    String? guardado = prefs.getString('camino_folder_id');
    if (guardado != null && nombresCaminos.containsKey(guardado)) {
      _caminoActivo = guardado;
    }
    await cargarEtapasDesdeAssets();
  }

  // --- GESTIÓN DE MAPAS OFFLINE (MBTILES) ---

  /// Obtiene la ruta local donde se guardaría el mapa del camino activo
  Future<String> get localMapPath async {
    final directory = await getApplicationDocumentsDirectory();
    return '${directory.path}/$_caminoActivo.mbtiles';
  }

  /// Comprueba si el mapa ya está descargado
  Future<bool> mapaEstaDescargado() async {
    final path = await localMapPath;
    return File(path).exists();
  }

  /// Descarga el archivo MBTiles desde Firebase Storage
  Future<void> descargarMapaActual() async {
    try {
      final String pathLocal = await localMapPath;
      final String fileName = '$_caminoActivo.mbtiles';

      // Referencia a Firebase Storage (Carpeta 'mapas')
      final storageRef =
          FirebaseStorage.instance.ref().child('mapas/$fileName');
      final String downloadUrl = await storageRef.getDownloadURL();

      debugPrint("🛰️ Descargando mapa desde: $downloadUrl");

      final dio = Dio();
      await dio.download(
        downloadUrl,
        pathLocal,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            debugPrint(
                "📦 Descargando: ${(received / total * 100).toStringAsFixed(0)}%");
          }
        },
      );

      debugPrint("✅ Mapa guardado en: $pathLocal");
      notifyListeners();
    } catch (e) {
      debugPrint("❌ Error descargando mapa: $e");
      rethrow;
    }
  }

  Future<void> limpiarMapasInstalados() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final List<FileSystemEntity> entities = directory.listSync();
      for (var entity in entities) {
        if (entity.path.endsWith('.mbtiles')) {
          await entity.delete();
          debugPrint("🗑️ Borrado: ${entity.path}");
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint("❌ Error limpiando mapas: $e");
    }
  }

  // --- CARGA DE DATOS ---

  Future<void> cargarEtapasDesdeAssets() async {
    try {
      final AssetManifest manifest =
          await AssetManifest.loadFromAssetBundle(rootBundle);
      final List<String> archivos = manifest
          .listAssets()
          .where((key) =>
              key.contains('/$_caminoActivo/hitos/') && key.endsWith('.json'))
          .toList();

      if (archivos.isEmpty) return;

      // Ordenación numérica de etapas
      archivos.sort((a, b) {
        final matchA = RegExp(r'\d+').firstMatch(a.split('/').last);
        final matchB = RegExp(r'\d+').firstMatch(b.split('/').last);
        if (matchA != null && matchB != null) {
          return int.parse(matchA.group(0)!)
              .compareTo(int.parse(matchB.group(0)!));
        }
        return a.compareTo(b);
      });

      List<Map<String, dynamic>> tempEtapas = [];
      List<Map<String, dynamic>> tempMem = [];

      for (var path in archivos) {
        final String content = await rootBundle.loadString(path);
        final dynamic data = json.decode(content);
        if (data is List) {
          for (var item in data) _procesarNodo(item, path, tempEtapas, tempMem);
        } else if (data is Map && data.containsKey('etapas')) {
          for (var e in data['etapas'])
            _procesarNodo(e, path, tempEtapas, tempMem);
        }
      }

      _etapasCargadas = tempEtapas;
      etapasMemorizadas = tempMem;
      notifyListeners();
    } catch (e) {
      debugPrint("Error assets: $e");
    }
  }

  void _procesarNodo(Map<String, dynamic> e, String path,
      List<Map<String, dynamic>> le, List<Map<String, dynamic>> lm) {
    int num = e['numero'] ?? (le.length + 1);
    LatLng? pIn;
    LatLng? pFi;

    if (e.containsKey('localidades')) {
      var locs = e['localidades'] as List;
      pIn = LatLng(locs.first['coordenadas']['lat'].toDouble(),
          locs.first['coordenadas']['lon'].toDouble());
      pFi = LatLng(locs.last['coordenadas']['lat'].toDouble(),
          locs.last['coordenadas']['lon'].toDouble());
    } else if (e.containsKey('info_geografica')) {
      var geo = e['info_geografica']['coordenadas_gps'];
      pIn = LatLng(geo['inicio'][0].toDouble(), geo['inicio'][1].toDouble());
      pFi = LatLng(geo['fin'][0].toDouble(), geo['fin'][1].toDouble());
    }

    le.add({
      "id": num,
      "numero": num,
      "nombre": e['nombre'] ?? "Etapa $num",
      "rutaJson": path,
      "raw_data": e
    });
    if (pIn != null && pFi != null)
      lm.add({"numero": num, "inicio": pIn, "fin": pFi});
  }

  Future<void> cambiarCamino(String nombre) async {
    String id = normalizarId(nombre);
    if (nombresCaminos.containsKey(id)) {
      _caminoActivo = id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('camino_folder_id', _caminoActivo);
      await cargarEtapasDesdeAssets();
    }
  }

  String normalizarId(String n) {
    String s = n.toLowerCase().trim().replaceAll(' ', '_');
    s = s
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (s.contains("ucles")) return "camino_de_ucles";
    if (s.contains("madrid")) return "camino_de_madrid";
    if (s.contains("norte")) return "camino_del_norte";
    if (s.contains("ingles")) return "camino_ingles";
    if (s.contains("jorgeada")) return "jorgeada";
    return s;
  }
}
