import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:geolocator/geolocator.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:math';
import 'package:ultreia_ai/core/managers/camino_manager.dart';

class MapaDiarioPage extends StatefulWidget {
  final List<QueryDocumentSnapshot> recuerdos;

  const MapaDiarioPage({super.key, required this.recuerdos});

  @override
  State<MapaDiarioPage> createState() => _MapaDiarioPageState();
}

class _MapaDiarioPageState extends State<MapaDiarioPage> {
  static const LatLng santiagoCoords = LatLng(42.8806, -8.5446);
  Set<Marker> _marcadores = {};
  Set<Polyline> _polylines = {};
  bool _cargando = true;
  GoogleMapController? _mapController;

  @override
  void initState() {
    super.initState();
    _inicializarTodo();
  }

  Future<void> _inicializarTodo() async {
    // 1. Cargar el trazado auténtico
    await _cargarGeometriaDelCaminoActivo();
    // 2. Procesar los hitos (Sellos y Recuerdos)
    await _procesarHitos();

    if (mounted) setState(() => _cargando = false);
  }

  // EXCELENCIA: Obtención del ID de forma robusta
  Future<void> _cargarGeometriaDelCaminoActivo() async {
    try {
      final manager = CaminoManager();
      String? caminoId;

      // Intentamos obtener el ID del manager (buscando nombres alternativos comunes)
      // Si falla, lo extraemos de la primera etapa memorizada
      if (manager.etapasMemorizadas.isNotEmpty) {
        caminoId = manager.etapasMemorizadas.first['caminoId']?.toString();
      }

      if (caminoId == null || caminoId.isEmpty) {
        debugPrint("MapaDiario: No se pudo determinar el ID del camino.");
        return;
      }

      final String jsonString =
          await rootBundle.loadString('assets/rutas/$caminoId.json');
      final List<dynamic> data = jsonDecode(jsonString);

      List<LatLng> puntosReales = data
          .map((e) => LatLng(double.parse(e['lat'].toString()),
              double.parse(e['lng'].toString())))
          .toList();

      setState(() {
        _polylines.add(Polyline(
          polylineId: PolylineId("camino_real_$caminoId"),
          points: puntosReales,
          color: const Color(0xFF041E42).withOpacity(0.7),
          width: 3,
        ));
      });
    } catch (e) {
      debugPrint("Error al cargar trazado dinámico: $e");
    }
  }

  Future<void> _procesarHitos() async {
    Set<Marker> tmpMarkers = {};
    Map<String, int> colisiones = {};

    // Santiago como meta
    tmpMarkers.add(
      Marker(
        markerId: const MarkerId("santiago_meta"),
        position: santiagoCoords,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow),
        infoWindow: const InfoWindow(title: "Santiago de Compostela"),
      ),
    );

    for (var doc in widget.recuerdos) {
      final data = doc.data() as Map<String, dynamic>;
      if (data['lat'] != null && data['lng'] != null) {
        final bool esSello = data['esSello'] == true;
        final bool tieneFoto =
            data['fotoUrl'] != null && data['fotoUrl'].toString().isNotEmpty;

        double lat = double.parse(data['lat'].toString());
        double lng = double.parse(data['lng'].toString());

        // Dispersión para evitar solapamientos
        String key = "${lat.toStringAsFixed(4)}_${lng.toStringAsFixed(4)}";
        if (colisiones.containsKey(key)) {
          colisiones[key] = colisiones[key]! + 1;
          double offset = 0.00015 * colisiones[key]!;
          lat += offset * sin(colisiones[key]!);
          lng += offset * cos(colisiones[key]!);
        } else {
          colisiones[key] = 0;
        }

        // Selección de emoji puro según excelencia
        String emoji = "📌";
        if (esSello)
          emoji = "🕹️";
        else if (tieneFoto) emoji = "📸";

        tmpMarkers.add(
          Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(lat, lng),
            icon: await _crearIconoEmojiPuro(emoji),
            onTap: () => _verDetalle(data, esSello),
          ),
        );
      }
    }
    _marcadores = tmpMarkers;
  }

  Future<BitmapDescriptor> _crearIconoEmojiPuro(String emoji) async {
    const double size = 60.0;
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);

    TextPainter painter = TextPainter(textDirection: TextDirection.ltr);
    painter.text = TextSpan(text: emoji, style: const TextStyle(fontSize: 40));
    painter.layout();
    painter.paint(canvas, const Offset(0, 0));

    final img = await pictureRecorder
        .endRecording()
        .toImage(size.toInt(), size.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.fromBytes(data!.buffer.asUint8List());
  }

  void _centrarEnMiPosicion() async {
    try {
      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(
          LatLng(position.latitude, position.longitude), 12));
    } catch (e) {
      if (widget.recuerdos.isNotEmpty) {
        final last = widget.recuerdos.first.data() as Map<String, dynamic>;
        _mapController?.animateCamera(
            CameraUpdate.newLatLngZoom(LatLng(last['lat'], last['lng']), 12));
      }
    }
  }

  void _verDetalle(Map<String, dynamic> data, bool esSello) {
    final String? fotoPath = data['fotoUrl'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
            color: Color(0xFFFDFCF0),
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 30),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 20),
          if (esSello)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                  color: Colors.amber[100],
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.amber)),
              child: const Text("📜 SELLADO DE CREDENCIAL",
                  style: TextStyle(
                      color: Colors.brown,
                      fontWeight: FontWeight.bold,
                      fontSize: 11)),
            ),
          if (fotoPath != null && File(fotoPath).existsSync())
            ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Image.file(File(fotoPath),
                    width: double.infinity, height: 200, fit: BoxFit.contain)),
          const SizedBox(height: 15),
          Text(data['tituloPersonalizado'] ?? "Hito del Camino",
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF041E42))),
          if (!esSello)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Text(data['contenido'] ?? "",
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14)),
            ),
          const SizedBox(height: 10),
          Text("📍 ${data['etapaNombre'] ?? ''}",
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("MI RUTA INTERACTIVA",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF041E42),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : GoogleMap(
              initialCameraPosition:
                  const CameraPosition(target: santiagoCoords, zoom: 6),
              markers: _marcadores,
              polylines: _polylines,
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              onMapCreated: (controller) {
                _mapController = controller;
                _centrarEnMiPosicion();
              },
            ),
    );
  }
}
