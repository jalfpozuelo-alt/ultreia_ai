// PATH: lib/features/social/tablon_page.dart
// v13.0 - SOLUCIÓN DEFINITIVA - USA manager.etapas (CON NOMBRES REALES)

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/**
 * ############################################################################
 * MÓDULO: TablonPage - SEGMENTADO, ÉTICO Y PROTEGIDO (v13.0)
 * ############################################################################
 */

const Color azulOficial = Color(0xFF0D3B66);
const Color amarilloOficial = Color(0xFFFFCC00);

class TablonPage extends StatefulWidget {
  final String? mensajeIdResaltado;
  const TablonPage({super.key, this.mensajeIdResaltado});

  @override
  State<TablonPage> createState() => _TablonPageState();
}

class _TablonPageState extends State<TablonPage> {
  String _idiomaLectura = 'Español';
  String? _filtroTipo;
  String? _filtroEtapa;
  bool _soloMisMensajes = false;
  bool _isValidando = false;
  bool _permiteRespuestas = true;
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;

  final Map<String, String> _idiomasLabels = {
    'Español': 'ES',
    'English': 'EN',
    'Français': 'FR',
    'Deutsch': 'DE',
    'Korean': 'KO',
  };

  // --- LÓGICA DE FILTRO ÉTICO ---
  bool _esContenidoInapropiado(String texto) {
    final listadoNegro = [
      'puto',
      'puta',
      'mierda',
      'gilipollas',
      'cabron',
      'cabrón',
      'joder',
      'maricon',
      'hijo de puta',
      'idiota',
      'estupido',
      'estúpido'
    ];
    final textoLimpio = texto.toLowerCase();
    for (var palabra in listadoNegro) {
      if (textoLimpio.contains(palabra)) return true;
    }
    return false;
  }

