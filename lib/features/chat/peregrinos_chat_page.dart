// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

// PATH: lib/features/chat/peregrinos_chat_page.dart

import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart'; // Requerido para formato en español
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart' as path_provider;
import 'package:path/path.dart' as p;
import 'package:ultreia_ai/core/managers/camino_manager.dart';

/**
 * ############################################################################
 * MÓDULO: PeregrinosChatPage - CLEAN EDITION v6.4.1 (DYNAMIC DATE & PATH)
 * ############################################################################
 * - FECHA: Corregido hardcode "4 DE ABRIL" por DateTime.now() dinámico.
 * - CONTEXTO: El camino mostrado y filtrado depende de la ficha del peregrino.
 * - CONTADORES: Claridad mantenida según estructura original.
 * ############################################################################
 */

const Color azulMensajePropio = Color(0xFF0A2647);
const Color oroViejo = Color(0xFFB89550);
const Color fondoPremium = Color(0xFFFDFBF7);
const Color verdeBosque = Color(0xFF4A5D23);
const Color grisSuave = Color(0xFFF8F8F8);
const Color grisLino = Color(0xFFECECEC);

class PeregrinosChatPage extends StatefulWidget {
  const PeregrinosChatPage({super.key});
  @override
  State<PeregrinosChatPage> createState() => _PeregrinosChatPageState();
}

class _PeregrinosChatPageState extends State<PeregrinosChatPage> {
  final TextEditingController _mainMsgC = TextEditingController();
  final ScrollController _scrollC = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;

  bool _isUploading = false;
  bool _estaBloqueado = false;
  int _numAvisos = 0;
  Map<String, dynamic>? _replyingTo;
  String _miEtapaActual = "1";
  String _miCaminoActual = "CAMINO FRANCÉS"; // Valor por defecto
  List<String> _listaNegra = [];
  StreamSubscription? _filtrosSub;

  @override
  void initState() {
    super.initState();
    initializeDateFormatting('es_ES', null); // Inicializa idioma español
    _inicializarPagina();
  }

  void _inicializarPagina() {
    _cargarMiPerfil();
    _verificarEstadoBloqueo();
    _limpiarChatAntiguo();
    _escucharFiltrosSeguridad();
  }

  @override
  void dispose() {
    _filtrosSub?.cancel();
    _mainMsgC.dispose();
    _scrollC.dispose();
    super.dispose();
  }

  // --- 🔥 SEGURIDAD Y SHIELD ---
  void _escucharFiltrosSeguridad() {
    _filtrosSub = FirebaseFirestore.instance
        .collection('palabrasProhibidas')
        .doc('filtros')
        .snapshots()
        .listen((doc) {
      if (doc.exists) {
        final raw = doc.data()?['palabrasProhibidas'] as List? ?? [];
        if (mounted) {
          setState(() {
            _listaNegra =
                raw.map((e) => _normalizarTexto(e.toString())).toList();
          });
        }
      }
    });
  }

