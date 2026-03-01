import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  final _conceptController = TextEditingController();
  final _amountController = TextEditingController();
  String _selectedCategory = 'Comida';
  final userId = FirebaseAuth.instance.currentUser?.uid;

  // AGREGAR GASTO A FIRESTORE
  Future<void> _addExpense() async {
    if (_conceptController.text.isEmpty || _amountController.text.isEmpty)
      return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('expenses')
        .add({
      'concepto': _conceptController.text.trim(),
      'monto': double.tryParse(_amountController.text) ?? 0.0,
      'categoria': _selectedCategory,
      'fecha': FieldValue.serverTimestamp(),
    });

    _conceptController.clear();
    _amountController.clear();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const Color azul = Color(0xFF0D3B66);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF0),
      appBar: AppBar(
        title: const Text("CONTROL DE GASTOS",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: azul,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          _buildTotalSummary(azul),
          Expanded(child: _buildExpensesList(azul)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFFFFCC00),
        onPressed: () => _showAddDialog(azul),
        child: const Icon(Icons.add, color: azul),
      ),
    );
  }

  // WIDGET: RESUMEN TOTAL GASTADO
  Widget _buildTotalSummary(Color color) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('expenses')
          .snapshots(),
      builder: (context, snapshot) {
        double total = 0;
        if (snapshot.hasData) {
          total = snapshot.data!.docs
              .fold(0, (sum, doc) => sum + (doc['monto'] as double));
        }
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(25),
          color: color,
          child: Column(
            children: [
              const Text("TOTAL INVERTIDO",
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              Text("${total.toStringAsFixed(2)} €",
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        );
      },
    );
  }

  // WIDGET: LISTA DE GASTOS
  Widget _buildExpensesList(Color color) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('expenses')
          .orderBy('fecha', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs;
        return ListView.builder(
          padding: const EdgeInsets.all(15),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final item = docs[index];
            return Card(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                  side: const BorderSide(color: Colors.black12)),
              child: ListTile(
                leading: _getCategoryIcon(item['categoria']),
                title: Text(item['concepto'],
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(item['categoria']),
                trailing: Text("-${item['monto']} €",
                    style: const TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold)),
              ),
            );
          },
        );
      },
    );
  }

  Widget _getCategoryIcon(String cat) {
    switch (cat) {
      case 'Comida':
        return const Icon(Icons.restaurant, color: Colors.orange);
      case 'Albergue':
        return const Icon(Icons.bed, color: Colors.blue);
      default:
        return const Icon(Icons.shopping_bag, color: Colors.grey);
    }
  }

  // DIÁLOGO PARA AÑADIR GASTO
  void _showAddDialog(Color color) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 20,
            right: 20,
            top: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _conceptController,
                decoration: const InputDecoration(labelText: "Concepto")),
            TextField(
                controller: _amountController,
                decoration: const InputDecoration(labelText: "Cantidad (€)"),
                keyboardType: TextInputType.number),
            DropdownButton<String>(
              value: _selectedCategory,
              isExpanded: true,
              items: ['Comida', 'Albergue', 'Otros']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedCategory = v!),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 50)),
                onPressed: _addExpense,
                child: const Text("ANOTAR GASTO")),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