  Future<void> _marcarTodoComoLeido(List<QueryDocumentSnapshot> docs) async {
    if (_uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'avisos_leidos_$_uid';
    List<String> leidos = prefs.getStringList(key) ?? [];
    bool huboCambios = false;
    for (var doc in docs) {
      if (!leidos.contains(doc.id)) {
        leidos.add(doc.id);
        huboCambios = true;
      }
    }
    if (huboCambios) await prefs.setStringList(key, leidos);
  }

  @override
  Widget build(BuildContext context) {
    final manager = CaminoManager();
    final DateTime haceTresDias =
        DateTime.now().subtract(const Duration(days: 3));

    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xFFF4F1E1),
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.close, color: amarilloOficial),
              onPressed: () => context.go('/home'),
            ),
            title: Text("TABLÓN ${manager.nombreVisual.toUpperCase()}",
                style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: Colors.white)),
            backgroundColor: azulOficial,
            centerTitle: true,
            actions: [_buildLanguageSelector()],
          ),
          body: Column(
            children: [
              _buildBarraFiltros(),
              Expanded(
                  child: _buildUniversalTablon(
                      manager.nombreVisual, haceTresDias)),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: azulOficial,
            onPressed: _mostrarDialogoHonor,
            icon:
                const Icon(Icons.add_comment, color: amarilloOficial, size: 20),
            label: const Text("PUBLICAR",
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12)),
          ),
        ),
        if (_isValidando) _buildLoadingOverlay(),
      ],
    );
  }

  Widget _buildLanguageSelector() {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _idiomaLectura,
        icon: const Padding(
            padding: EdgeInsets.only(right: 15),
            child: Icon(Icons.translate, color: amarilloOficial, size: 18)),
        dropdownColor: azulOficial,
        onChanged: (v) => setState(() => _idiomaLectura = v!),
        items: _idiomasLabels.keys
            .map((l) => DropdownMenuItem(
                value: l,
                child: Text(_idiomasLabels[l]!,
                    style: const TextStyle(color: Colors.white, fontSize: 11))))
            .toList(),
      ),
    );
  }

  Widget _buildBarraFiltros() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      color: Colors.white,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            FilterChip(
              label: const Text("MIS MENSAJES",
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
              selected: _soloMisMensajes,
              onSelected: (v) => setState(() => _soloMisMensajes = v),
              selectedColor: amarilloOficial,
            ),
            const SizedBox(width: 8),
            _filtroChip(_filtroTipo ?? "TIPO", _filtroTipo != null, () {
              if (_filtroTipo != null)
                setState(() => _filtroTipo = null);
              else
                _seleccionarFiltro("tipo");
            }),
            const SizedBox(width: 8),
            _filtroChip(_filtroEtapa ?? "ETAPA", _filtroEtapa != null, () {
              if (_filtroEtapa != null)
                setState(() => _filtroEtapa = null);
              else
                _seleccionarFiltro("etapa");
            }),
            if (_filtroTipo != null || _soloMisMensajes || _filtroEtapa != null)
              IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.red, size: 18),
                  onPressed: () => setState(() {
                        _filtroTipo = null;
                        _filtroEtapa = null;
                        _soloMisMensajes = false;
                      })),
          ],
        ),
      ),
    );
  }

  Widget _filtroChip(String label, bool sel, VoidCallback onTap) => ChoiceChip(
        label: Text(label.toUpperCase(),
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
        selected: sel,
        onSelected: (v) => onTap(),
        selectedColor: amarilloOficial.withOpacity(0.5),
      );

  Widget _buildUniversalTablon(String camino, DateTime fecha) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('tablon')
          .where('camino_ref', isEqualTo: camino)
          .where('fecha', isGreaterThan: fecha)
          .orderBy('fecha', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(
              child: CircularProgressIndicator(color: azulOficial));
        final docs = snapshot.data!.docs;
        if (docs.isNotEmpty) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _marcarTodoComoLeido(docs));
        }

        List<QueryDocumentSnapshot> list = [];
        Set<String> batchesProcesados = {};
        for (var doc in docs) {
          final data = doc.data() as Map<String, dynamic>;
          if (_soloMisMensajes && data['autorId'] != _uid) continue;
          if (_filtroTipo != null && data['tipo'] != _filtroTipo) continue;
          if (_filtroEtapa != null &&
              !data['etapa'].toString().contains(_filtroEtapa!)) continue;
          if (data['batchId'] != null) {
            if (batchesProcesados.contains(data['batchId'])) continue;
            batchesProcesados.add(data['batchId']);
          }
          list.add(doc);
        }

        if (list.isEmpty)
          return const Center(
              child: Text("No hay avisos recientes.",
                  style: TextStyle(fontSize: 12, color: Colors.grey)));
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 100),
          itemCount: list.length,
          itemBuilder: (context, i) => _AvisoCard(
              doc: list[i],
              uidActual: _uid,
              idiomaDestino: _idiomaLectura,
              isHighlighted: list[i].id == widget.mensajeIdResaltado),
        );
      },
    );
  }

  void _mostrarDialogoHonor() {
    showDialog(
        context: context,
        builder: (c) => AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Text("CÓDIGO DE HONOR",
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: azulOficial)),
              content: const Text(
                  "Te comprometes a publicar información veraz y respetuosa. El sistema filtrará automáticamente lenguaje inapropiado."),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text("CANCELAR")),
                ElevatedButton(
                    style:
                        ElevatedButton.styleFrom(backgroundColor: azulOficial),
                    onPressed: () {
                      Navigator.pop(c);
                      _abrirEditor();
                    },
                    child: const Text("ACEPTO",
                        style: TextStyle(color: Colors.white)))
              ],
            ));
  }

  void _abrirEditor() {
    final msgC = TextEditingController();
    final keyC = TextEditingController();
    String tipo = "Comunidad";
    String modoUbicacion = "GPS";
    bool mostrarTelefono = false;
    double? latM;
    double? lngM;
    String nLug = "";

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => Container(
          decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("NUEVO MENSAJE",
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 15),
                SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      _tipoBtn(setS, tipo, "Alerta", Icons.warning_amber,
                          Colors.red, (v) => setS(() => tipo = v)),
                      _tipoBtn(setS, tipo, "Servicio", Icons.local_shipping,
                          Colors.blue, (v) => setS(() => tipo = v)),
                      _tipoBtn(setS, tipo, "Comunidad", Icons.people,
                          Colors.green, (v) => setS(() => tipo = v)),
                      _tipoBtn(setS, tipo, "Extravío", Icons.search_off,
                          Colors.orange, (v) => setS(() => tipo = v)),
                    ])),
                const Divider(height: 30),
                SwitchListTile(
                    dense: true,
                    title: const Text("PERMITIR RESPUESTAS",
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold)),
                    value: _permiteRespuestas,
                    activeColor: azulOficial,
                    onChanged: (v) => setS(() => _permiteRespuestas = v)),
                SwitchListTile(
                    dense: true,
                    title: const Text("MOSTRAR MI TELÉFONO",
                        style: TextStyle(fontSize: 12)),
                    value: mostrarTelefono,
                    activeColor: azulOficial,
                    onChanged: (v) => setS(() => mostrarTelefono = v)),
                const SizedBox(height: 10),
                const Text("¿DÓNDE UBICAR?",
                    style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey)),
                const SizedBox(height: 12),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ubiBtn(modoUbicacion == "GPS", Icons.gps_fixed,
                          "GPS REAL", () => setS(() => modoUbicacion = "GPS")),
                      _ubiBtn(
                          modoUbicacion == "MAPA", Icons.place, "ELEGIR ETAPA",
                          () async {
                        final res = await _seleccionarEtapaDialog(context);
                        if (res != null) {
                          setS(() {
                            modoUbicacion = "MAPA";
                            latM = res['lat'];
                            lngM = res['lng'];
                            nLug = res['nombre'];
                          });
                        }
                      }),
                      _ubiBtn(
                          modoUbicacion == "CAMINO",
                          Icons.alt_route_rounded,
                          "TODO EL CAMINO",
                          () => setS(() => modoUbicacion = "CAMINO")),
                    ]),
                if (modoUbicacion == "MAPA" && nLug.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text("📍 $nLug",
                          style: const TextStyle(
                              fontSize: 10,
                              color: Colors.green,
                              fontWeight: FontWeight.bold))),
                if (modoUbicacion == "CAMINO")
                  Padding(
                      padding: const EdgeInsets.only(top: 15),
                      child: TextField(
                          controller: keyC,
                          obscureText: true,
                          decoration: const InputDecoration(
                              labelText: "CLAVE DE AUTORIZACIÓN",
                              border: OutlineInputBorder()))),
                const SizedBox(height: 20),
                TextField(
                    controller: msgC,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        hintText: "¿Qué quieres compartir?",
                        border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(15))))),
                const SizedBox(height: 15),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: azulOficial,
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15))),
                  onPressed: () {
                    if (modoUbicacion == "CAMINO" && keyC.text != "1313")
                      return;
                    if (msgC.text.trim().isEmpty) return;
                    if (_esContenidoInapropiado(msgC.text)) {
                      HapticFeedback.vibrate();
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text(
                              "Tu mensaje contiene palabras no permitidas"),
                          backgroundColor: Colors.red));
                      return;
                    }
                    Navigator.pop(c);
                    _publicarFinal(msgC.text, tipo, modoUbicacion, latM, lngM,
                        mostrarTelefono, nLug);
                  },
                  child: const Text("PUBLICAR",
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _publicarFinal(String txt, String tip, String mod, double? lt,
      double? lg, bool tel, String lug) async {
    setState(() => _isValidando = true);
    try {
      final manager = CaminoManager();
      final user = FirebaseAuth.instance.currentUser;
      final uDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user?.uid)
          .get();
      final uData = uDoc.data() ?? {};
      final String phone = tel ? (uData['telefono'] ?? "") : "";
      final DateTime cad = DateTime.now().add(const Duration(days: 3));

      if (mod == "CAMINO") {
        String bId = "batch_${DateTime.now().millisecondsSinceEpoch}";
        WriteBatch b = FirebaseFirestore.instance.batch();
        for (var e in manager.etapasMemorizadas) {
          final pos = e['inicio'];
          if (pos is LatLng) {
            b.set(FirebaseFirestore.instance.collection('tablon').doc(), {
              'autorId': user?.uid,
              'nombre': uData['nombre'],
              'mensajeOriginal': txt,
              'tipo': tip,
              'camino_ref': manager.nombreVisual,
              'etapa': "Aviso Global",
              'lat': pos.latitude,
              'lng': pos.longitude,
              'fecha': FieldValue.serverTimestamp(),
              'fecha_borrado': Timestamp.fromDate(cad),
              'permiteRespuestas': false,
              'batchId': bId,
              'telefono': phone
            });
          }
        }
        await b.commit();
      } else {
        double flat = lt ?? 0;
        double flng = lg ?? 0;
        String fEt = lug.isNotEmpty ? lug : "Punto Ruta";
        if (mod == "GPS") {
          Position p = await Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.high);
          flat = p.latitude;
          flng = p.longitude;
          try {
            List<Placemark> pm = await placemarkFromCoordinates(flat, flng);
            if (pm.isNotEmpty) fEt = pm[0].locality ?? "Ruta";
          } catch (_) {}
        }
        await FirebaseFirestore.instance.collection('tablon').add({
          'autorId': user?.uid,
          'nombre': uData['nombre'],
          'mensajeOriginal': txt,
          'tipo': tip,
          'camino_ref': manager.nombreVisual,
          'etapa': fEt,
          'lat': flat,
          'lng': flng,
          'fecha': FieldValue.serverTimestamp(),
          'fecha_borrado': Timestamp.fromDate(cad),
          'permiteRespuestas': _permiteRespuestas,
          'telefono': phone
        });
      }
    } finally {
      if (mounted) setState(() => _isValidando = false);
    }
  }

  void _seleccionarFiltro(String modo) {
    final manager = CaminoManager();
    showModalBottomSheet(
        context: context,
        builder: (c) => modo == "tipo"
            ? ListView(
                shrinkWrap: true,
                children: ["Alerta", "Servicio", "Comunidad", "Extravío"]
                    .map((t) => ListTile(
                        title: Text(t),
                        onTap: () {
                          setState(() => _filtroTipo = t);
                          Navigator.pop(c);
                        }))
                    .toList())
            : ListView.builder(
                itemCount: manager.etapas.length,
                itemBuilder: (context, i) {
                  final e = manager.etapas[i];
                  return ListTile(
                      title: Text(e['nombre']),
                      onTap: () {
                        setState(() => _filtroEtapa = e['nombre']);
                        Navigator.pop(c);
                      });
                }));
  }

  Future<Map<String, dynamic>?> _seleccionarEtapaDialog(
      BuildContext context) async {
    final manager = CaminoManager();
    // CLAVE: Usamos 'manager.etapas' que es la que tiene los nombres, cruzando con memorizadas para coordenadas
    return await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => SimpleDialog(
              title: const Text("SELECCIONAR ETAPA"),
              children: manager.etapas.map((e) {
                // Buscamos las coordenadas en etapasMemorizadas por número
                final coords = manager.etapasMemorizadas.firstWhere(
                    (m) => m['numero'] == e['numero'],
                    orElse: () => {});
                return ListTile(
                    title: Text(e['nombre']),
                    onTap: () {
                      if (coords['inicio'] != null) {
                        Navigator.pop(c, {
                          'lat': coords['inicio'].latitude,
                          'lng': coords['inicio'].longitude,
                          'nombre': e['nombre']
                        });
                      }
                    });
              }).toList(),
            ));
  }

  Widget _tipoBtn(StateSetter setS, String cur, String val, IconData icon,
          Color col, Function(String) onSel) =>
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: InkWell(
              onTap: () => onSel(val),
              child: Column(children: [
                CircleAvatar(
                    radius: 20,
                    backgroundColor: cur == val ? col : Colors.grey[200],
                    child: Icon(icon,
                        color: cur == val ? Colors.white : Colors.grey,
                        size: 18)),
                const SizedBox(height: 4),
                Text(val.toUpperCase(),
                    style: TextStyle(
                        fontSize: 7,
                        fontWeight:
                            cur == val ? FontWeight.bold : FontWeight.normal,
                        color: cur == val ? col : Colors.grey))
              ])));
  Widget _ubiBtn(bool sel, IconData icon, String label, VoidCallback onTap) =>
      InkWell(
          onTap: onTap,
          child: Column(children: [
            Icon(icon, color: sel ? azulOficial : Colors.grey),
            Text(label,
                style: TextStyle(
                    fontSize: 8, color: sel ? azulOficial : Colors.grey))
          ]));
  Widget _buildLoadingOverlay() => Container(
      color: azulOficial.withOpacity(0.8),
      child: const Center(
          child: CircularProgressIndicator(color: amarilloOficial)));
}

