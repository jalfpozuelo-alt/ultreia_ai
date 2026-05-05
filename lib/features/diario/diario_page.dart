// PATH: lib/features/diario/diario_page.dart
// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:ultreia_ai/core/managers/camino_manager.dart';

import 'editor_diario_page.dart';
import 'mapa_diario_page.dart';

/**
 * ############################################################################
 * MÓDULO: DiarioPage - Premium Editorial Edition v24.0 (ANTI-CROP & MULTI-SAVE)
 * ############################################################################
 * CARACTERÍSTICAS DE ÉLITE:
 * 1. MOTOR ANTI-RECORTE: Visualización integra de fotos mediante BoxFit.contain.
 * 2. SOPORTE COLLAGE: Renderizado dinámico de múltiples fotos en el feed.
 * 3. PERSISTENCIA SYNC: Gestión de listas de rutas locales (fotosUrls).
 * 4. EXPORTACIÓN TÉCNICA: Mantenimiento de Credencial y Libro de Autor.
 * ############################################################################
 */

class DiarioPage extends StatefulWidget {
  const DiarioPage({super.key});
  @override
  State<DiarioPage> createState() => _DiarioPageState();
}

class _DiarioPageState extends State<DiarioPage> {
  final String uid = FirebaseAuth.instance.currentUser?.uid ?? "";
  bool _estaProcesando = false;

  final PdfColor colorPrimario = PdfColor.fromHex('#041E42');
  final PdfColor colorAcento = PdfColor.fromHex('#B89550');