  String _normalizarTexto(String t) {
    return t
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[áàäâ]'), 'a')
        .replaceAll(RegExp(r'[éèëê]'), 'e')
        .replaceAll(RegExp(r'[íìïî]'), 'i')
        .replaceAll(RegExp(r'[óòöô]'), 'o')
        .replaceAll(RegExp(r'[úùüû]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  // --- PERFIL Y ESTADOS ---
  Future<void> _cargarMiPerfil() async {
    if (_uid == null) return;
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(_uid).get();
    if (doc.exists && mounted) {
      setState(() {
        _miEtapaActual = (doc.data()?['etapaActualNombre'] ?? "1").toString();
        _miCaminoActual =
            (doc.data()?['caminoActual'] ?? "CAMINO FRANCÉS").toString();
        _numAvisos = doc.data()?['avisos_chat'] ?? 0;
      });
    }
  }

  Future<void> _verificarEstadoBloqueo() async {
    if (_uid == null) return;
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(_uid).get();
    if (doc.exists) {
      Timestamp? hasta = doc.data()?['bloqueadoHasta'];
      if (hasta != null && DateTime.now().isBefore(hasta.toDate())) {
        if (mounted) setState(() => _estaBloqueado = true);
      }
    }
  }

  Future<void> _limpiarChatAntiguo() async {
    try {
      final inicioHoy = DateTime(
          DateTime.now().year, DateTime.now().month, DateTime.now().day);
      final query = await FirebaseFirestore.instance
          .collection('chats_social')
          .where('fecha', isLessThan: Timestamp.fromDate(inicioHoy))
          .get();
      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in query.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {}
  }

  // --- MULTIMEDIA ---
  Future<void> _seleccionarImagen(ImageSource source) async {
    if (_estaBloqueado) return;
    final XFile? picked =
        await _picker.pickImage(source: source, imageQuality: 70);
    if (picked == null) return;

    setState(() => _isUploading = true);
    try {
      final dir = await path_provider.getTemporaryDirectory();
      final targetPath = p.join(
          dir.absolute.path, "${DateTime.now().millisecondsSinceEpoch}.jpg");
      var result = await FlutterImageCompress.compressAndGetFile(
          picked.path, targetPath,
          quality: 60);

      if (result != null) {
        String name = p.basename(result.path);
        Reference ref =
            FirebaseStorage.instance.ref().child('chats').child(name);
        await ref.putFile(File(result.path));
        String url = await ref.getDownloadURL();
        await _enviarMensaje(imageUrl: url);
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  // --- ENVÍO ---
  Future<void> _enviarMensaje({String? imageUrl}) async {
    if (_estaBloqueado) return;
    String textoRaw = _mainMsgC.text.trim();
    if (textoRaw.isEmpty && imageUrl == null) return;

    String busqueda = _normalizarTexto(textoRaw);
    bool esToxico =
        _listaNegra.any((p) => p.isNotEmpty && busqueda.contains(p));

    if (esToxico) {
      await _aplicarSancion();
      return;
    }

    final uDoc =
        await FirebaseFirestore.instance.collection('users').doc(_uid).get();
    final uData = uDoc.data() ?? {};

    await FirebaseFirestore.instance.collection('chats_social').add({
      'texto': textoRaw,
      'imagenUrl': imageUrl,
      'autorId': _uid,
      'nombre': uData['nombre'] ?? uData['name'] ?? "Peregrino",
      'fotoUrl': uData['fotoUrl'] ?? uData['photoUrl'] ?? "",
      'etapa': _miEtapaActual,
      'camino_ref': _miCaminoActual,
      'fecha': FieldValue.serverTimestamp(),
      'replyTexto': _replyingTo?['texto'],
      'replyAutor': _replyingTo?['nombre'],
      'reacciones': {},
      'reportes': 0,
      'esToxico': false,
    });

    _mainMsgC.clear();
    setState(() => _replyingTo = null);
    if (_scrollC.hasClients) {
      _scrollC.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  Future<void> _aplicarSancion() async {
    _numAvisos++;
    HapticFeedback.heavyImpact();
    final ref = FirebaseFirestore.instance.collection('users').doc(_uid);
    if (_numAvisos >= 2) {
      DateTime manana = DateTime(
          DateTime.now().year, DateTime.now().month, DateTime.now().day + 1);
      await ref.update({
        'avisos_chat': _numAvisos,
        'bloqueadoHasta': Timestamp.fromDate(manana)
      });
      if (mounted) setState(() => _estaBloqueado = true);
      _dialogoSancion(true);
    } else {
      await ref.update({'avisos_chat': _numAvisos});
      _dialogoSancion(false);
    }
    await FirebaseFirestore.instance.collection('chats_social').add({
      'texto': "Contenido retirado por falta de ética.",
      'autorId': _uid,
      'nombre': "Sistema",
      'fecha': FieldValue.serverTimestamp(),
      'camino_ref': _miCaminoActual,
      'esToxico': true,
    });
    _mainMsgC.clear();
  }

  void _dialogoSancion(bool bloqueo) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(bloqueo ? "ACCESO RESTRINGIDO" : "AVISO DE ÉTICA",
            style: TextStyle(
                color: bloqueo ? Colors.red : oroViejo,
                fontWeight: FontWeight.bold)),
        content: Text(bloqueo
            ? "Expulsado hasta mañana."
            : "Vocabulario inapropiado. Segundo aviso = Bloqueo."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text("ENTENDIDO"))
        ],
      ),
    );
  }

  // --- INTERFAZ ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fondoPremium,
      body: Stack(
        children: [
          Column(
            children: [
              _buildHeader(_miCaminoActual),
              Expanded(child: _buildChatList(_miCaminoActual)),
              if (_replyingTo != null) _buildReplyPreview(),
              _estaBloqueado ? _buildBannerSancion() : _buildInputArea(),
            ],
          ),
          if (_isUploading)
            Container(
              color: Colors.black45,
              child: const Center(
                  child: CircularProgressIndicator(color: oroViejo)),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(String camino) {
    // Generación de fecha dinámica en español
    String fechaHoy =
        DateFormat("d 'DE' MMMM", 'es_ES').format(DateTime.now()).toUpperCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 60, 20, 15),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5)],
      ),
      child: Row(
        children: [
          Image.asset('assets/images/concha.png', width: 42, height: 42),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("CHAT DEL DÍA",
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                Text(camino.toUpperCase(),
                    style: const TextStyle(
                        color: oroViejo,
                        fontWeight: FontWeight.w800,
                        fontSize: 13)),
                Text(fechaHoy, // FECHA DINÁMICA APLICADA
                    style: const TextStyle(
                        color: Colors.black38,
                        fontWeight: FontWeight.bold,
                        fontSize: 11)),
              ],
            ),
          ),
          _buildCounters(camino),
        ],
      ),
    );
  }

  Widget _buildCounters(String camino) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('enCamino', isEqualTo: true)
          .where('caminoActual', isEqualTo: camino)
          .snapshots(),
      builder: (context, snap) {
        int totalC = snap.hasData ? snap.data!.docs.length : 0;
        int totalE = snap.hasData
            ? snap.data!.docs
                .where((d) =>
                    (d.data() as Map)['etapaActualNombre'].toString() ==
                    _miEtapaActual)
                .length
            : 0;
        return Row(children: [
          _badge(Icons.group, totalC.toString(), "CAMINO"),
          const SizedBox(width: 10),
          _badge(Icons.location_on, totalE.toString(), "ETAPA",
              color: verdeBosque),
        ]);
      },
    );
  }

  Widget _badge(IconData i, String v, String l,
      {Color color = azulMensajePropio}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Row(children: [
        Icon(i, size: 10, color: color.withOpacity(0.6)),
        const SizedBox(width: 3),
        Text(v,
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 13))
      ]),
      Text(l,
          style: const TextStyle(
              color: Colors.black26, fontSize: 7, fontWeight: FontWeight.w900)),
    ]);
  }

  Widget _buildChatList(String camino) {
    final hoy = Timestamp.fromDate(DateTime(
        DateTime.now().year, DateTime.now().month, DateTime.now().day));
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('chats_social')
          .where('camino_ref', isEqualTo: camino)
          .where('fecha', isGreaterThanOrEqualTo: hoy)
          .orderBy('fecha', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs;
        return ListView.builder(
          reverse: true,
          controller: _scrollC,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          itemCount: docs.length,
          itemBuilder: (context, i) => _MessageBubble(
            key: ValueKey(docs[i].id),
            data: docs[i].data() as Map<String, dynamic>,
            isMe: (docs[i].data() as Map)['autorId'] == _uid,
            onReply: () => setState(
                () => _replyingTo = docs[i].data() as Map<String, dynamic>),
            onDelete: () => FirebaseFirestore.instance
                .collection('chats_social')
                .doc(docs[i].id)
                .delete(),
            onReact: (e) => FirebaseFirestore.instance
                .collection('chats_social')
                .doc(docs[i].id)
                .update({'reacciones.$e': FieldValue.increment(1)}),
            onReport: () => FirebaseFirestore.instance
                .collection('chats_social')
                .doc(docs[i].id)
                .update({'reportes': FieldValue.increment(1)}),
          ),
        );
      },
    );
  }

  Widget _buildReplyPreview() {
    return Container(
        padding: const EdgeInsets.all(12),
        color: Colors.white,
        child: Row(children: [
          const Icon(Icons.reply, color: oroViejo),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text("Respondiendo a ${_replyingTo!['nombre']}",
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: oroViejo)),
                Text(_replyingTo!['texto'] ?? "Imagen",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12))
              ])),
          IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _replyingTo = null))
        ]));
  }

  Widget _buildBannerSancion() {
    return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 45),
        color: Colors.redAccent.withOpacity(0.05),
        child: const Column(children: [
          Icon(Icons.lock_person, color: Colors.redAccent),
          SizedBox(height: 5),
          Text("ACCESO BLOQUEADO POR ÉTICA",
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: Colors.redAccent)),
          Text("Podrás volver mañana.", style: TextStyle(fontSize: 10))
        ]));
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 35),
      color: Colors.white,
      child: Row(children: [
        IconButton(
            icon:
                const Icon(Icons.camera_alt_outlined, color: azulMensajePropio),
            onPressed: () => _seleccionarImagen(ImageSource.camera)),
        Expanded(
            child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
              color: grisSuave, borderRadius: BorderRadius.circular(25)),
          child: TextField(
              controller: _mainMsgC,
              decoration: const InputDecoration(
                  hintText: "Escribe...", border: InputBorder.none)),
        )),
        const SizedBox(width: 10),
        GestureDetector(
            onTap: _enviarMensaje,
            child: const CircleAvatar(
                backgroundColor: azulMensajePropio,
                child: Icon(Icons.send, color: Colors.white, size: 18))),
      ]),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isMe;
  final VoidCallback onReply;
  final VoidCallback onDelete;
  final Function(String) onReact;
  final VoidCallback onReport;
  const _MessageBubble(
      {super.key,
      required this.data,
      required this.isMe,
      required this.onReply,
      required this.onDelete,
      required this.onReact,
      required this.onReport});

  @override
  Widget build(BuildContext context) {
    bool esToxico = data['esToxico'] ?? false;
    String hora = data['fecha'] != null
        ? DateFormat('HH:mm').format((data['fecha'] as Timestamp).toDate())
        : "";
    String fotoUrlAutor = data['fotoUrl'] ?? data['photoUrl'] ?? "";

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe) _buildAuthorAvatar(fotoUrlAutor),
            GestureDetector(
              onLongPress: () => _showOptions(context),
              child: Container(
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.70),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: esToxico
                        ? grisLino
                        : (isMe ? azulMensajePropio : Colors.white),
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.03), blurRadius: 2)
                    ],
                    border: isMe ? null : Border.all(color: grisLino)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isMe)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(data['nombre'].toString().toUpperCase(),
                              style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  color: oroViejo)),
                        ),
                      if (data['imagenUrl'] != null && !esToxico)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: CachedNetworkImage(
                                    imageUrl: data['imagenUrl']))),
                      Text(data['texto'] ?? "",
                          style: TextStyle(
                              color: esToxico
                                  ? Colors.black38
                                  : (isMe ? Colors.white : Colors.black87),
                              fontSize: 14)),
                      const SizedBox(height: 4),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        if (data['reacciones'] != null && !esToxico)
                          ...data['reacciones'].entries.map((e) => Container(
                              margin: const EdgeInsets.only(right: 4),
                              child: Text("${e.key}",
                                  style: const TextStyle(fontSize: 10)))),
                        const SizedBox(width: 5),
                        Text(hora,
                            style: TextStyle(
                                fontSize: 7,
                                color: isMe ? Colors.white54 : Colors.black26)),
                      ]),
                    ]),
              ),
            ),
            if (isMe) _buildAuthorAvatar(fotoUrlAutor, isRight: true),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorAvatar(String url, {bool isRight = false}) {
    return Container(
      margin: isRight
          ? const EdgeInsets.only(left: 8)
          : const EdgeInsets.only(right: 8),
      child: CircleAvatar(
        radius: 16,
        backgroundColor: grisLino,
        backgroundImage:
            url.isNotEmpty ? CachedNetworkImageProvider(url) : null,
        child: url.isEmpty
            ? const Icon(Icons.person, size: 16, color: oroViejo)
            : null,
      ),
    );
  }

  void _showOptions(BuildContext context) {
    showModalBottomSheet(
        context: context,
        builder: (c) => SafeArea(
                child: Wrap(children: [
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: ['❤️', '👍', '👎', '🔥', '🙏']
                          .map((e) => GestureDetector(
                              onTap: () {
                                onReact(e);
                                Navigator.pop(c);
                              },
                              child: Text(e,
                                  style: const TextStyle(fontSize: 24))))
                          .toList())),
              const Divider(),
              ListTile(
                  leading: const Icon(Icons.reply),
                  title: const Text("Responder"),
                  onTap: () {
                    Navigator.pop(c);
                    onReply();
                  }),
              if (!isMe)
                ListTile(
                    leading: const Icon(Icons.report, color: Colors.orange),
                    title: const Text("Reportar"),
                    onTap: () {
                      Navigator.pop(c);
                      onReport();
                    }),
              if (isMe)
                ListTile(
                    leading: const Icon(Icons.delete, color: Colors.red),
                    title: const Text("Eliminar"),
                    onTap: () {
                      Navigator.pop(c);
                      onDelete();
                    }),
            ])));
  }
}