class _AvisoCard extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  final String? uidActual;
  final String idiomaDestino;
  final bool isHighlighted;
  const _AvisoCard(
      {required this.doc,
      this.uidActual,
      required this.idiomaDestino,
      this.isHighlighted = false});
  String _formatCaducidad(Timestamp? f) {
    if (f == null) return "Vence pronto";
    final diff = f.toDate().difference(DateTime.now());
    return diff.inDays > 0
        ? "Vence en ${diff.inDays}d"
        : diff.inHours > 0
            ? "Vence en ${diff.inHours}h"
            : "Vence en minutos";
  }

  @override
  Widget build(BuildContext context) {
    final d = doc.data() as Map<String, dynamic>;
    final bool permite = d['permiteRespuestas'] ?? true;
    final bool esGlobal = d['batchId'] != null;
    Color col = d['tipo'] == "Alerta"
        ? Colors.red
        : d['tipo'] == "Servicio"
            ? Colors.blue
            : d['tipo'] == "Extravío"
                ? Colors.orange
                : Colors.green;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: isHighlighted
              ? Border.all(color: amarilloOficial, width: 2.5)
              : null,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
          leading: const CircleAvatar(
              backgroundColor: azulOficial,
              child: Icon(Icons.person, color: Colors.white, size: 18)),
          title: Row(children: [
            Text("${d['nombre']}".toUpperCase(),
                style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    color: azulOficial)),
            if (esGlobal) ...[
              const SizedBox(width: 6),
              const Icon(Icons.public, size: 12, color: Colors.red)
            ]
          ]),
          subtitle: Text(
              d['fecha'] != null
                  ? DateFormat('dd MMM, HH:mm')
                      .format((d['fecha'] as Timestamp).toDate())
                  : "Pendiente...",
              style: const TextStyle(fontSize: 9)),
          trailing: Chip(
              label: Text("${d['tipo']}".toUpperCase(),
                  style: const TextStyle(
                      fontSize: 8,
                      color: Colors.white,
                      fontWeight: FontWeight.bold)),
              backgroundColor: col,
              padding: EdgeInsets.zero),
        ),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Text(esGlobal ? "📍 TODO EL CAMINO" : "📍 ${d['etapa']}",
                style: TextStyle(
                    color: col, fontWeight: FontWeight.bold, fontSize: 9))),
        Padding(
            padding: const EdgeInsets.all(15),
            child: Text(d['mensajeOriginal'] ?? "",
                style: const TextStyle(fontSize: 13.5, height: 1.3))),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
            child: Row(children: [
              const Icon(Icons.timer_outlined, size: 10, color: Colors.grey),
              const SizedBox(width: 4),
              Text(_formatCaducidad(d['fecha_borrado']),
                  style: const TextStyle(
                      fontSize: 8,
                      color: Colors.grey,
                      fontWeight: FontWeight.bold))
            ])),
        if (permite && !esGlobal)
          _HiloRespuestas(doc: doc, uidActual: uidActual),
        if (uidActual == d['autorId'])
          Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: Colors.redAccent),
                  onPressed: () async {
                    if (esGlobal && d['batchId'] != null) {
                      final q = await FirebaseFirestore.instance
                          .collection('tablon')
                          .where('batchId', isEqualTo: d['batchId'])
                          .get();
                      for (var doc in q.docs) doc.reference.delete();
                    } else {
                      doc.reference.delete();
                    }
                  }))
      ]),
    );
  }
}