  // --- 1. MOTOR DE OPTIMIZACIÓN DE IMÁGENES ---
  Future<Uint8List?> _optimizarImagen(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      final bytes = await file.readAsBytes();
      img.Image? image = img.decodeImage(bytes);
      if (image == null) return null;

      if (image.width > 800) {
        image = img.copyResize(image, width: 800);
      }
      return Uint8List.fromList(img.encodeJpg(image, quality: 85));
    } catch (e) {
      debugPrint("Error Alfonso Pozuelo Image Engine: $e");
      return null;
    }
  }

  // --- 2. MOTOR DE MAPAS ESTÁTICOS ---
  Future<Uint8List?> _getMapa(double lat, double lng) async {
    try {
      final url = Uri.parse("https://maps.googleapis.com/maps/api/staticmap"
          "?center=$lat,$lng"
          "&zoom=14"
          "&size=600x250"
          "&markers=color:red|$lat,$lng"
          "&key=TU_API_KEY_REAL");
      final response = await http.get(url);
      if (response.statusCode == 200) return response.bodyBytes;
      return null;
    } catch (_) {
      return null;
    }
  }

  // --- 3. EXPORTAR: CREDENCIAL OFICIAL (ESTRUCTURA DE TABLA) ---
  Future<void> _exportarCredencialPremium(
      List<QueryDocumentSnapshot> allDocs) async {
    final sellosDocs = allDocs.where((doc) => doc['esSello'] == true).toList();
    if (sellosDocs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text("No hay sellos registrados para generar la credencial.")));
      return;
    }

    setState(() => _estaProcesando = true);
    sellosDocs.sort(
        (a, b) => (a['fecha'] as Timestamp).compareTo(b['fecha'] as Timestamp));

    final pdf = pw.Document(
        title: "Credencial del Peregrino - Alfonso Pozuelo Edition");

    final fonts = await Future.wait([
      PdfGoogleFonts.cinzelBold(),
      PdfGoogleFonts.montserratMedium(),
      PdfGoogleFonts.merriweatherRegular(),
    ]);

    String nombrePeregrino = "Titular de la Credencial";
    try {
      final u =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      nombrePeregrino = u.data()?['nombre'] ?? "Peregrino";
    } catch (_) {}

    List<Map<String, dynamic>> sellosProcesados = [];
    for (var doc in sellosDocs) {
      final data = doc.data() as Map<String, dynamic>;
      Uint8List? imgBytes;

      dynamic fotoData = data['fotoUrl'] ?? data['fotosUrls'];
      String? path;
      if (fotoData is List && fotoData.isNotEmpty)
        path = fotoData[0];
      else if (fotoData is String) path = fotoData;

      if (path != null) {
        imgBytes = await _optimizarImagen(path);
      }
      sellosProcesados.add({
        ...data,
        'imgBytes': imgBytes,
      });
    }

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      header: (context) => pw.Column(children: [
        pw.Text("CREDENCIAL DEL PEREGRINO",
            style: pw.TextStyle(
                font: fonts[0], fontSize: 22, color: colorPrimario)),
        pw.SizedBox(height: 4),
        pw.Text("SISTEMA DE CERTIFICACIÓN DIGITAL DE ETAPAS",
            style: pw.TextStyle(
                font: fonts[1],
                fontSize: 7,
                letterSpacing: 2,
                color: colorAcento)),
        pw.SizedBox(height: 10),
        pw.Divider(thickness: 1, color: colorPrimario),
        pw.SizedBox(height: 15),
      ]),
      build: (context) {
        return [
          pw.Container(
            padding: const pw.EdgeInsets.all(15),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
              color: PdfColors.grey100,
            ),
            child: pw.Row(children: [
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text("TITULAR: ${nombrePeregrino.toUpperCase()}",
                        style: pw.TextStyle(
                            font: fonts[1],
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text(
                        "EMITIDO POR: ULTREIA AI - PROTOCOLO ALFONSO POZUELO",
                        style: pw.TextStyle(
                            fontSize: 6, color: PdfColors.grey600)),
                  ]),
            ]),
          ),
          pw.SizedBox(height: 25),
          pw.Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var sello in sellosProcesados)
                _buildCeldaSelloTecnica(sello, fonts[0], fonts[1], fonts[2]),
            ],
          ),
        ];
      },
      footer: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 20),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text("Página ${context.pageNumber} de ${context.pagesCount}",
                  style: pw.TextStyle(fontSize: 7, color: PdfColors.grey500)),
              pw.Text("© 2026 Alfonso Pozuelo · Todos los derechos reservados",
                  style: pw.TextStyle(
                      fontSize: 7, color: PdfColors.grey500, font: fonts[1])),
            ]),
      ),
    ));

    setState(() => _estaProcesando = false);
    await Printing.layoutPdf(
        onLayout: (format) async => pdf.save(),
        name: 'Credencial_Peregrino.pdf');
  }

  pw.Widget _buildCeldaSelloTecnica(
      Map<String, dynamic> data, pw.Font ft, pw.Font fs, pw.Font fc) {
    final fecha = (data['fecha'] as Timestamp).toDate();
    final Uint8List? imgBytes = data['imgBytes'];

    return pw.Container(
      width: 250,
      height: 180,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
        color: PdfColors.white,
      ),
      child: pw.Column(children: [
        pw.Expanded(
          child: pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            child: pw.Center(
              child: imgBytes != null
                  ? pw.Image(pw.MemoryImage(imgBytes), fit: pw.BoxFit.contain)
                  : pw.Text("SIN IMAGEN",
                      style:
                          pw.TextStyle(fontSize: 6, color: PdfColors.grey300)),
            ),
          ),
        ),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border(
                top: pw.BorderSide(color: PdfColors.grey400, width: 0.5)),
            color: PdfColors.grey50,
          ),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                    data['etapaNombre']?.toString().toUpperCase() ??
                        "UBICACIÓN DESCONOCIDA",
                    maxLines: 1,
                    overflow: pw.TextOverflow.clip,
                    style: pw.TextStyle(
                        font: ft, fontSize: 9, color: colorPrimario)),
                pw.SizedBox(height: 2),
                pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(DateFormat("dd/MM/yyyy · HH:mm").format(fecha),
                          style: pw.TextStyle(
                              font: fs, fontSize: 7, color: colorAcento)),
                      if (data['lat'] != null)
                        pw.Text("VALIDADO GPS",
                            style: pw.TextStyle(
                                fontSize: 5,
                                color: PdfColors.green700,
                                fontWeight: pw.FontWeight.bold)),
                    ]),
              ]),
        ),
      ]),
    );
  }

  // --- 4. EXPORTAR: LIBRO EDITORIAL ---
  Future<void> _exportarLibroPremium(
      List<QueryDocumentSnapshot> allDocs) async {
    if (allDocs.isEmpty) return;
    setState(() => _estaProcesando = true);
    allDocs.sort(
        (a, b) => (a['fecha'] as Timestamp).compareTo(b['fecha'] as Timestamp));
    final pdf = pw.Document(title: "Mi Camino - Alfonso Pozuelo Edition");
    final fonts = await Future.wait([
      PdfGoogleFonts.cinzelBold(),
      PdfGoogleFonts.montserratMedium(),
      PdfGoogleFonts.merriweatherRegular(),
      PdfGoogleFonts.merriweatherItalic()
    ]);
    final fontTitulo = fonts[0];
    final fontSubtitulo = fonts[1];
    final fontCuerpo = fonts[2];
    final fontItalic = fonts[3];
    String nombrePeregrino = "Peregrino";
    String nombreCamino = "CAMINO DE SANTIAGO";
    String rangoFechas = "";
    try {
      final userDoc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (userDoc.exists) {
        nombrePeregrino = userDoc.data()?['nombre'] ?? "Peregrino";
        nombreCamino = userDoc.data()?['caminoActual'] ?? "CAMINO DE SANTIAGO";
      }
      final fInicio = (allDocs.first['fecha'] as Timestamp).toDate();
      final fFin = (allDocs.last['fecha'] as Timestamp).toDate();
      rangoFechas =
          "REALIZADO DEL ${DateFormat('d/MM/yyyy').format(fInicio)} AL ${DateFormat('d/MM/yyyy').format(fFin)}";
    } catch (_) {}

    dynamic portadaData =
        allDocs.first['fotoUrl'] ?? allDocs.first['fotosUrls'];
    String? pathPortada;
    if (portadaData is List && portadaData.isNotEmpty)
      pathPortada = portadaData[0];
    else if (portadaData is String) pathPortada = portadaData;

    Uint8List? optimizedPortada;
    if (pathPortada != null)
      optimizedPortada = await _optimizarImagen(pathPortada);

    pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Stack(children: [
              if (optimizedPortada != null)
                pw.FullPage(
                    ignoreMargins: true,
                    child: pw.Image(pw.MemoryImage(optimizedPortada),
                        fit: pw.BoxFit.cover)),
              pw.Container(
                  decoration: pw.BoxDecoration(
                      gradient: pw.LinearGradient(
                          begin: pw.Alignment.topCenter,
                          end: pw.Alignment.bottomCenter,
                          colors: [
                    const PdfColor.fromInt(0x00000000),
                    const PdfColor(0, 0, 0, 0.85)
                  ]))),
              pw.Padding(
                  padding: const pw.EdgeInsets.all(60),
                  child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.end,
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text("MI CAMINO",
                            style: pw.TextStyle(
                                font: fontTitulo,
                                fontSize: 50,
                                color: PdfColors.white)),
                        pw.Container(height: 3, width: 80, color: colorAcento),
                        pw.SizedBox(height: 15),
                        pw.Text(nombreCamino.toUpperCase(),
                            style: pw.TextStyle(
                                font: fontSubtitulo,
                                fontSize: 16,
                                color: PdfColors.grey300,
                                letterSpacing: 4)),
                        pw.SizedBox(height: 5),
                        pw.Text(rangoFechas,
                            style: pw.TextStyle(
                                font: fontSubtitulo,
                                fontSize: 10,
                                color: colorAcento,
                                fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 15),
                        pw.Text("POR $nombrePeregrino",
                            style: pw.TextStyle(
                                font: fontSubtitulo,
                                fontSize: 12,
                                color: PdfColors.white)),
                        pw.SizedBox(height: 40),
                      ])),
            ])));

    String? etapaAnterior;
    List<pw.Widget> contentWidgets = [];
    for (int i = 0; i < allDocs.length; i++) {
      final data = allDocs[i].data() as Map<String, dynamic>;
      final etapaActual = data['etapaNombre'] ?? "Camino";
      if (etapaActual != etapaAnterior) {
        contentWidgets.add(_buildSeparadorEtapa(etapaActual, fontTitulo));
        etapaAnterior = etapaActual;
      }
      final entryWidget = await _generarWidgetContenidoAsync(
          data, i, fontTitulo, fontSubtitulo, fontCuerpo, fontItalic);
      contentWidgets.add(pw.Wrap(children: [entryWidget]));
      contentWidgets.add(pw.SizedBox(height: 50));
    }
    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 50, vertical: 60),
      footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 20),
          child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text("Ultreia AI · Diario del Camino",
                    style: pw.TextStyle(
                        font: fontSubtitulo,
                        fontSize: 8,
                        color: PdfColors.grey500)),
                pw.Text("${context.pageNumber} / ${context.pagesCount}",
                    style: pw.TextStyle(
                        font: fontSubtitulo,
                        fontSize: 8,
                        color: PdfColors.grey500)),
              ])),
      build: (context) => contentWidgets,
    ));
    setState(() => _estaProcesando = false);
    await Printing.layoutPdf(
        onLayout: (format) async => pdf.save(), name: 'Diario_Premium.pdf');
  }

  Future<pw.Widget> _generarWidgetContenidoAsync(Map<String, dynamic> data,
      int index, pw.Font ft, pw.Font fs, pw.Font fc, pw.Font fi) async {
    final contenido = data['contenido'] ?? "";
    dynamic fotoData = data['fotoUrl'] ?? data['fotosUrls'];
    String? path;
    if (fotoData is List && fotoData.isNotEmpty)
      path = fotoData[0];
    else if (fotoData is String) path = fotoData;

    final esSello = data['esSello'] == true;
    final double? lat =
        data['lat'] != null ? (data['lat'] as num).toDouble() : null;
    final double? lng =
        data['lng'] != null ? (data['lng'] as num).toDouble() : null;

    Uint8List? optimizedImg;
    if (path != null) optimizedImg = await _optimizarImagen(path);
    Uint8List? mapaImg;
    if (lat != null && lng != null) mapaImg = await _getMapa(lat, lng);

    if (index == 0)
      return _buildLayoutHero(
          data, optimizedImg, ft, fs, fc, lat, lng, mapaImg);
    if (esSello) return _buildLayoutSello(data, optimizedImg, ft, fs, fc);
    if (contenido.length < 120)
      return _buildLayoutCita(contenido, fi, optimizedImg);
    if (contenido.length > 450)
      return _buildLayoutRevista(
          data, optimizedImg, ft, fs, fc, lat, lng, mapaImg);
    return _buildLayoutMinimal(
        data, optimizedImg, ft, fs, fc, lat, lng, mapaImg);
  }

  pw.Widget _buildSeparadorEtapa(String etapa, pw.Font ft) {
    return pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 30),
        child: pw.Column(children: [
          pw.Divider(thickness: 0.5, color: colorAcento),
          pw.SizedBox(height: 10),
          pw.Text(etapa.toUpperCase(),
              style: pw.TextStyle(
                  font: ft,
                  fontSize: 22,
                  color: colorPrimario,
                  letterSpacing: 2)),
          pw.SizedBox(height: 10),
          pw.Divider(thickness: 0.5, color: colorAcento),
        ]));
  }

  pw.Widget _buildLayoutCita(String texto, pw.Font italicFont, Uint8List? img) {
    return pw.Column(children: [
      pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 40, horizontal: 30),
          decoration: pw.BoxDecoration(
              color: PdfColors.grey50,
              borderRadius: pw.BorderRadius.circular(10)),
          child: pw.Text("“$texto”",
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  font: italicFont,
                  fontSize: 18,
                  lineSpacing: 4,
                  color: colorPrimario))),
      if (img != null)
        pw.Padding(
            padding: const pw.EdgeInsets.only(top: 20),
            child: pw.ConstrainedBox(
                constraints: const pw.BoxConstraints(maxHeight: 280),
                child: pw.Image(pw.MemoryImage(img), fit: pw.BoxFit.contain)))
    ]);
  }

  pw.Widget _buildLayoutHero(
      Map<String, dynamic> data,
      Uint8List? img,
      pw.Font ft,
      pw.Font fs,
      pw.Font fc,
      double? lat,
      double? lng,
      Uint8List? mapa) {
    final fecha = (data['fecha'] as Timestamp).toDate();
    return pw
        .Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(
          DateFormat("EEEE, d MMMM yyyy", "es_ES").format(fecha).toUpperCase(),
          style: pw.TextStyle(font: fs, fontSize: 8, color: colorAcento)),
      pw.SizedBox(height: 8),
      pw.Text(data['tituloPersonalizado'] ?? "CRÓNICA",
          style: pw.TextStyle(font: ft, fontSize: 26, color: colorPrimario)),
      pw.SizedBox(height: 15),
      if (img != null)
        pw.ConstrainedBox(
            constraints: const pw.BoxConstraints(maxHeight: 350),
            child: pw.Image(pw.MemoryImage(img),
                width: double.infinity, fit: pw.BoxFit.contain)),
      pw.SizedBox(height: 15),
      pw.Text(data['contenido'] ?? "",
          style: pw.TextStyle(font: fc, fontSize: 11, lineSpacing: 3.5)),
      if (mapa != null) _buildMapaBox(mapa, fs, lat, lng),
    ]);
  }

  pw.Widget _buildLayoutRevista(
      Map<String, dynamic> data,
      Uint8List? img,
      pw.Font ft,
      pw.Font fs,
      pw.Font fc,
      double? lat,
      double? lng,
      Uint8List? mapa) {
    return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                    child: pw.Text(data['tituloPersonalizado'] ?? "DIARIO",
                        style: pw.TextStyle(
                            font: ft, fontSize: 20, color: colorPrimario))),
                pw.Text(
                    DateFormat("dd/MM/yy")
                        .format((data['fecha'] as Timestamp).toDate()),
                    style: pw.TextStyle(font: fs, fontSize: 8)),
              ]),
          pw.Divider(thickness: 0.5),
          pw.SizedBox(height: 15),
          if (img != null)
            pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 20),
                child: pw.ConstrainedBox(
                    constraints: const pw.BoxConstraints(maxHeight: 280),
                    child: pw.Image(pw.MemoryImage(img),
                        width: double.infinity, fit: pw.BoxFit.contain))),
          pw.Text(data['contenido'] ?? "",
              textAlign: pw.TextAlign.justify,
              style: pw.TextStyle(font: fc, fontSize: 10, lineSpacing: 2.8)),
          if (mapa != null) _buildMapaBox(mapa, fs, lat, lng),
        ]);
  }

  pw.Widget _buildLayoutMinimal(
      Map<String, dynamic> data,
      Uint8List? img,
      pw.Font ft,
      pw.Font fs,
      pw.Font fc,
      double? lat,
      double? lng,
      Uint8List? mapa) {
    return pw
        .Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(children: [
        pw.Text(
            DateFormat("dd MMM")
                .format((data['fecha'] as Timestamp).toDate())
                .toUpperCase(),
            style: pw.TextStyle(font: ft, fontSize: 16, color: colorAcento)),
        pw.SizedBox(width: 15),
        pw.Expanded(
            child: pw.Text(data['tituloPersonalizado'] ?? "",
                style:
                    pw.TextStyle(font: ft, fontSize: 14, color: colorPrimario)))
      ]),
      pw.SizedBox(height: 10),
      if (img != null)
        pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 15),
            child: pw.ConstrainedBox(
                constraints: const pw.BoxConstraints(maxHeight: 300),
                child: pw.Image(pw.MemoryImage(img),
                    width: double.infinity, fit: pw.BoxFit.contain))),
      pw.Text(data['contenido'] ?? "",
          style: pw.TextStyle(font: fc, fontSize: 9.5, lineSpacing: 2.2)),
      if (mapa != null) _buildMapaBox(mapa, fs, lat, lng),
    ]);
  }

  pw.Widget _buildLayoutSello(Map<String, dynamic> data, Uint8List? img,
      pw.Font ft, pw.Font fs, pw.Font fc) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(15),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(
              color: PdfColor(
                  colorAcento.red, colorAcento.green, colorAcento.blue, 0.3)),
          color: PdfColors.grey50),
      child: pw.Row(children: [
        if (img != null)
          pw.Container(
              width: 110,
              height: 110,
              child: pw.Image(pw.MemoryImage(img), fit: pw.BoxFit.contain)),
        pw.SizedBox(width: 20),
        pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
              pw.Text("CERTIFICACIÓN OFICIAL",
                  style:
                      pw.TextStyle(font: fs, fontSize: 7, color: colorAcento)),
              pw.Text(data['etapaNombre'] ?? "PUNTO DE PASO",
                  style: pw.TextStyle(
                      font: ft, fontSize: 14, color: colorPrimario)),
              pw.Text(
                  DateFormat("d MMMM yyyy")
                      .format((data['fecha'] as Timestamp).toDate()),
                  style: pw.TextStyle(font: fc, fontSize: 9)),
            ])),
      ]),
    );
  }

  pw.Widget _buildMapaBox(
      Uint8List mapa, pw.Font fs, double? lat, double? lng) {
    return pw.Container(
        margin: const pw.EdgeInsets.only(top: 15),
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.ConstrainedBox(
                  constraints: const pw.BoxConstraints(maxHeight: 120),
                  child: pw.Image(pw.MemoryImage(mapa),
                      width: double.infinity, fit: pw.BoxFit.cover)),
              pw.SizedBox(height: 4),
              pw.Text("UBICACIÓN GPS: $lat, $lng",
                  style: pw.TextStyle(
                      font: fs, fontSize: 5, color: PdfColors.grey500)),
            ]));
  }

  // --- GESTIÓN DE UI ---

  void _mostrarMenuExportacion(List<QueryDocumentSnapshot> docs) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (c) => Container(
        decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 25),
          const Text("MI HISTORIA DEL CAMINO",
              style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: Color(0xFF041E42),
                  letterSpacing: 1.2)),
          const SizedBox(height: 25),
          _buildExportOption(Icons.auto_stories, "Edición Libro de Autor",
              "Genera un libro narrativo con fotos y mapas.", () {
            Navigator.pop(c);
            _exportarLibroPremium(docs);
          }, isAction: true),
          const SizedBox(height: 10),
          _buildExportOption(Icons.verified, "Credencial de Sellos",
              "Tabla técnica con todos tus sellos y validación GPS.", () {
            Navigator.pop(c);
            _exportarCredencialPremium(docs);
          }),
          const SizedBox(height: 10),
          _buildExportOption(Icons.map_rounded, "Ruta Interactiva",
              "Mapa dinámico con tus recuerdos marcados.", () {
            Navigator.pop(c);
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => MapaDiarioPage(recuerdos: docs)));
          }),
          const SizedBox(height: 15),
          const Divider(),
          TextButton.icon(
              onPressed: () {
                Navigator.pop(c);
                _borrarTodoElDiario();
              },
              icon: const Icon(Icons.delete_forever, color: Colors.red),
              label: const Text("REINICIAR DIARIO COMPLETO",
                  style: TextStyle(
                      color: Colors.red, fontWeight: FontWeight.bold)))
        ]),
      ),
    );
  }

  Future<void> _borrarTodoElDiario() async {
    final bool? confirmar1 = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text("¿BORRAR TODO EL DIARIO?"),
                content: const Text(
                    "Se eliminarán permanentemente recuerdos y sellos."),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text("CANCELAR")),
                  TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text("BORRAR",
                          style: TextStyle(color: Colors.red)))
                ]));
    if (confirmar1 == true) {
      final bool? confirmar2 = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  backgroundColor: Colors.red[900],
                  title: const Text("¿ESTÁS SEGURO?",
                      style: TextStyle(color: Colors.white)),
                  content: const Text("Esta acción es irreversible."),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text("VOLVER",
                            style: TextStyle(color: Colors.white))),
                    TextButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text("ELIMINAR TODO",
                            style: TextStyle(color: Colors.yellow)))
                  ]));
      if (confirmar2 == true) {
        setState(() => _estaProcesando = true);
        try {
          final snapshots = await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .collection('diario')
              .get();
          WriteBatch batch = FirebaseFirestore.instance.batch();
          for (var doc in snapshots.docs) batch.delete(doc.reference);
          await batch.commit();
        } catch (_) {
        } finally {
          if (mounted) setState(() => _estaProcesando = false);
        }
      }
    }
  }

  Future<void> _guardarConLogica(Map<String, dynamic> datos) async {
    setState(() => _estaProcesando = true);
    try {
      String lugarFinal = datos['etapaNombre'] ?? "Sin ubicación";
      double? lat, lng;
      if (datos['docReference'] == null &&
          (datos['esGps'] == true || datos['esSello'] == true)) {
        Position p = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high);
        lat = p.latitude;
        lng = p.longitude;
        if (datos['esSello'] != true) {
          List<Placemark> marks = await placemarkFromCoordinates(lat, lng);
          if (marks.isNotEmpty)
            lugarFinal = "${marks[0].locality}, ${marks[0].administrativeArea}";
        }
      }

      List<String> rutasFinales = [];
      final Directory appDir = await getApplicationDocumentsDirectory();

      if (datos['imageFiles'] != null &&
          (datos['imageFiles'] as List).isNotEmpty) {
        int i = 0;
        for (var file in (datos['imageFiles'] as List<File>)) {
          final String nombreUnico =
              "${datos['esSello'] == true ? "sello" : "recuerdo"}_${DateTime.now().millisecondsSinceEpoch}_$i.jpg";
          final String rutaDestino = "${appDir.path}/$nombreUnico";
          await file.copy(rutaDestino);
          rutasFinales.add(rutaDestino);
          i++;
        }
      } else if (datos['imageFile'] != null) {
        final String nombreUnico =
            "${datos['esSello'] == true ? "sello" : "recuerdo"}_${DateTime.now().millisecondsSinceEpoch}.jpg";
        final String rutaDestino = "${appDir.path}/$nombreUnico";
        await (datos['imageFile'] as File).copy(rutaDestino);
        rutasFinales.add(rutaDestino);
      } else if (datos['fotoUrlExistente'] != null) {
        rutasFinales.add(datos['fotoUrlExistente']);
      }

      final payload = {
        'contenido': datos['contenido'],
        'tituloPersonalizado': datos['tituloPersonalizado'],
        'fecha': Timestamp.fromDate(datos['fecha'] ?? DateTime.now()),
        'etapaNombre': lugarFinal,
        'fotosUrls': rutasFinales,
        'fotoUrl': rutasFinales.isNotEmpty ? rutasFinales[0] : null,
        'lat': lat,
        'lng': lng,
        'esGps': datos['esGps'] ?? false,
        'esSello': datos['esSello'] ?? false,
        'userId': uid,
        'orden': datos['orden'] ?? DateTime.now().millisecondsSinceEpoch
      };
      if (datos['docReference'] == null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('diario')
            .add(payload);
      } else if (datos['esSello'] != true) {
        await (datos['docReference'] as DocumentReference).update(payload);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _estaProcesando = false);
    }
  }

  Future<void> _eliminarEntrada(DocumentReference ref) async {
    final bool? confirmar = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(title: const Text("¿Eliminar?"), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text("NO")),
              TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text("SÍ"))
            ]));
    if (confirmar == true) {
      setState(() => _estaProcesando = true);
      try {
        await ref.delete();
      } finally {
        if (mounted) setState(() => _estaProcesando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color azul = Color(0xFF041E42);
    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      appBar: AppBar(
        title: const Text("MI DIARIO DEL CAMINO",
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        backgroundColor: azul,
        foregroundColor: Colors.white,
        actions: [
          StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .collection('diario')
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty)
                  return const SizedBox();
                return IconButton(
                    icon: const Icon(Icons.ios_share_rounded,
                        color: Color(0xFFFFCD00)),
                    onPressed: () =>
                        _mostrarMenuExportacion(snapshot.data!.docs));
              }),
          const SizedBox(width: 10)
        ],
      ),
      body: _estaProcesando
          ? const Center(child: CircularProgressIndicator(color: azul))
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .collection('diario')
                  .orderBy('fecha', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());
                final docs = snapshot.data!.docs;
                if (docs.isEmpty)
                  return const Center(
                      child: Text("Tu cuaderno está en blanco."));
                return ReorderableListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  onReorder: (oldIdx, newIdx) async {
                    if (newIdx > oldIdx) newIdx -= 1;
                    final items = List.from(docs);
                    final item = items.removeAt(oldIdx);
                    items.insert(newIdx, item);
                    WriteBatch batch = FirebaseFirestore.instance.batch();
                    for (int i = 0; i < items.length; i++)
                      batch.update(items[i].reference,
                          {'orden': (items.length - i) * 1000});
                    await batch.commit();
                  },
                  itemBuilder: (context, index) => _buildLargeCard(docs[index],
                      docs[index].data() as Map<String, dynamic>, azul,
                      key: ValueKey(docs[index].id)),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
          backgroundColor: azul,
          onPressed: () async {
            final res = await Navigator.push(context,
                MaterialPageRoute(builder: (c) => const EditorDiarioPage()));
            if (res != null) _guardarConLogica(res);
          },
          child: const Icon(Icons.add, color: Color(0xFFFFCD00))),
    );
  }

  Widget _buildLargeCard(
      DocumentSnapshot doc, Map<String, dynamic> data, Color azul,
      {required Key key}) {
    final List<dynamic>? fotosUrls = data['fotosUrls'];
    final String? singleFoto = data['fotoUrl'];

    List<String> pathsExistentes = [];
    if (fotosUrls != null) {
      pathsExistentes = fotosUrls
          .map((e) => e.toString())
          .where((p) => File(p).existsSync())
          .toList();
    } else if (singleFoto != null && File(singleFoto).existsSync()) {
      pathsExistentes = [singleFoto];
    }

    final bool tieneFotos = pathsExistentes.isNotEmpty;
    final bool esSello = data['esSello'] == true;
    final DateTime fecha =
        (data['fecha'] as Timestamp?)?.toDate() ?? DateTime.now();

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: esSello
              ? Border.all(color: const Color(0xFFFFCD00), width: 2)
              : null,
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)
          ]),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () async {
          if (esSello) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Sellado oficial.")));
            return;
          }
          final res = await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (c) => EditorDiarioPage(entradaExistente: doc)));
          if (res != null) _guardarConLogica(res);
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (esSello)
            Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: const BoxDecoration(
                    color: Color(0xFFFFCD00),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(12))),
                child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified, size: 14),
                      SizedBox(width: 6),
                      Text("SELLADO OFICIAL",
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 10))
                    ])),
          if (tieneFotos)
            ClipRRect(
                borderRadius: esSello
                    ? BorderRadius.zero
                    : const BorderRadius.vertical(top: Radius.circular(15)),
                child: Container(
                  height: 300,
                  width: double.infinity,
                  color: const Color(0xFF1A1A1A),
                  child: pathsExistentes.length > 1
                      ? GridView.builder(
                          padding: EdgeInsets.zero,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: pathsExistentes.length == 2 ? 1 : 2,
                            crossAxisSpacing: 2,
                            mainAxisSpacing: 2,
                            childAspectRatio:
                                pathsExistentes.length == 2 ? 2.5 : 1.3,
                          ),
                          itemCount: pathsExistentes.length,
                          itemBuilder: (c, i) => Image.file(
                              File(pathsExistentes[i]),
                              fit: BoxFit.contain),
                        )
                      : Image.file(File(pathsExistentes[0]),
                          fit: BoxFit.contain),
                )),
          Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              DateFormat("EEEE, d MMMM yyyy", "es_ES")
                                  .format(fecha)
                                  .toUpperCase(),
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey,
                                  fontWeight: FontWeight.bold)),
                          IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.redAccent, size: 20),
                              onPressed: () => _eliminarEntrada(doc.reference)),
                        ]),
                    const SizedBox(height: 4),
                    Text(data['etapaNombre'] ?? "",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: azul.withOpacity(0.5),
                            fontSize: 11)),
                    const Divider(height: 20),
                    RichText(
                        text: TextSpan(
                            style: const TextStyle(
                                fontSize: 15,
                                color: Colors.black87,
                                height: 1.4),
                            children: [
                          if (data['tituloPersonalizado'] != null &&
                              data['tituloPersonalizado'].toString().isNotEmpty)
                            TextSpan(
                                text: "${data['tituloPersonalizado']}\n",
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                    color: Color(0xFF041E42),
                                    height: 2.0)),
                          if (!esSello) TextSpan(text: data['contenido'] ?? ""),
                        ])),
                  ])),
        ]),
      ),
    );
  }

  Widget _buildExportOption(
      IconData icon, String title, String subtitle, VoidCallback onTap,
      {bool isAction = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
          color: isAction
              ? const Color(0xFFFFCD00).withOpacity(0.1)
              : const Color(0xFFFDFCF0),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
              color: isAction ? const Color(0xFFFFCD00) : Colors.black12)),
      child: ListTile(
          leading: CircleAvatar(
              backgroundColor:
                  isAction ? const Color(0xFFFFCD00) : const Color(0xFF041E42),
              child: Icon(icon,
                  color: isAction ? Colors.black : Colors.white, size: 20)),
          title: Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isAction ? Colors.black : Colors.black87)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
          onTap: onTap),
    );
  }
}
