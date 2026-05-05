// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

import 'package:flutter/material.dart' hide Border;
import 'package:flutter/material.dart' as fm
    show Border, BorderRadius, Radius, FontWeight, ListTile;
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:excel/excel.dart' as ex;
import 'package:audioplayers/audioplayers.dart';

/**
 * ############################################################################
 * MÓDULO: ExpensesPage - v22.0 (DASHBOARD FINETUNING)
 * ############################################################################
 */

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage>
    with TickerProviderStateMixin {
  // --- IDENTIDAD VISUAL ---
  static const Color azulOficial = Color(0xFF041E42);
  static const Color azulDeep = Color(0xFF021126);
  static const Color amarilloOficial = Color(0xFFFFCD00);
  static const Color cremaFondo = Color(0xFFFDFCF0);

  // --- CONTROLADORES ---
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _budgetController = TextEditingController();
  final TextEditingController _metaNombreController = TextEditingController();
  final TextEditingController _metaMontoController = TextEditingController();
  final TextEditingController _otrosConceptoController =
      TextEditingController();
  final FocusNode _amountFocusNode = FocusNode();
  final AudioPlayer _audioPlayer = AudioPlayer();

  // --- ESTADO ---
  String _selectedConcept = 'Desayuno';
  double _dailyBudget = 50.0;
  String _metaNombre = "Cena en Santiago";
  double _metaMonto = 100.0;
  double _sacoAhorro = 0.0;
  DateTime _fechaSeleccionada = DateTime.now();

  DateTime? _fechaInicioCamino;
  DateTime? _fechaFinCamino;

  final List<String> _concepts = [
    'Desayuno',
    'Comida',
    'Cena',
    'Dormir',
    'Otros'
  ];
  final Map<String, String> _conceptEmojis = {
    'Desayuno': '🥐',
    'Comida': '🥪',
    'Cena': '🍽️',
    'Dormir': '🛌',
    'Otros': '🐚',
    'Disponible': '✨'
  };
  final Map<String, Color> _conceptColors = {
    'Desayuno': const Color(0xFFFFD166),
    'Comida': const Color(0xFF06D6A0),
    'Cena': const Color(0xFF118AB2),
    'Dormir': azulOficial,
    'Otros': const Color(0xFFEF476F),
    'Disponible': const Color(0xFFE2E8F0),
  };

  @override
  void initState() {
    super.initState();
    _initExpensesModule();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _budgetController.dispose();
    _metaNombreController.dispose();
    _metaMontoController.dispose();
    _otrosConceptoController.dispose();
    _amountFocusNode.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  String _formatDecimal(double value) =>
      value.toStringAsFixed(2).replaceAll('.', ',');

  Future<void> _initExpensesModule() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    if (doc.exists) {
      final data = doc.data()!;
      if (mounted) {
        setState(() {
          _dailyBudget = (data['presupuesto'] ?? 50.0).toDouble();
          _metaNombre = data['metaNombre'] ?? "Cena en Santiago";
          _metaMonto = (data['metaMonto'] ?? 100.0).toDouble();
          _sacoAhorro = (data['sacoAhorro'] ?? 0.0).toDouble();
          _fechaInicioCamino =
              (data['fechaInicioCamino'] as Timestamp?)?.toDate();
          _fechaFinCamino = (data['fechaFinCamino'] as Timestamp?)?.toDate();
        });
      }
      _performDailySync(data);
    }
  }

  Future<void> _performDailySync(Map<String, dynamic> data) async {
    Timestamp? lastUpdate = data['lastBudgetUpdate'];
    if (lastUpdate == null) return;
    DateTime lastDate = lastUpdate.toDate();
    DateTime now = DateTime.now();

    DateTime lastMid = DateTime(lastDate.year, lastDate.month, lastDate.day);
    DateTime nowMid = DateTime(now.year, now.month, now.day);

    if (lastMid.isBefore(nowMid)) {
      int daysDiff = nowMid.difference(lastMid).inDays;
      double nuevoAhorro = _sacoAhorro;

      for (int i = 0; i < daysDiff; i++) {
        DateTime dateToProcess = lastMid.add(Duration(days: i));
        double spent = await _getSpentOnDate(dateToProcess);
        nuevoAhorro += (_dailyBudget - spent);
      }

      if (mounted) setState(() => _sacoAhorro = nuevoAhorro);

      await FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .update({
        'sacoAhorro': _sacoAhorro,
        'lastBudgetUpdate': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<double> _getSpentOnDate(DateTime date) async {
    DateTime start = DateTime(date.year, date.month, date.day);
    DateTime end = start.add(const Duration(days: 1));
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .collection('gastos')
        .where('fecha', isGreaterThanOrEqualTo: start)
        .where('fecha', isLessThan: end)
        .get();
    return snap.docs.fold<double>(
        0.0, (sum, doc) => sum + (doc.data()['monto']?.toDouble() ?? 0.0));
  }

  Future<void> _guardarGasto({String? id, double? montoAnterior}) async {
    if (_fechaInicioCamino == null || _fechaFinCamino == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text("⚠️ Primero inicializa tu periodo en Configuración.")),
      );
      return;
    }

    if (_fechaSeleccionada.isBefore(_fechaInicioCamino!) ||
        _fechaSeleccionada.isAfter(
            _fechaFinCamino!.add(const Duration(hours: 23, minutes: 59)))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("❌ Fecha fuera del periodo de peregrinación.")),
      );
      return;
    }

    final uid = FirebaseAuth.instance.currentUser!.uid;
    final nuevoMonto =
        double.tryParse(_amountController.text.replaceAll(',', '.')) ?? 0.0;
    String conceptoFinal = _selectedConcept;
    if (_selectedConcept == 'Otros') {
      conceptoFinal = _otrosConceptoController.text.trim().isEmpty
          ? "Otros: "
          : _otrosConceptoController.text.trim();
    }

    DateTime hoy = DateTime.now();
    bool esDiaPasado =
        _fechaSeleccionada.isBefore(DateTime(hoy.year, hoy.month, hoy.day));

    WriteBatch batch = FirebaseFirestore.instance.batch();
    DocumentReference userRef =
        FirebaseFirestore.instance.collection('users').doc(uid);
    DocumentReference gastoRef;

    if (id == null) {
      gastoRef = userRef.collection('gastos').doc();
      batch.set(gastoRef, {
        'monto': nuevoMonto,
        'concepto': conceptoFinal,
        'fecha': Timestamp.fromDate(_fechaSeleccionada)
      });
      if (esDiaPasado) _sacoAhorro -= nuevoMonto;
    } else {
      gastoRef = userRef.collection('gastos').doc(id);
      batch.update(gastoRef, {
        'monto': nuevoMonto,
        'concepto': conceptoFinal,
        'fecha': Timestamp.fromDate(_fechaSeleccionada)
      });
      if (esDiaPasado && montoAnterior != null) {
        _sacoAhorro -= (nuevoMonto - montoAnterior);
      }
    }
    if (esDiaPasado) batch.update(userRef, {'sacoAhorro': _sacoAhorro});
    await batch.commit();
    HapticFeedback.mediumImpact();
    _audioPlayer.play(AssetSource('sounds/success.mp3')).catchError((_) {});
    if (mounted) setState(() {});
    Navigator.pop(context);
  }

  void _eliminarGasto(String id, double monto, DateTime fecha) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    DateTime hoy = DateTime.now();
    bool esDiaPasado = fecha.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
    WriteBatch batch = FirebaseFirestore.instance.batch();
    DocumentReference userRef =
        FirebaseFirestore.instance.collection('users').doc(uid);
    batch.delete(userRef.collection('gastos').doc(id));
    if (esDiaPasado) {
      _sacoAhorro += monto;
      batch.update(userRef, {'sacoAhorro': _sacoAhorro});
    }
    await batch.commit();
    if (mounted) setState(() {});
  }

  Future<void> _configurarRangoFechas() async {
    DateTime tempInicio = _fechaInicioCamino ?? DateTime.now();
    DateTime tempFin =
        _fechaFinCamino ?? DateTime.now().add(const Duration(days: 30));

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text("PERIODO CAMINO",
              style: TextStyle(
                  color: azulOficial,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSimpleDatePicker("FECHA INICIO", tempInicio, (date) {
                setDialogState(() => tempInicio = date);
              }),
              const SizedBox(height: 15),
              _buildSimpleDatePicker("FECHA FIN", tempFin, (date) {
                setDialogState(() => tempFin = date);
              }),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("CANCELAR")),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: azulOficial),
                onPressed: () async {
                  if (tempFin.isBefore(tempInicio)) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text("La fecha fin debe ser posterior.")));
                    return;
                  }
                  Navigator.pop(context);
                  _confirmarBorradoTotal(tempInicio, tempFin);
                },
                child: const Text("INICIALIZAR",
                    style: TextStyle(color: Colors.white))),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmarBorradoTotal(DateTime inicio, DateTime fin) async {
    bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: fm.BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 10),
            Text("¿ESTÁS SEGURO?",
                style: TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
          ],
        ),
        content: const Text(
            "Se van a borrar todos los registros actuales y el balance volverá al inicio. Esta acción es irreversible."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("CANCELAR")),
          ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(context, true),
              child: const Text("BORRAR TODO",
                  style: TextStyle(color: Colors.white))),
        ],
      ),
    );

    if (confirmar == true) {
      _ejecutarInicializacion(inicio, fin);
    }
  }

  Widget _buildSimpleDatePicker(
      String label, DateTime date, Function(DateTime) onSelect) {
    return InkWell(
      onTap: () async {
        final selected = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2024),
          lastDate: DateTime(2030),
          builder: (context, child) => Theme(
            data: ThemeData.light().copyWith(
                colorScheme: const ColorScheme.light(primary: azulOficial)),
            child: child!,
          ),
        );
        if (selected != null) onSelect(selected);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            border: fm.Border.all(color: Colors.black12),
            borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey)),
            Text(DateFormat('dd/MM/yyyy').format(date),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: azulOficial)),
          ],
        ),
      ),
    );
  }

  Future<void> _ejecutarInicializacion(DateTime inicio, DateTime fin) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final userRef = FirebaseFirestore.instance.collection('users').doc(uid);

    final batch = FirebaseFirestore.instance.batch();
    final gastosSnap = await userRef.collection('gastos').get();
    for (var doc in gastosSnap.docs) batch.delete(doc.reference);

    final hoy = DateTime.now();
    final DateTime inicioMid = DateTime(inicio.year, inicio.month, inicio.day);
    final DateTime hoyMid = DateTime(hoy.year, hoy.month, hoy.day);

    int dias = hoyMid.difference(inicioMid).inDays;
    double ahorro = (dias > 0) ? dias * _dailyBudget : 0.0;

    batch.update(userRef, {
      'sacoAhorro': ahorro,
      'lastBudgetUpdate': FieldValue.serverTimestamp(),
      'fechaInicioCamino': Timestamp.fromDate(inicio),
      'fechaFinCamino': Timestamp.fromDate(fin),
    });

    await batch.commit();
    if (mounted) {
      setState(() {
        _sacoAhorro = ahorro;
        _fechaInicioCamino = inicio;
        _fechaFinCamino = fin;
      });
      Navigator.pop(context);
    }
    HapticFeedback.heavyImpact();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cremaFondo,
      appBar: _buildPremiumAppBar(),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid)
            .collection('gastos')
            .orderBy('fecha', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(
                child: CircularProgressIndicator(color: azulOficial));
          double tHoy = 0, tTotal = 0;
          Map<String, double> dHoy = {}, dTotal = {};
          Set<String> dias = {};
          String hoyStr = DateFormat('dd/MM/yyyy').format(DateTime.now());

          for (var doc in snapshot.data!.docs) {
            Map<String, dynamic> d = doc.data() as Map<String, dynamic>;
            double m = (d['monto'] as num).toDouble();
            String c = d['concepto'] ?? 'Otros';
            DateTime f = (d['fecha'] as Timestamp).toDate();
            String fs = DateFormat('dd/MM/yyyy').format(f);
            tTotal += m;
            String cat = _concepts.contains(c) ? c : 'Otros';
            dTotal[cat] = (dTotal[cat] ?? 0) + m;
            dias.add(fs);
            if (fs == hoyStr) {
              tHoy += m;
              dHoy[cat] = (dHoy[cat] ?? 0) + m;
            }
          }
          double media = dias.isEmpty ? 0.0 : tTotal / dias.length;
          return Column(
            children: [
              _buildAhorroCard(_sacoAhorro),
              _buildChartsHeader(dHoy, dTotal, tHoy, tTotal, media),
              _buildLegend(),
              Expanded(child: _buildTransactionList(snapshot.data!.docs)),
            ],
          );
        },
      ),
      floatingActionButton: _buildPremiumFAB(),
    );
  }

  PreferredSizeWidget _buildPremiumAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: 70,
      flexibleSpace: SafeArea(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 100, 0),
              child: _buildHeaderCapsule())),
      actions: [
        IconButton(
            icon: const Icon(Icons.file_download_outlined, color: azulOficial),
            onPressed: _exportToExcelReal),
        IconButton(
            icon: const Icon(Icons.tune_rounded, color: azulOficial),
            onPressed: _abrirSettings),
      ],
    );
  }

  Widget _buildHeaderCapsule() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [azulDeep, azulOficial]),
          borderRadius: BorderRadius.circular(15)),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("PRESUPUESTO DIARIO",
                style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Colors.white)),
            Text("${_formatDecimal(_dailyBudget)} €",
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: amarilloOficial)),
          ]),
    );
  }

  Widget _buildAhorroCard(double balance) {
    double progreso = (balance / _metaMonto).clamp(0.0, 1.0);
    String txtInicio = _fechaInicioCamino != null
        ? DateFormat('dd/MM/yy').format(_fechaInicioCamino!)
        : "---";
    String txtFin = _fechaFinCamino != null
        ? DateFormat('dd/MM/yy').format(_fechaFinCamino!)
        : "---";

    return Container(
        margin: const EdgeInsets.fromLTRB(20, 5, 20, 5),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [azulOficial, azulDeep]),
            borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("BALANCE",
                  style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      color: Colors.white60)),
              Text("$txtInicio ➜ $txtFin",
                  style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: amarilloOficial)),
            ],
          ),
          Text("${_formatDecimal(balance)} €",
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: amarilloOficial)),
          const SizedBox(height: 6),
          ClipRRect(
              borderRadius: fm.BorderRadius.circular(10),
              child: LinearProgressIndicator(
                  value: progreso,
                  minHeight: 4,
                  backgroundColor: Colors.white10,
                  color: amarilloOficial)),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                  child: Text("OBJETIVO: ${_metaNombre.toUpperCase()}",
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 8, color: Colors.white70))),
              Text("${_formatDecimal(_metaMonto)} €",
                  style: const TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70)),
            ],
          ),
        ]));
  }

  Widget _buildChartsHeader(Map<String, double> hoy, Map<String, double> total,
      double sumHoy, double sumTotal, double media) {
    return Container(
        height: 200,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          Expanded(
              child: _buildPieChartTile("HOY", hoy, true, sumHoy,
                  "${_formatDecimal(sumHoy)}€", null)),
          const VerticalDivider(
              width: 1, indent: 40, endIndent: 40, color: Colors.black12),
          Expanded(
              child: _buildPieChartTile("TOTAL", total, false, sumTotal,
                  "${_formatDecimal(sumTotal)}€", media)),
        ]));
  }

  Widget _buildPieChartTile(String title, Map<String, double> data,
      bool isDaily, double spent, String label, double? media) {
    return GestureDetector(
      onTap: () => _mostrarDesglosePremium(title, data),
      child: Column(children: [
        Text(title,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w900, color: azulOficial)),
        Expanded(
            child: Stack(alignment: Alignment.center, children: [
          PieChart(PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 38,
              sections: _generatePieSections(data, isDaily, spent))),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: azulOficial)),
            if (media != null)
              Text("MEDIA ${_formatDecimal(media)}€",
                  style: const TextStyle(
                      fontSize: 6,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey)),
          ]),
        ])),
      ]),
    );
  }

  List<PieChartSectionData> _generatePieSections(
      Map<String, double> data, bool isDaily, double spent) {
    List<PieChartSectionData> sections = [];
    data.forEach((key, value) {
      if (value > 0)
        sections.add(PieChartSectionData(
            color: _conceptColors[key] ?? azulOficial,
            value: value,
            title: '',
            radius: 14));
    });
    if (isDaily && (_dailyBudget - spent) > 0) {
      sections.add(PieChartSectionData(
          color: const Color(0xFFE2E8F0),
          value: _dailyBudget - spent,
          title: '',
          radius: 10));
    }
    return sections.isEmpty
        ? [
            PieChartSectionData(
                color: Colors.grey[200]!, value: 1, title: '', radius: 6)
          ]
        : sections;
  }

  void _mostrarDesglosePremium(String titulo, Map<String, double> data) {
    final entries = data.entries.where((e) => e.value > 0).toList();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: fm.BorderRadius.circular(25)),
        title: Text("RESUMEN $titulo",
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w900, color: azulOficial)),
        content: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                children: entries.map((e) => _buildDetailRow(e)).toList())),
        actions: [
          Center(
              child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("CERRAR",
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: azulOficial))))
        ],
      ),
    );
  }

  Widget _buildDetailRow(MapEntry<String, double> e) {
    return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: (_conceptColors[e.key] ?? azulOficial).withOpacity(0.08),
            borderRadius: fm.BorderRadius.circular(15)),
        child: Row(children: [
          Text(_conceptEmojis[e.key] ?? '🐚',
              style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 12),
          Expanded(
              child: Text(e.key.toUpperCase(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: azulOficial,
                      fontSize: 11))),
          Text("${_formatDecimal(e.value)} €",
              style: const TextStyle(
                  fontWeight: FontWeight.w900, color: azulOficial))
        ]));
  }

  Widget _buildLegend() {
    return Container(
        height: 35,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: ListView(
            scrollDirection: Axis.horizontal,
            children: _concepts
                .map((c) => Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: Row(children: [
                      Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              color: _conceptColors[c],
                              shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(c.toUpperCase(),
                          style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: azulOficial))
                    ])))
                .toList()));
  }

  Widget _buildTransactionList(List<QueryDocumentSnapshot> docs) {
    return ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
        itemCount: docs.length,
        itemBuilder: (context, index) {
          var doc = docs[index];
          Map<String, dynamic> d = doc.data() as Map<String, dynamic>;
          final id = doc.id;
          final conc = d['concepto'] ?? 'Otros';
          final m = (d['monto'] as num).toDouble();
          final f = (d['fecha'] as Timestamp).toDate();
          return Dismissible(
              key: Key(id),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => _eliminarGasto(id, m, f),
              background: Container(
                  color: Colors.redAccent,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Icon(Icons.delete_forever, color: Colors.white)),
              child: Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 6),
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: fm.BorderRadius.circular(15)),
                  child: fm.ListTile(
                    onTap: () => _openExpenseForm(
                        id: id, amount: m, concept: conc, fechaExistente: f),
                    leading: Text(_conceptEmojis[conc] ?? '🐚',
                        style: const TextStyle(fontSize: 18)),
                    title: Text(conc.toUpperCase(),
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 10,
                            color: azulOficial)),
                    subtitle: Text(DateFormat('dd MMM').format(f),
                        style: const TextStyle(fontSize: 8)),
                    trailing: Text("-${_formatDecimal(m)} €",
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            color: azulOficial)),
                  )));
        });
  }

  Widget _buildPremiumFAB() {
    return FloatingActionButton.extended(
        backgroundColor: amarilloOficial,
        onPressed: () => _openExpenseForm(),
        icon: const Icon(Icons.add, color: azulOficial),
        label: const Text("GASTO",
            style: TextStyle(
                color: azulOficial,
                fontWeight: FontWeight.w900,
                fontSize: 12)));
  }

  void _openExpenseForm(
      {String? id, double? amount, String? concept, DateTime? fechaExistente}) {
    if (id != null) {
      _amountController.text = amount.toString().replaceAll('.', ',');
      _selectedConcept = _concepts.contains(concept) ? concept! : 'Otros';
      _otrosConceptoController.text =
          _concepts.contains(concept) ? "" : concept!;
      _fechaSeleccionada = fechaExistente!;
    } else {
      _amountController.clear();
      _otrosConceptoController.clear();
      _selectedConcept = 'Desayuno';
      _fechaSeleccionada = DateTime.now();
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cremaFondo,
      shape: const RoundedRectangleBorder(
          borderRadius: fm.BorderRadius.vertical(top: fm.Radius.circular(25))),
      builder: (context) => StatefulBuilder(
          builder: (context, setModalState) => Container(
                padding: EdgeInsets.fromLTRB(
                    25, 10, 25, MediaQuery.of(context).viewInsets.bottom + 15),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: 35,
                      height: 4,
                      decoration: BoxDecoration(
                          color: Colors.black12,
                          borderRadius: BorderRadius.circular(10))),
                  const SizedBox(height: 15),
                  Text(id == null ? "NUEVO GASTO" : "EDITAR GASTO",
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: azulOficial)),
                  const SizedBox(height: 15),
                  _buildConceptDropdown(setModalState),
                  const SizedBox(height: 15),
                  _buildModernField(_amountController, "Importe (€)",
                      Icons.payments_outlined, true,
                      focusNode: _amountFocusNode),
                  const SizedBox(height: 15),
                  if (_selectedConcept == 'Otros') ...[
                    _buildModernField(
                        _otrosConceptoController,
                        "Concepto personalizado",
                        Icons.edit_note_rounded,
                        false),
                    const SizedBox(height: 15),
                  ],
                  _buildDatePicker(setModalState),
                  const SizedBox(height: 20),
                  _buildSaveButton(id, montoAnterior: amount),
                ]),
              )),
    );
  }

  Widget _buildConceptDropdown(StateSetter setModalState) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: fm.BorderRadius.circular(15)),
      child: DropdownButtonFormField<String>(
        value: _selectedConcept,
        decoration: const InputDecoration(border: InputBorder.none),
        items: _concepts
            .map((c) => DropdownMenuItem(
                value: c,
                child: Text("${_conceptEmojis[c]}  $c",
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: azulOficial))))
            .toList(),
        onChanged: (val) => setModalState(() => _selectedConcept = val!),
      ),
    );
  }

  Widget _buildDatePicker(StateSetter setModalState) {
    return InkWell(
        onTap: () async {
          final DateTime? p = await showDatePicker(
              context: context,
              initialDate: _fechaSeleccionada,
              firstDate: DateTime(2024),
              lastDate: DateTime(2030),
              builder: (context, child) => Theme(
                  data: ThemeData.light().copyWith(
                      colorScheme:
                          const ColorScheme.light(primary: azulOficial)),
                  child: child!));
          if (p != null) setModalState(() => _fechaSeleccionada = p);
        },
        child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: fm.BorderRadius.circular(15)),
            child: Row(children: [
              const Icon(Icons.event_note, color: azulOficial, size: 18),
              const SizedBox(width: 12),
              Text(DateFormat('dd / MM / yyyy').format(_fechaSeleccionada),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: azulOficial)),
            ])));
  }

  Widget _buildSaveButton(String? id, {double? montoAnterior}) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
          backgroundColor: azulOficial,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
              borderRadius: fm.BorderRadius.circular(15))),
      onPressed: () => _guardarGasto(id: id, montoAnterior: montoAnterior),
      child: const Text("CONFIRMAR",
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
    );
  }

  void _abrirSettings() {
    _budgetController.text = _dailyBudget.toString().replaceAll('.', ',');
    _metaNombreController.text = _metaNombre;
    _metaMontoController.text = _metaMonto.toString().replaceAll('.', ',');
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: cremaFondo,
        shape: const RoundedRectangleBorder(
            borderRadius:
                fm.BorderRadius.vertical(top: fm.Radius.circular(25))),
        builder: (context) => Padding(
            padding: EdgeInsets.fromLTRB(
                25, 15, 25, MediaQuery.of(context).viewInsets.bottom + 15),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text("CONFIGURACIÓN",
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: azulOficial)),
              const SizedBox(height: 20),
              _buildModernField(
                  _budgetController, "Presupuesto diario", Icons.euro, true),
              const SizedBox(height: 12),
              _buildModernField(
                  _metaNombreController, "Objetivo", Icons.flag, false),
              const SizedBox(height: 12),
              _buildModernField(
                  _metaMontoController, "Meta (€)", Icons.savings, true),
              const SizedBox(height: 25),
              ElevatedButton(
                onPressed: () async {
                  double bud = double.tryParse(
                          _budgetController.text.replaceAll(',', '.')) ??
                      _dailyBudget;
                  double mm = double.tryParse(
                          _metaMontoController.text.replaceAll(',', '.')) ??
                      _metaMonto;
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(FirebaseAuth.instance.currentUser!.uid)
                      .update({
                    'presupuesto': bud,
                    'metaNombre': _metaNombreController.text,
                    'metaMonto': mm
                  });
                  if (mounted)
                    setState(() {
                      _dailyBudget = bud;
                      _metaNombre = _metaNombreController.text;
                      _metaMonto = mm;
                    });
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: azulOficial,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                        borderRadius: fm.BorderRadius.circular(15))),
                child: const Text("ACTUALIZAR",
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 15),
              TextButton.icon(
                onPressed: _configurarRangoFechas,
                icon: const Icon(Icons.restart_alt, color: Colors.redAccent),
                label: const Text("INICIALIZAR Y BORRAR TODO",
                    style: TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12)),
              ),
            ])));
  }

  Future<void> _exportToExcelReal() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('gastos')
          .orderBy('fecha', descending: true)
          .get();
      var excel = ex.Excel.createExcel();
      ex.Sheet sheet = excel['Gastos Ultreia'];
      sheet.appendRow([
        ex.TextCellValue('FECHA'),
        ex.TextCellValue('CONCEPTO'),
        ex.TextCellValue('IMPORTE')
      ]);
      for (var doc in snapshot.docs) {
        final d = doc.data();
        sheet.appendRow([
          ex.TextCellValue(DateFormat('dd/MM/yy')
              .format((d['fecha'] as Timestamp).toDate())),
          ex.TextCellValue(d['concepto'] ?? ""),
          ex.DoubleCellValue((d['monto'] as num).toDouble())
        ]);
      }
      final bytes = excel.save();
      final tempDir = await getTemporaryDirectory();
      final File file = File("${tempDir.path}/Reporte.xlsx");
      await file.writeAsBytes(bytes!, flush: true);
      await Share.shareXFiles([XFile(file.path)]);
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  Widget _buildModernField(TextEditingController controller, String label,
      IconData icon, bool isNumber,
      {FocusNode? focusNode}) {
    return TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: isNumber
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        style: const TextStyle(
            fontSize: 13, fontWeight: FontWeight.bold, color: azulOficial),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 11, color: Colors.grey),
          prefixIcon: Icon(icon, size: 18, color: azulOficial),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
              borderRadius: fm.BorderRadius.circular(12),
              borderSide: BorderSide.none),
        ));
  }
}
