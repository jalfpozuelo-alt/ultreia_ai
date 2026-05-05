// PATH: lib/features/mapa/mapa_real_page.dart
// v14.2 - RESTAURACIÓN TOTAL: TRACK AZUL (GROSOR 4.5) + BANDERAS PEQUEÑAS + MBTILES

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gpx/gpx.dart';
import 'package:latlong2/latlong.dart';
import 'package:mbtiles/mbtiles.dart' as mbt;
import 'package:path_provider/path_provider.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';

class MapaRealPage extends StatefulWidget {
  final Map<String, dynamic>? etapaSeleccionada;
  const MapaRealPage({super.key, this.etapaSeleccionada});

  @override
  State<MapaRealPage> createState() => _MapaRealPageState();
}

class _MapaRealPageState extends State<MapaRealPage>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<CompassEvent>? _compassStream;
  StreamSubscription<QuerySnapshot>? _socialStream;
  StreamSubscription<QuerySnapshot>? _peregrinosStream;

  List<Polyline> _polylinesFondoAzul = [];
  List<Polyline> _polylineEtapaAmarilla = [];
  List<FlSpot> _puntosElevacionEtapa = [];
  List<Wpt> _puntosGpxRaw = [];
  List<Marker> _mensajesMarkers = [];
  List<Marker> _peregrinosMarkers = [];

  double _minEle = 0, _maxEle = 0, _distanciaEtapaTotal = 0;
  double _miRumbo = 0.0;
  FlSpot? _miSpotEnPerfil;

  bool _cargandoSistema = true;
  bool _esperandoGeolocalizacion = true;
  bool _autoGuiar = true;
  LatLng _miPosicion = const LatLng(40.4167, -3.7033);
  Position? _ultimaPosicionGrabada;

  List<mbt.MbTiles> _repositoriosOffline = [];
  bool _usoMapaOffline = false;

  final String _urlMapTiler =
      "https://api.maptiler.com/maps/basic-v2/256/{z}/{x}/{y}.png?key=mpUsjvBHTJvbD7RLwkHD";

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
    _peregrinosStream?.cancel();
    for (var repo in _repositoriosOffline) {
      repo.dispose();
    }
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _inicializarMandoGeografico() async {
    await _prepararMotorMapasDinamico();
    await _cargarTrackFondoAzul();
    await _cargarTrackEtapaAmarillo();
    if (mounted) setState(() => _cargandoSistema = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activarRadarSocial();
      _activarRadarPeregrinos();
      _obtenerPrimeraPosicionReal();
    });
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
          } catch (_) {}
        }
      }
      if (mounted)
        setState(() {
          _repositoriosOffline = reposTemp;
          _usoMapaOffline = _repositoriosOffline.isNotEmpty;
        });
    } catch (_) {}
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
      if (p.speed > 0.6) {
        _miRumbo = _calcularBearing(_miPosicion, nuevaPos);
      }
      setState(() {
        _miPosicion = nuevaPos;
        _ultimaPosicionGrabada = p;
        _sincronizarAltimetria(_miPosicion);
      });
      if (_autoGuiar)
        _mapController.move(_miPosicion, _mapController.camera.zoom);
    });

    _compassStream = FlutterCompass.events?.listen((event) {
      if (!mounted || !_autoGuiar || (_ultimaPosicionGrabada?.speed ?? 0) > 0.5)
        return;
      double? heading = event.heading;
      if (heading != null) {
        if ((heading - _miRumbo).abs() > 1.5) {
          setState(() => _miRumbo = heading);
          try {
            _mapController.rotate(-_miRumbo);
          } catch (_) {}
        }
      }
    });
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

  Future<void> _cargarTrackFondoAzul() async {
    try {
      final manager = CaminoManager();
      final String response = await rootBundle.loadString(manager.rutaTrack);
      final dynamic data = json.decode(response);
      List<Polyline> listadoAzul = [];

      void extraer(dynamic item) {
        if (item is Map) {
          List? coords;
          if (item.containsKey('geometry')) {
            coords = item['geometry']['coordinates'];
          } else if (item.containsKey('coordinates')) {
            coords = item['coordinates'];
          }

          if (coords != null) {
            String type = item.containsKey('geometry')
                ? item['geometry']['type']
                : item['type'];
            if (type == 'LineString') {
              List<LatLng> pts = coords
                  .map((c) => LatLng(c[1].toDouble(), c[0].toDouble()))
                  .toList();
              listadoAzul.add(Polyline(
                  points: pts,
                  color: azulOficial,
                  strokeWidth: 4.5,
                  strokeJoin: StrokeJoin.round));
            } else if (type == 'MultiLineString') {
              for (var segment in coords) {
                List<LatLng> pts = (segment as List)
                    .map((c) => LatLng(c[1].toDouble(), c[0].toDouble()))
                    .toList();
                listadoAzul.add(Polyline(
                    points: pts,
                    color: azulOficial,
                    strokeWidth: 4.5,
                    strokeJoin: StrokeJoin.round));
              }
            }
          }
        }
      }

      if (data is Map) {
        if (data.containsKey('features')) {
          for (var f in data['features']) {
            extraer(f);
          }
        } else if (data.containsKey('geometries')) {
          for (var g in data['geometries']) {
            extraer(g);
          }
        } else {
          extraer(data);
        }
      }
      if (mounted) setState(() => _polylinesFondoAzul = listadoAzul);
    } catch (e) {
      debugPrint("Error cargando track.json: $e");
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
          _minEle = math.min(_minEle, p.ele!);
          _maxEle = math.max(_maxEle, p.ele!);
        }
      }
      setState(() {
        _polylineEtapaAmarilla = [
          Polyline(
              points: ptsMapa,
              color: amarilloOficial,
              strokeWidth: 6.0,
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
    setState(() => _miSpotEnPerfil =
        (dMin < 60 && idx != -1) ? _puntosElevacionEtapa[idx] : null);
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
            final data = doc.data() as Map<String, dynamic>;
            return Marker(
                point: LatLng(double.parse(data['lat'].toString()),
                    double.parse(data['lng'].toString())),
                child: const Icon(Icons.flag, color: rojoAlerta));
          }).toList());
    });
  }

  void _activarRadarPeregrinos() {
    _peregrinosStream = FirebaseFirestore.instance
        .collection('users')
        .where('mostrarEnMapa', isEqualTo: true)
        .where('enCamino', isEqualTo: true)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      List<Marker> temp = [];
      final random = math.Random();
      for (var doc in snap.docs) {
        final data = doc.data() as Map<String, dynamic>;
        LatLng? pos;
        final raw = data['ultimaPosicion'];
        if (raw is GeoPoint) {
          pos = LatLng(raw.latitude, raw.longitude);
        } else if (raw != null) {
          try {
            String s = raw.toString().replaceAll(',', '.');
            Iterable<RegExpMatch> matches = RegExp(r"-?\d+\.\d+").allMatches(s);
            if (matches.length >= 2) {
              pos = LatLng(double.parse(matches.elementAt(0).group(0)!),
                  double.parse(matches.elementAt(1).group(0)!));
            }
          } catch (_) {}
        }
        if (pos != null) {
          String n =
              (data['nacionalidad'] ?? "").toString().trim().toUpperCase();
          String flag = (n.contains("FR") || n.contains("FRA"))
              ? "🇫🇷"
              : (n.contains("ES") || n.contains("SPA"))
                  ? "🇪🇸"
                  : "🚩";
          double jLat = (random.nextDouble() - 0.5) * 0.0005;
          double jLng = (random.nextDouble() - 0.5) * 0.0005;
          temp.add(Marker(
            width: 40,
            height: 40,
            point: LatLng(pos.latitude + jLat, pos.longitude + jLng),
            child:
                Center(child: Text(flag, style: const TextStyle(fontSize: 28))),
          ));
        }
      }
      setState(() => _peregrinosMarkers = temp);
    });
  }

  String _convertirISO(String c) {
    if (c.length != 2) return "🚩";
    try {
      return String.fromCharCode(c.codeUnitAt(0) + 127397) +
          String.fromCharCode(c.codeUnitAt(1) + 127397);
    } catch (_) {
      return "🚩";
    }
  }

  void _procesarNuevaUbicacion(Position p) {
    LatLng nPos = LatLng(p.latitude, p.longitude);
    setState(() {
      _miPosicion = nPos;
      _ultimaPosicionGrabada = p;
      _sincronizarAltimetria(_miPosicion);
    });
    if (_autoGuiar) _mapController.move(nPos, 16.0);
  }

  @override
  Widget build(BuildContext context) {
    final int numEtapa = widget.etapaSeleccionada?['numero'] ?? 1;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text("ETAPA $numEtapa",
            style: const TextStyle(
                letterSpacing: 2, fontSize: 13, fontWeight: FontWeight.w900)),
        backgroundColor: azulOficial,
        foregroundColor: amarilloOficial,
        centerTitle: true,
        elevation: 0,
      ),
      body: (_cargandoSistema)
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              _buildPanelGrafico(),
              Expanded(child: _buildCuerpoMapa())
            ]),
    );
  }

  Widget _buildPanelGrafico() {
    final String nombreEtapa =
        widget.etapaSeleccionada?['nombre'] ?? "ETAPA ACTUAL";
    return Container(
      height: 220,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(10, 15, 10, 5),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(
              child: Text(nombreEtapa.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: azulOficial,
                      fontSize: 11))),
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
    double gMaxY = ((_maxEle + 80) / 100).ceilToDouble() * 100;
    return LineChartData(
        minX: 0,
        maxX: _distanciaEtapaTotal,
        minY: gMinY < 0 ? 0 : gMinY,
        maxY: gMaxY,
        gridData: const FlGridData(show: true, horizontalInterval: 100),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: true, reservedSize: 35)),
          bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  interval: 5,
                  getTitlesWidget: (v, m) => Text('${v.toInt()}k',
                      style:
                          const TextStyle(color: Colors.grey, fontSize: 10)))),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: _puntosElevacionEtapa,
            isCurved: true,
            color: azulOficial,
            barWidth: 3,
            dotData: FlDotData(
                show: true,
                getDotPainter: (s, pc, bd, idx) => (_miSpotEnPerfil != null &&
                        (s.x - _miSpotEnPerfil!.x).abs() < 0.15)
                    ? FlDotCirclePainter(
                        radius: 4.5,
                        color: rojoAlerta,
                        strokeWidth: 0,
                        strokeColor: Colors.transparent)
                    : FlDotCirclePainter(radius: 0, color: Colors.transparent)),
            belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(colors: [
                  azulOficial.withOpacity(0.2),
                  azulOficial.withOpacity(0.0)
                ], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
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
          interactionOptions:
              const InteractionOptions(flags: InteractiveFlag.all),
          onPositionChanged: (pos, hasGesture) {
            if (hasGesture && _autoGuiar) setState(() => _autoGuiar = false);
          },
        ),
        children: [
          TileLayer(
              urlTemplate: _urlMapTiler,
              userAgentPackageName: 'com.alfonsopozuelo.ultreia',
              maxZoom: 20),
          for (var repo in _repositoriosOffline)
            TileLayer(
                tileProvider: MbTilesTileProvider(mbtiles: repo),
                maxNativeZoom: 18),
          PolylineLayer(
              polylines: [..._polylinesFondoAzul, ..._polylineEtapaAmarilla]),
          MarkerLayer(markers: _mensajesMarkers),
          MarkerLayer(markers: _peregrinosMarkers),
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
              child: Icon(Icons.my_location,
                  color: _autoGuiar ? amarilloOficial : Colors.white54),
              onPressed: () {
                setState(() => _autoGuiar = true);
                _mapController.move(_miPosicion, 16.0);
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
        Text("MAPA LOCAL ACTIVADO",
            style: TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 9))
      ]),
    );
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
              boxShadow: [
                BoxShadow(color: Colors.black26, blurRadius: 5, spreadRadius: 1)
              ])),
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
