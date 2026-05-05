// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/features/maps/mapa_real_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:gpx/gpx.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

// --- LIBRERÍAS DE MAPAS OFFLINE ---
import 'package:mbtiles/mbtiles.dart' as mbt;
import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';

/**
 * ############################################################################
 * MÓDULO: MapaRealPage - Sistema de Navegación v29.0 (FIX CONST ERROR)
 * ############################################################################
 */

class MapaRealPage extends StatefulWidget {
  final Map<String, dynamic>? etapaSeleccionada;
  const MapaRealPage({super.key, this.etapaSeleccionada});

  @override
  State<MapaRealPage> createState() => _MapaRealPageState();
}

class _MapaRealPageState extends State<MapaRealPage>
    with TickerProviderStateMixin {
  // --- CONTROLADORES ---
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<CompassEvent>? _compassStream;
  StreamSubscription<QuerySnapshot>? _socialStream;

  // --- CAPAS GEOGRÁFICAS ---
  List<Polyline> _polylinesFondoAzul = [];
  List<Polyline> _polylineEtapaAmarilla = [];
  List<FlSpot> _puntosElevacionEtapa = [];
  List<Wpt> _puntosGpxRaw = [];
  List<Marker> _mensajesMarkers = [];

  // --- TELEMETRÍA ---
  double _minEle = 0, _maxEle = 0, _distanciaEtapaTotal = 0;
  double _miRumbo = 0.0;
  FlSpot? _miSpotEnPerfil;

  // --- ESTADO ---
  bool _cargandoSistema = true;
  bool _esperandoGeolocalizacion = true;
  bool _autoGuiar = true;
  LatLng _miPosicion = const LatLng(41.6488, -0.8891);
  Position? _ultimaPosicionGrabada;

  // --- MOTOR OFFLINE ---
  bool _usoMapaOffline = false;
  mbt.MbTiles? _mbtilesRepo;

  static const Color azulOficial = Color(0xFF041E42);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color rojoAlerta = Color(0xFFE53935);
  static const Color grisProyeccion = Color(0xFF333333);

  @override
  void initState() {
    super.initState();
    _inicializarMandoGeografico();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _compassStream?.cancel();
    _socialStream?.cancel();
    _mbtilesRepo?.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _inicializarMandoGeografico() async {
    await _prepararMotorMapas();
    await _cargarTrackFondoAzul();
    await _cargarTrackEtapaAmarillo();
    _activarRadarSocial();
    await _obtenerPrimeraPosicionReal();

    if (mounted) {
      setState(() => _cargandoSistema = false);
    }
  }

  Future<void> _prepararMotorMapas() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final String pathFile = "${directory.path}/jorgeada_v1.mbtiles";

      if (await File(pathFile).exists()) {
        _mbtilesRepo = mbt.MbTiles(mbtilesPath: pathFile);
        setState(() => _usoMapaOffline = true);
        debugPrint("🛰️ MOTOR: Mapa Offline Jorgeada vinculado.");
      }
    } catch (e) {
      debugPrint("⚠️ MOTOR: Error motor de mapas: $e");
    }
  }

  Future<void> _obtenerPrimeraPosicionReal() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    try {
      Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
        timeLimit: const Duration(seconds: 8),
      );
      _procesarNuevaUbicacion(pos);
      if (mounted) setState(() => _esperandoGeolocalizacion = false);
    } catch (_) {
      Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) _procesarNuevaUbicacion(lastKnown);
      if (mounted) setState(() => _esperandoGeolocalizacion = false);
    }
    _activarTelemetriaHibrida();
  }

  double _calcularBearing(LatLng start, LatLng end) {
    double lat1 = start.latitude * math.pi / 180;
    double lon1 = start.longitude * math.pi / 180;
    double lat2 = end.latitude * math.pi / 180;
    double lon2 = end.longitude * math.pi / 180;
    double dLon = lon2 - lon1;
    double y = math.sin(dLon) * math.cos(lat2);
    double x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  void _activarTelemetriaHibrida() {
    _positionStream = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        // <-- CORRECCIÓN: Eliminado 'const'
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
        intervalDuration: const Duration(seconds: 1),
      ),
    ).listen((Position p) {
      if (!mounted) return;
      LatLng viejaPos = _miPosicion;
      LatLng nuevaPos = LatLng(p.latitude, p.longitude);
      double nuevoRumbo = _miRumbo;
      if (p.speed > 0.6) {
        nuevoRumbo = _calcularBearing(viejaPos, nuevaPos);
      }

      setState(() {
        _miPosicion = nuevaPos;
        _ultimaPosicionGrabada = p;
        _miRumbo = nuevoRumbo;
        _sincronizarAltimetria(_miPosicion);
      });

      if (_autoGuiar) {
        _animatedMapMove(_miPosicion, _mapController.camera.zoom, -_miRumbo);
      }
      _reportarUbicacionNube(p);
    });

    _compassStream = FlutterCompass.events?.listen((event) {
      if (!mounted || !_autoGuiar) return;
      if (_ultimaPosicionGrabada == null ||
          _ultimaPosicionGrabada!.speed <= 0.5) {
        double? heading = event.heading;
        if (heading != null) {
          setState(() => _miRumbo = heading);
          _mapController.rotate(-_miRumbo);
        }
      }
    });
  }

  void _animatedMapMove(
      LatLng destLocation, double destZoom, double destRotation) {
    if (!_mapController.camera.center.latitude.isFinite) return;
    final latTween = Tween<double>(
        begin: _mapController.camera.center.latitude,
        end: destLocation.latitude);
    final lngTween = Tween<double>(
        begin: _mapController.camera.center.longitude,
        end: destLocation.longitude);
    final zoomTween =
        Tween<double>(begin: _mapController.camera.zoom, end: destZoom);
    final rotationTween =
        Tween<double>(begin: _mapController.camera.rotation, end: destRotation);
    final controller = AnimationController(
        duration: const Duration(milliseconds: 500), vsync: this);
    final animation =
        CurvedAnimation(parent: controller, curve: Curves.fastOutSlowIn);
    controller.addListener(() {
      _mapController.move(
          LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
          zoomTween.evaluate(animation));
      _mapController.rotate(rotationTween.evaluate(animation));
    });
    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed) controller.dispose();
    });
    controller.forward();
  }

  void _procesarNuevaUbicacion(Position p) {
    setState(() {
      _miPosicion = LatLng(p.latitude, p.longitude);
      _ultimaPosicionGrabada = p;
      _sincronizarAltimetria(_miPosicion);
    });
  }

  Future<void> _cargarTrackFondoAzul() async {
    try {
      final manager = CaminoManager();
      String path = manager.rutaTrack;
      final String response = await rootBundle.loadString(path);
      final data = json.decode(response);
      List<Polyline> listadoAzul = [];
      void procesarGeometria(Map<String, dynamic> geom) {
        if (geom['type'] == 'LineString' || geom['type'] == 'MultiLineString') {
          List<List<dynamic>> coords = (geom['type'] == 'LineString')
              ? [geom['coordinates']]
              : List<List<dynamic>>.from(geom['coordinates']);
          for (var seg in coords) {
            List<LatLng> pts = seg
                .map((c) => LatLng(double.parse(c[1].toString()),
                    double.parse(c[0].toString())))
                .toList();
            listadoAzul.add(Polyline(
                points: pts,
                color: azulOficial.withOpacity(0.85),
                strokeWidth: 4.0,
                strokeJoin: StrokeJoin.round));
          }
        }
      }

      if (data['features'] != null) {
        for (var f in data['features']) {
          if (f['geometry'] != null) procesarGeometria(f['geometry']);
        }
      } else if (data['geometries'] != null) {
        for (var g in data['geometries']) {
          procesarGeometria(g);
        }
      }
      setState(() => _polylinesFondoAzul = listadoAzul);
    } catch (e) {
      debugPrint("❌ Error Track Azul: $e");
    }
  }

  Future<void> _cargarTrackEtapaAmarillo() async {
    try {
      final manager = CaminoManager();
      final int n = widget.etapaSeleccionada?['numero'] ?? 1;
      String folder = manager.carpetaHitos.split('/data/')[1].split('/')[0];
      final String xml =
          await rootBundle.loadString('assets/data/$folder/$n.gpx');
      final gpx = GpxReader().fromString(xml);
      if (gpx.trks.isEmpty) return;
      _puntosGpxRaw = gpx.trks.first.trksegs.first.trkpts;
      List<LatLng> ptsMapa = [];
      List<FlSpot> spots = [];
      double dAcum = 0;
      for (int i = 0; i < _puntosGpxRaw.length; i++) {
        Wpt p = _puntosGpxRaw[i];
        ptsMapa.add(LatLng(p.lat!, p.lon!));
        if (p.ele != null) {
          if (i > 0)
            dAcum += Geolocator.distanceBetween(_puntosGpxRaw[i - 1].lat!,
                    _puntosGpxRaw[i - 1].lon!, p.lat!, p.lon!) /
                1000;
          spots.add(FlSpot(dAcum, p.ele!));
          if (i == 0) {
            _minEle = p.ele!;
            _maxEle = p.ele!;
          }
          if (p.ele! < _minEle) _minEle = p.ele!;
          if (p.ele! > _maxEle) _maxEle = p.ele!;
        }
      }
      setState(() {
        _polylineEtapaAmarilla = [
          Polyline(
              points: ptsMapa,
              color: amarilloOficial,
              strokeWidth: 7.0,
              strokeJoin: StrokeJoin.round)
        ];
        _puntosElevacionEtapa = spots;
        _distanciaEtapaTotal = dAcum;
      });
    } catch (_) {}
  }

  void _sincronizarAltimetria(LatLng p) {
    if (_puntosGpxRaw.isEmpty || _puntosElevacionEtapa.isEmpty) return;
    double dMin = double.infinity;
    int idx = 0;
    for (int i = 0; i < _puntosGpxRaw.length; i++) {
      double d = Geolocator.distanceBetween(p.latitude, p.longitude,
          _puntosGpxRaw[i].lat!, _puntosGpxRaw[i].lon!);
      if (d < dMin) {
        dMin = d;
        idx = i;
      }
    }
    if (dMin < 100 && idx < _puntosElevacionEtapa.length) {
      setState(() => _miSpotEnPerfil = _puntosElevacionEtapa[idx]);
    } else {
      setState(() => _miSpotEnPerfil = null);
    }
  }

  void _activarRadarSocial() {
    final tresDias = DateTime.now().subtract(const Duration(days: 3));
    _socialStream = FirebaseFirestore.instance
        .collection('tablon')
        .where('fecha', isGreaterThan: tresDias)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      List<Marker> markers = [];
      for (var doc in snap.docs) {
        final data = doc.data();
        if (data['lat'] == null) continue;
        markers.add(Marker(
          point: LatLng(double.parse(data['lat'].toString()),
              double.parse(data['lng'].toString())),
          width: 40,
          height: 40,
          child: GestureDetector(
              onTap: () => _mostrarAviso(data, rojoAlerta),
              child: const Icon(Icons.flag, color: rojoAlerta, size: 30)),
        ));
      }
      setState(() => _mensajesMarkers = markers);
    });
  }

  void _mostrarAviso(Map<String, dynamic> data, Color c) {
    String emisor = data['nombre'] ?? data['name'] ?? "Peregrino Anónimo";
    String fechaStr = data['fecha'] != null
        ? DateFormat('dd/MM HH:mm')
            .format((data['fecha'] as Timestamp).toDate())
        : "--:--";
    showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        builder: (ctx) => SafeArea(
            child: Container(
                padding: const EdgeInsets.all(25),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(data['tipo']?.toUpperCase() ?? "AVISO",
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: c,
                              letterSpacing: 1.5)),
                      const Divider(height: 30),
                      Text("EMISOR: $emisor",
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12)),
                      Text("FECHA: $fechaStr",
                          style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 20),
                      Text(data['mensajeOriginal'] ?? "",
                          style: const TextStyle(
                              fontSize: 16, fontStyle: FontStyle.italic)),
                      const SizedBox(height: 25),
                      SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: azulOficial),
                              child: const Text("CERRAR",
                                  style: TextStyle(color: Colors.white))))
                    ]))));
  }

  void _reportarUbicacionNube(Position p) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    FirebaseFirestore.instance.collection('users').doc(user.uid).update({
      'lat': p.latitude,
      'lng': p.longitude,
      'haciendo_camino': true
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text("MAPA DE LA ETAPA",
            style: TextStyle(
                letterSpacing: 2, fontSize: 13, fontWeight: FontWeight.w900)),
        backgroundColor: azulOficial,
        foregroundColor: amarilloOficial,
        centerTitle: true,
        elevation: 0,
      ),
      body: (_cargandoSistema || _esperandoGeolocalizacion)
          ? const Center(child: CircularProgressIndicator(color: azulOficial))
          : Column(children: [
              _buildPanelGrafico(),
              Expanded(child: _buildCuerpoMapa()),
            ]),
    );
  }

  Widget _buildPanelGrafico() {
    return Container(
      height: 220,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(10, 15, 10, 5),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(
              widget.etapaSeleccionada?['nombre']?.toUpperCase() ??
                  "ETAPA ACTUAL",
              style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: azulOficial,
                  fontSize: 11)),
          Text("${_distanciaEtapaTotal.toStringAsFixed(1)} KM",
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: azulOficial,
                  fontSize: 11)),
        ]),
        const SizedBox(height: 15),
        Expanded(child: LineChart(_getChartData())),
      ]),
    );
  }

  LineChartData _getChartData() {
    double gMinY = ((_minEle - 80) / 100).floorToDouble() * 100;
    if (gMinY < 0) gMinY = 0;
    double gMaxY = ((_maxEle + 80) / 100).ceilToDouble() * 100;
    return LineChartData(
        minX: 0,
        maxX: _distanciaEtapaTotal,
        minY: gMinY,
        maxY: gMaxY,
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(
          leftTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: true, reservedSize: 35)),
          bottomTitles: AxisTitles(
              sideTitles:
                  SideTitles(showTitles: true, reservedSize: 22, interval: 5)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: _puntosElevacionEtapa,
            isCurved: true,
            color: azulOficial,
            barWidth: 3,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(colors: [
                  azulOficial.withOpacity(0.2),
                  azulOficial.withOpacity(0.0)
                ], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
          ),
          if (_miSpotEnPerfil != null)
            LineChartBarData(
              spots: [_miSpotEnPerfil!],
              dotData: FlDotData(
                  show: true,
                  getDotPainter: (s, pc, bd, idx) => FlDotCirclePainter(
                      radius: 5,
                      color: rojoAlerta,
                      strokeWidth: 1.5,
                      strokeColor: Colors.white)),
            )
        ]);
  }

  Widget _buildCuerpoMapa() {
    return Stack(children: [
      FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _miPosicion,
          initialZoom: 16,
          minZoom: 6,
          maxZoom: 17,
          onPositionChanged: (pos, hasGesture) {
            if (hasGesture && _autoGuiar) setState(() => _autoGuiar = false);
          },
          interactionOptions:
              const InteractionOptions(flags: InteractiveFlag.all),
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.ultreia.app',
          ),
          if (_usoMapaOffline && _mbtilesRepo != null)
            TileLayer(
              tileProvider: MbTilesTileProvider(mbtiles: _mbtilesRepo!),
            ),
          PolylineLayer(polylines: _polylinesFondoAzul),
          PolylineLayer(polylines: _polylineEtapaAmarilla),
          MarkerLayer(markers: _mensajesMarkers),
          MarkerLayer(markers: [
            Marker(
                point: _miPosicion,
                width: 150,
                height: 150,
                child: Transform.rotate(
                    angle: (_miRumbo * math.pi / 180),
                    child: _buildMarcadorDireccional()))
          ]),
        ],
      ),
      if (_usoMapaOffline)
        Positioned(
            top: 20,
            left: 20,
            child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.8),
                    borderRadius: BorderRadius.circular(10)),
                child: const Text("IGN OFFLINE",
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 10)))),
      Positioned(
          bottom: 25,
          right: 20,
          child: FloatingActionButton(
              heroTag: "btnPos",
              backgroundColor: azulOficial,
              child: Icon(Icons.my_location,
                  color: _autoGuiar ? amarilloOficial : Colors.white),
              onPressed: () {
                setState(() => _autoGuiar = true);
                _mapController.move(_miPosicion, 16.0);
                _mapController.rotate(0);
              })),
    ]);
  }

  Widget _buildMarcadorDireccional() {
    return Stack(alignment: Alignment.center, children: [
      CustomPaint(
          size: const Size(150, 150),
          painter: VisionConePainter(color: grisProyeccion)),
      Container(
          width: 25,
          height: 25,
          decoration: const BoxDecoration(
              color: azulOficial,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 5)])),
    ]);
  }
}

class VisionConePainter extends CustomPainter {
  final Color color;
  VisionConePainter({required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = ui.Gradient.radial(Offset(size.width / 2, size.height / 2),
          size.width / 2, [color.withOpacity(0.4), color.withOpacity(0.0)]);
    final ui.Path path = ui.Path();
    path.moveTo(size.width / 2, size.height / 2);
    path.arcTo(
        Rect.fromCircle(
            center: Offset(size.width / 2, size.height / 2),
            radius: size.width / 2),
        -math.pi / 2 - (math.pi / 6),
        math.pi / 3,
        false);
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant VisionConePainter oldDelegate) =>
      oldDelegate.color != color;
}