class _HiloRespuestas extends StatefulWidget {
  final QueryDocumentSnapshot doc;
  final String? uidActual;
  const _HiloRespuestas({required this.doc, this.uidActual});
  @override
  State<_HiloRespuestas> createState() => _HiloRespuestasState();
}

class _HiloRespuestasState extends State<_HiloRespuestas> {
  bool _exp = false;
  final _respC = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: widget.doc.reference
          .collection('respuestas')
          .orderBy('fecha')
          .snapshots(),
      builder: (context, snap) {
        int count = snap.hasData ? snap.data!.docs.length : 0;
        return Column(children: [
          const Divider(height: 1),
          ListTile(
              dense: true,
              leading: Icon(
                  _exp ? Icons.keyboard_arrow_up : Icons.forum_outlined,
                  size: 16,
                  color: azulOficial),
              title: Text(count == 0 ? "RESPONDER" : "VER RESPUESTAS ($count)",
                  style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: azulOficial)),
              onTap: () => setState(() => _exp = !_exp)),
          if (_exp) ...[
            if (count > 0)
              ...snap.data!.docs.map((r) => Container(
                  padding: const EdgeInsets.all(8),
                  margin:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
                  decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(10)),
                  child: Text(
                      "${r['nombreAutor']?.toString().toUpperCase() ?? 'ALGUIEN'}: ${r['texto']}",
                      style: const TextStyle(fontSize: 10)))),
            Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                          controller: _respC,
                          style: const TextStyle(fontSize: 12),
                          decoration: const InputDecoration(
                              hintText: "Escribir...",
                              border: InputBorder.none,
                              isDense: true))),
                  IconButton(
                      icon:
                          const Icon(Icons.send, size: 18, color: azulOficial),
                      onPressed: () async {
                        if (_respC.text.isEmpty) return;
                        final user = FirebaseAuth.instance.currentUser;
                        final uD = await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user?.uid)
                            .get();
                        if (_TablonPageState()
                            ._esContenidoInapropiado(_respC.text)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text("Lenguaje inapropiado"),
                                  backgroundColor: Colors.red));
                          return;
                        }
                        await widget.doc.reference
                            .collection('respuestas')
                            .add({
                          'texto': _respC.text,
                          'autorId': user?.uid,
                          'nombreAutor': uD.data()?['nombre'] ?? 'Peregrino',
                          'fecha': FieldValue.serverTimestamp()
                        });
                        _respC.clear();
                      })
                ]))
          ]
        ]);
      },
    );
  }
}
