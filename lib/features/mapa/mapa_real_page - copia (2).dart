// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// v6.0 - FULL PREMIUM RESTORE (TRACK AZUL + CHART FIX + OFFLINE)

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

  // --- MOTOR MULTI-OFFLINE ---
  List<mbt.MbTiles> _repositoriosOffline = [];
  bool _usoMapaOffline = false;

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
    for (var repo in _repositoriosOffline) {
      repo.dispose();
    }
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _inicializarMandoGeografico() async {
    await _prepararMotorMapasDinamico();
    await _cargarTrackFondoAzul(); // Restaurado según v21.6
    await _cargarTrackEtapaAmarillo();
    _activarRadarSocial();
    await _obtenerPrimeraPosicionReal();
    if (mounted) setState(() => _cargandoSistema = false);
  }

  Future<void> _prepararMotorMapasDinamico() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final List<FileSystemEntity> files = directory.listSync();
      List<mbt.MbTiles> reposTemp = [];

      for (var file in files) {
        if (file is File && file.path.toLowerCase().endsWith('.mbtiles')) {
          try {
            final repo = mbt.MbTiles(mbtilesPath: file.path);
            reposTemp.add(repo);
          } catch (e) {
            debugPrint("Error Motor: $e");
          }
        }
      }
      if (mounted)
        setState(() {
          _repositoriosOffline = reposTemp;
          _usoMapaOffline = _repositoriosOffline.isNotEmpty;
        });
    } catch (e) {
      debugPrint("Error Scan: $e");
    }
  }

  Future<void> _obtenerPrimeraPosicionReal() async {
    try {
      Position pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.bestForNavigation,
          timeLimit: const Duration(seconds: 5));
      _procesarNuevaUbicacion(pos);
    } catch (_) {
      Position? last = await Geolocator.getLastKnownPosition();
      if (last != null) _procesarNuevaUbicacion(last);
    }
    if (mounted) setState(() => _esperandoGeolocalizacion = false);
    _activarTelemetriaHibrida();
  }

  void _activarTelemetriaHibrida() {
    _positionStream = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 2),
    ).listen((Position p) {
      if (!mounted) return;
      LatLng nuevaPos = LatLng(p.latitude, p.longitude);
      if (p.speed > 0.6) _miRumbo = p.heading;
      setState(() {
        _miPosicion = nuevaPos;
        _ultimaPosicionGrabada = p;
        _sincronizarAltimetria(_miPosicion);
      });
      if (_autoGuiar)
        _animatedMapMove(_miPosicion, _mapController.camera.zoom, -_miRumbo);
    });

    _compassStream = FlutterCompass.events?.listen((event) {
      if (!mounted || !_autoGuiar || (_ultimaPosicionGrabada?.speed ?? 0) > 0.5)
        return;
      double? heading = event.heading;
      if (heading != null) {
        setState(() => _miRumbo = heading);
        _mapController.rotate(-_miRumbo);
      }
    });
  }

  void _animatedMapMove(
      LatLng destLocation, double destZoom, double destRotation) {
    final controller = AnimationController(
        duration: const Duration(milliseconds: 500), vsync: this);
    final animation =
        CurvedAnimation(parent: controller, curve: Curves.fastOutSlowIn);
    controller.addListener(() {
      if (!mounted) return;
      _mapController.move(
        LatLng(
            Tween<double>(
                    begin: _mapController.camera.center.latitude,
                    end: destLocation.latitude)
                .evaluate(animation),
            Tween<double>(
                    begin: _mapController.camera.center.longitude,
                    end: destLocation.longitude)
                .evaluate(animation)),
        Tween<double>(begin: _mapController.camera.zoom, end: destZoom)
            .evaluate(animation),
      );
      _mapController.rotate(Tween<double>(
              begin: _mapController.camera.rotation, end: destRotation)
          .evaluate(animation));
    });
    controller.forward().then((_) => controller.dispose());
  }

  // --- CARGA DEL TRACK AZUL (RESTORED v21.6) ---
  Future<void> _cargarTrackFondoAzul() async {
    try {
      final manager = CaminoManager();
      final String response = await rootBundle.loadString(manager.rutaTrack);
      final data = json.decode(response);
      List<Polyline> listadoAzul = [];

      void procesar(Map<String, dynamic> geom) {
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
                strokeWidth: 5.0,
                strokeJoin: StrokeJoin.round));
          }
        }
      }

      if (data['features'] != null) {
        for (var f in data['features']) {
          if (f['geometry'] != null) procesar(f['geometry']);
        }
      } else if (data['geometries'] != null) {
        for (var g in data['geometries']) {
          procesar(g);
        }
      }
      setState(() => _polylinesFondoAzul = listadoAzul);
    } catch (e) {
      debugPrint("Error Alfonso Pozuelo - Track Azul: $e");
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
    int idx = -1;
    for (int i = 0; i < _puntosGpxRaw.length; i++) {
      double d = Geolocator.distanceBetween(p.latitude, p.longitude,
          _puntosGpxRaw[i].lat!, _puntosGpxRaw[i].lon!);
      if (d < dMin) {
        dMin = d;
        idx = i;
      }
    }
    // Lógica del punto rojo (se activa a menos de 100m)
    setState(() => _miSpotEnPerfil =
        (dMin < 100 && idx != -1) ? _puntosElevacionEtapa[idx] : null);
  }

  void _activarRadarSocial() {
    _socialStream = FirebaseFirestore.instance
        .collection('tablon')
        .where('fecha',
            isGreaterThan: DateTime.now().subtract(const Duration(days: 3)))
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      setState(() => _mensajesMarkers = snap.docs.map((doc) {
            final data = doc.data();
            return Marker(
                point: LatLng(double.parse(data['lat'].toString()),
                    double.parse(data['lng'].toString())),
                child: const Icon(Icons.flag, color: rojoAlerta));
          }).toList());
    });
  }

  void _procesarNuevaUbicacion(Position p) {
    setState(() {
      _miPosicion = LatLng(p.latitude, p.longitude);
      _ultimaPosicionGrabada = p;
      _sincronizarAltimetria(_miPosicion);
    });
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
          elevation: 0),
      body: (_cargandoSistema)
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              _buildPanelGrafico(),
              Expanded(child: _buildCuerpoMapa())
            ]),
    );
  }

  Widget _buildPanelGrafico() {
    return Container(
      height: 180,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(5, 10, 15, 5),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(widget.etapaSeleccionada?['nombre']?.toUpperCase() ?? "ETAPA",
                style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: azulOficial,
                    fontSize: 10)),
            Text("${_distanciaEtapaTotal.toStringAsFixed(1)} KM",
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 10))
          ]),
        ),
        const SizedBox(height: 10),
        Expanded(child: LineChart(_getChartData()))
      ]),
    );
  }

  LineChartData _getChartData() {
    double minY = ((_minEle - 50) / 100).floor() * 100.0;
    double maxY = ((_maxEle + 50) / 100).ceil() * 100.0;

    return LineChartData(
      minX: 0,
      maxX: _distanciaEtapaTotal,
      minY: minY,
      maxY: maxY,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 32,
            interval: 100,
            getTitlesWidget: (value, meta) => Text(value.toInt().toString(),
                style: const TextStyle(color: Colors.grey, fontSize: 9)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 20,
            interval: 5,
            getTitlesWidget: (value, meta) => Text("${value.toInt()}k",
                style: const TextStyle(color: Colors.grey, fontSize: 9)),
          ),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
            spots: _puntosElevacionEtapa,
            isCurved: true,
            color: azulOficial,
            barWidth: 2,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(colors: [
                  azulOficial.withOpacity(0.2),
                  azulOficial.withOpacity(0.01)
                ], begin: Alignment.topCenter, end: Alignment.bottomCenter))),
        if (_miSpotEnPerfil != null)
          LineChartBarData(
              spots: [_miSpotEnPerfil!],
              dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, barData, index) =>
                      FlDotCirclePainter(
                          radius: 4.5,
                          color: rojoAlerta,
                          strokeWidth: 0,
                          strokeColor: Colors.transparent)))
      ],
    );
  }

  Widget _buildCuerpoMapa() {
    return Stack(children: [
      FlutterMap(
        mapController: _mapController,
        options: MapOptions(initialCenter: _miPosicion, initialZoom: 15),
        children: [
          Container(color: const Color(0xFFF2F2F2)),
          if (!_usoMapaOffline)
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.ultreia.app',
            ),
          for (var repo in _repositoriosOffline)
            TileLayer(
                tileProvider: MbTilesTileProvider(mbtiles: repo),
                maxNativeZoom: 18),

          PolylineLayer(
              polylines: _polylinesFondoAzul), // Red de caminos completa
          PolylineLayer(polylines: _polylineEtapaAmarilla), // Etapa actual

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
        Positioned(top: 15, left: 15, child: _buildBadgeOffline()),
      Positioned(
          bottom: 25,
          right: 20,
          child: FloatingActionButton(
              backgroundColor: azulOficial,
              child: const Icon(Icons.my_location, color: Colors.white),
              onPressed: () {
                setState(() => _autoGuiar = true);
                _mapController.move(_miPosicion, 15.0);
              })),
    ]);
  }

  Widget _buildBadgeOffline() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
          color: Colors.green.withOpacity(0.9),
          borderRadius: BorderRadius.circular(20)),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.map, color: Colors.white, size: 12),
        SizedBox(width: 6),
        Text("MAPA LOCAL",
            style: TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 9))
      ]),
    );
  }

  Widget _buildMarcadorDireccional() {
    return Stack(alignment: Alignment.center, children: [
      CustomPaint(
          size: const Size(120, 120),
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
          size.width / 2, [color.withOpacity(0.35), color.withOpacity(0.0)]);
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
  bool shouldRepaint(covariant VisionConePainter oldDelegate) => false;
}
