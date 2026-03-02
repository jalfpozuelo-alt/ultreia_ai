import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _budgetController = TextEditingController();
  String _selectedConcept = 'Comida';
  double _dailyBudget = 40.0;

  final List<String> _concepts = [
    'Desayuno',
    'Comida',
    'Cena',
    'Dormir',
    'Otros'
  ];

  final Map<String, Color> _conceptColors = {
    'Desayuno': const Color(0xFFFFD166),
    'Comida': const Color(0xFF06D6A0),
    'Cena': const Color(0xFF118AB2),
    'Dormir': const Color(0xFF073B4C),
    'Otros': const Color(0xFFEF476F),
    'Disponible': const Color(0xFFE0E0E0),
  };

  @override
  void initState() {
    super.initState();
    _loadBudget();
  }

  Future<void> _loadBudget() async {
    final user = FirebaseAuth.instance.currentUser;
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .get();
    if (doc.exists && doc.data()!.containsKey('presupuesto')) {
      setState(() {
        _dailyBudget = (doc.data()!['presupuesto'] as num).toDouble();
      });
    }
  }

  // 1. REINICIAR TODO (BORRADO CON CONFIRMACIÓN)
  void _resetTripData() async {
    bool? confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("¿Reiniciar Camino?"),
        content: const Text(
            "Esta acción borrará todos tus gastos acumulados y pondrá el saco a cero. ¿Estás seguro?"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("CANCELAR")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("SÍ, REINICIAR"),
          )
        ],
      ),
    );

    if (confirm == true) {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final batch = FirebaseFirestore.instance.batch();
      final docs = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('gastos')
          .get();
      for (var doc in docs.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Datos borrados. ¡Buen nuevo camino!")));
    }
  }

  void _editBudget() {
    _budgetController.text = _dailyBudget.toString();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Presupuesto Diario"),
        content: TextField(
          controller: _budgetController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: "€"),
        ),
        actions: [
          TextButton(
              onPressed: () => _resetTripData(),
              child: const Text("REINICIAR TODO",
                  style: TextStyle(color: Colors.red))),
          ElevatedButton(
            onPressed: () async {
              double val =
                  double.tryParse(_budgetController.text) ?? _dailyBudget;
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(FirebaseAuth.instance.currentUser!.uid)
                  .set({'presupuesto': val}, SetOptions(merge: true));
              setState(() => _dailyBudget = val);
              Navigator.pop(context);
            },
            child: const Text("GUARDAR"),
          )
        ],
      ),
    );
  }

  void _openExpenseForm({String? id, double? amount, String? concept}) {
    if (id != null) {
      _amountController.text = amount.toString();
      _selectedConcept = concept!;
    } else {
      _amountController.clear();
      _selectedConcept = 'Comida';
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 25,
            right: 25,
            top: 25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(id == null ? "NUEVO GASTO" : "MODIFICAR GASTO",
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            DropdownButtonFormField<String>(
              value: _selectedConcept,
              items: _concepts
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (val) => _selectedConcept = val!,
            ),
            TextField(
                controller: _amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: "Importe (€)")),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (id != null)
                  IconButton(
                      icon: const Icon(Icons.delete_forever, color: Colors.red),
                      onPressed: () async {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(FirebaseAuth.instance.currentUser!.uid)
                            .collection('gastos')
                            .doc(id)
                            .delete();
                        Navigator.pop(context);
                      }),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D3B66)),
                  onPressed: () async {
                    final uid = FirebaseAuth.instance.currentUser!.uid;
                    final monto =
                        double.tryParse(_amountController.text) ?? 0.0;
                    if (id == null) {
                      await FirebaseFirestore.instance
                          .collection('users')
                          .doc(uid)
                          .collection('gastos')
                          .add({
                        'monto': monto,
                        'concepto': _selectedConcept,
                        'fecha': Timestamp.now()
                      });
                    } else {
                      await FirebaseFirestore.instance
                          .collection('users')
                          .doc(uid)
                          .collection('gastos')
                          .doc(id)
                          .update(
                              {'monto': monto, 'concepto': _selectedConcept});
                    }
                    Navigator.pop(context);
                  },
                  child: const Text("GUARDAR",
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF0D3B66);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      appBar: AppBar(
        title: const Text("GESTIÓN PROFESIONAL",
            style: TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.white,
                fontSize: 16)),
        backgroundColor: primaryColor,
        actions: [
          IconButton(
              icon: const Icon(Icons.tune, color: Colors.white),
              onPressed: _editBudget)
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid)
            .collection('gastos')
            .orderBy('fecha', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());

          double totalAcumulado = 0;
          double totalHoy = 0;
          Map<String, double> dataAcumulada = {};
          Map<String, double> dataHoy = {};
          String hoyStr = DateFormat('dd/MM/yyyy').format(DateTime.now());

          Set<String> diasUnicos = {};

          for (var doc in snapshot.data!.docs) {
            double m = (doc['monto'] as num).toDouble();
            String c = doc['concepto'];
            DateTime fecha = (doc['fecha'] as Timestamp).toDate();
            String fechaStr = DateFormat('dd/MM/yyyy').format(fecha);

            totalAcumulado += m;
            diasUnicos.add(fechaStr);
            dataAcumulada[c] = (dataAcumulada[c] ?? 0) + m;

            if (fechaStr == hoyStr) {
              totalHoy += m;
              dataHoy[c] = (dataHoy[c] ?? 0) + m;
            }
          }

          // CÁLCULO DEL SACO (Desviación Acumulada)
          double presupuestoTotalHastaHoy = diasUnicos.length * _dailyBudget;
          double balanceSaco = presupuestoTotalHastaHoy - totalAcumulado;

          return Column(
            children: [
              _buildSacoCard(balanceSaco),
              _buildChartsRow(dataHoy, dataAcumulada, totalHoy),
              _buildLegend(),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(children: [
                  Text("MOVIMIENTOS",
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey))
                ]),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  itemCount: snapshot.data!.docs.length,
                  itemBuilder: (context, index) {
                    var doc = snapshot.data!.docs[index];
                    return _buildTransactionItem(doc.id, doc['concepto'],
                        doc['monto'], (doc['fecha'] as Timestamp).toDate());
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryColor,
        onPressed: () => _openExpenseForm(),
        label: const Text("GASTO",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        icon: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildSacoCard(double balance) {
    bool ahorro = balance >= 0;
    return Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: ahorro
                ? Colors.green.withOpacity(0.3)
                : Colors.red.withOpacity(0.3),
            width: 2),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15)
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("MI SACO (AHORRO)",
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey)),
              Text("${balance.toStringAsFixed(2)} €",
                  style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: ahorro ? Colors.green : Colors.red)),
              Text(ahorro ? "¡Vas muy bien!" : "Cuidado con el gasto",
                  style: TextStyle(
                      fontSize: 10,
                      color: ahorro ? Colors.green : Colors.red,
                      fontStyle: FontStyle.italic)),
            ],
          ),
          // ICONO DINÁMICO SEGÚN ESTADO
          Icon(ahorro ? Icons.monetization_on : Icons.money_off,
              size: 55,
              color: ahorro
                  ? Colors.green.withOpacity(0.2)
                  : Colors.red.withOpacity(0.2)),
        ],
      ),
    );
  }

  Widget _buildLegend() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Wrap(
        spacing: 15,
        children: _conceptColors.entries
            .where((e) => e.key != 'Disponible')
            .map((e) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: e.value, shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(e.key,
                        style: const TextStyle(
                            fontSize: 9,
                            color: Colors.grey,
                            fontWeight: FontWeight.bold)),
                  ],
                ))
            .toList(),
      ),
    );
  }

  Widget _buildChartsRow(
      Map<String, double> hoy, Map<String, double> total, double totalHoy) {
    return Container(
      height: 160,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Expanded(child: _buildPieTile("HOY", hoy, true, totalHoy)),
          Expanded(child: _buildPieTile("TOTAL", total, false, 0)),
        ],
      ),
    );
  }

  Widget _buildPieTile(
      String title, Map<String, double> data, bool isDaily, double spent) {
    return Column(
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 9, fontWeight: FontWeight.bold, color: Colors.grey)),
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 20,
              sections: _generateSections(data, isDaily, spent),
            ),
          ),
        ),
      ],
    );
  }

  List<PieChartSectionData> _generateSections(
      Map<String, double> data, bool isDaily, double spent) {
    List<PieChartSectionData> sections = [];
    data.forEach((key, value) {
      if (value > 0) {
        sections.add(PieChartSectionData(
            color: _conceptColors[key], value: value, title: '', radius: 18));
      }
    });
    if (isDaily) {
      double resta = _dailyBudget - spent;
      if (resta > 0)
        sections.add(PieChartSectionData(
            color: _conceptColors['Disponible'],
            value: resta,
            title: '',
            radius: 12));
    }
    if (sections.isEmpty)
      sections.add(PieChartSectionData(
          color: Colors.grey[200]!, value: 1, title: '', radius: 10));
    return sections;
  }

  Widget _buildTransactionItem(
      String id, String concepto, double monto, DateTime fecha) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        onTap: () => _openExpenseForm(id: id, amount: monto, concept: concepto),
        leading: Icon(Icons.circle, color: _conceptColors[concepto], size: 12),
        title: Text(concepto,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text(DateFormat('dd/MM/yyyy · HH:mm').format(fecha),
            style: const TextStyle(fontSize: 10)),
        trailing: Text("-${monto.toStringAsFixed(2)} €",
            style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
    );
  }
}
