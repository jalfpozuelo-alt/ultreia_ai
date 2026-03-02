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
  double _dailyBudget = 40.0; // Valor por defecto

  final List<String> _concepts = [
    'Desayuno',
    'Comida',
    'Cena',
    'Dormir',
    'Otros'
  ];

  // Paleta de colores profesional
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

  // Cargar presupuesto desde Firestore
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

  // Cambiar presupuesto diario
  void _editBudget() {
    _budgetController.text = _dailyBudget.toString();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Presupuesto Diario"),
        content: TextField(
          controller: _budgetController,
          keyboardType: TextInputType.number,
          decoration:
              const InputDecoration(suffixText: "€", hintText: "Ej: 45.00"),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("CANCELAR")),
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
            child: const Text("ACTUALIZAR"),
          )
        ],
      ),
    );
  }

  // Formulario para añadir/editar gasto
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
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              value: _selectedConcept,
              decoration: const InputDecoration(labelText: "Concepto"),
              items: _concepts
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (val) => _selectedConcept = val!,
            ),
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: "Importe (€)", hintText: "0.00"),
            ),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (id != null)
                  TextButton.icon(
                    onPressed: () async {
                      await FirebaseFirestore.instance
                          .collection('users')
                          .doc(FirebaseAuth.instance.currentUser!.uid)
                          .collection('gastos')
                          .doc(id)
                          .delete();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                    label: const Text("ANULAR",
                        style: TextStyle(color: Colors.red)),
                  ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D3B66),
                      padding: const EdgeInsets.symmetric(horizontal: 40)),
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
                        'fecha': Timestamp.now(),
                      });
                    } else {
                      await FirebaseFirestore.instance
                          .collection('users')
                          .doc(uid)
                          .collection('gastos')
                          .doc(id)
                          .update({
                        'monto': monto,
                        'concepto': _selectedConcept,
                      });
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
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      appBar: AppBar(
        title: const Text("CONTROL DE GASTOS",
            style: TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.white,
                fontSize: 16)),
        backgroundColor: primaryColor,
        elevation: 0,
        actions: [
          IconButton(
              icon: const Icon(Icons.tune, color: Colors.white),
              onPressed: _editBudget)
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user!.uid)
            .collection('gastos')
            .orderBy('fecha', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());

          // Cálculos
          double totalAcumulado = 0;
          double totalHoy = 0;
          Map<String, double> dataAcumulada = {};
          Map<String, double> dataHoy = {};
          String hoyStr = DateFormat('dd/MM/yyyy').format(DateTime.now());

          for (var doc in snapshot.data!.docs) {
            double m = (doc['monto'] as num).toDouble();
            String c = doc['concepto'];
            DateTime fecha = (doc['fecha'] as Timestamp).toDate();
            String fechaStr = DateFormat('dd/MM/yyyy').format(fecha);

            totalAcumulado += m;
            dataAcumulada[c] = (dataAcumulada[c] ?? 0) + m;

            if (fechaStr == hoyStr) {
              totalHoy += m;
              dataHoy[c] = (dataHoy[c] ?? 0) + m;
            }
          }

          // Cálculo del Saco (Hucha)
          // Asumimos que el "saco" es el ahorro acumulado (Presupuesto x Días - Gasto Total)
          // Para simplificar al peregrino, lo calculamos sobre los días que hay registros
          int diasConGastos = snapshot.data!.docs
              .map((d) => DateFormat('dd/MM/yyyy')
                  .format((d['fecha'] as Timestamp).toDate()))
              .toSet()
              .length;
          double ahorroTotal = (diasConGastos * _dailyBudget) - totalAcumulado;

          return Column(
            children: [
              _buildSacoCard(ahorroTotal),
              _buildChartsRow(dataHoy, dataAcumulada, totalHoy),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(children: [
                  Icon(Icons.history, size: 16, color: Colors.grey),
                  SizedBox(width: 5),
                  Text("MOVIMIENTOS RECIENTES",
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.2)),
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
        label: const Text("AÑADIR GASTO",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        icon: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildSacoCard(double balance) {
    bool esPositivo = balance >= 0;
    return Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, 5))
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("ESTADO DEL SACO",
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey)),
              const SizedBox(height: 5),
              Text("${balance.toStringAsFixed(2)} €",
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: esPositivo ? Colors.green : Colors.red)),
            ],
          ),
          Icon(esPositivo ? Icons.shopping_bag : Icons.shopping_bag_outlined,
              size: 50,
              color: esPositivo
                  ? Colors.green.withOpacity(0.2)
                  : Colors.red.withOpacity(0.2)),
        ],
      ),
    );
  }

  Widget _buildChartsRow(
      Map<String, double> hoy, Map<String, double> acumulado, double totalHoy) {
    return Container(
      height: 180,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Expanded(child: _buildPieTile("GASTO HOY", hoy, true, totalHoy)),
          Expanded(child: _buildPieTile("TOTAL VIAJE", acumulado, false, 0)),
        ],
      ),
    );
  }

  Widget _buildPieTile(
      String title, Map<String, double> data, bool isDaily, double spentHoy) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Text(title,
              style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey)),
          Expanded(
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 20,
                sections: _generateSections(data, isDaily, spentHoy),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<PieChartSectionData> _generateSections(
      Map<String, double> data, bool isDaily, double spent) {
    List<PieChartSectionData> sections = [];

    data.forEach((key, value) {
      if (value > 0) {
        sections.add(PieChartSectionData(
          color: _conceptColors[key],
          value: value,
          title: '',
          radius: 15,
        ));
      }
    });

    if (isDaily) {
      double resta = _dailyBudget - spent;
      if (resta > 0) {
        sections.add(PieChartSectionData(
          color: _conceptColors['Disponible'],
          value: resta,
          title: '',
          radius: 10,
        ));
      }
    }

    if (sections.isEmpty) {
      sections.add(PieChartSectionData(
          color: Colors.grey[200]!, value: 1, title: '', radius: 10));
    }

    return sections;
  }

  Widget _buildTransactionItem(
      String id, String concepto, double monto, DateTime fecha) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        onTap: () => _openExpenseForm(id: id, amount: monto, concept: concepto),
        leading: Container(
          width: 4,
          height: 30,
          decoration: BoxDecoration(
              color: _conceptColors[concepto],
              borderRadius: BorderRadius.circular(10)),
        ),
        title: Text(concepto,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(DateFormat('dd/MM/yyyy · HH:mm').format(fecha),
            style: const TextStyle(fontSize: 10, color: Colors.grey)),
        trailing: Text("-${monto.toStringAsFixed(2)} €",
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      ),
    );
  }
}
