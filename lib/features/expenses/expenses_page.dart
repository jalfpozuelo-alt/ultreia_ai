import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  final TextEditingController _montoController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  // PONER A CERO (Borrado masivo)
  Future<void> _resetearTodo() async {
    final user = FirebaseAuth.instance.currentUser;
    final docs = await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .collection('gastos')
        .get();
    final batch = FirebaseFirestore.instance.batch();
    for (var doc in docs.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  // DIÁLOGO PARA AÑADIR O MODIFICAR
  void _mostrarDialogo({String? id, double? monto, String? desc}) {
    if (id != null) {
      _montoController.text = monto.toString();
      _descController.text = desc!;
    } else {
      _montoController.clear();
      _descController.clear();
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(id == null ? "Nuevo Gasto" : "Editar Gasto"),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: _montoController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: "Euros")),
          TextField(
              controller: _descController,
              decoration: const InputDecoration(labelText: "Concepto")),
        ]),
        actions: [
          ElevatedButton(
              onPressed: () async {
                final user = FirebaseAuth.instance.currentUser;
                final data = {
                  'monto': double.parse(_montoController.text),
                  'descripcion': _descController.text,
                  'fecha': id == null ? Timestamp.now() : null,
                };
                if (id == null) {
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(user!.uid)
                      .collection('gastos')
                      .add(data);
                } else {
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(user!.uid)
                      .collection('gastos')
                      .doc(id)
                      .update({
                    'monto': data['monto'],
                    'descripcion': data['descripcion']
                  });
                }
                Navigator.pop(context);
              },
              child: const Text("Guardar")),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text("GASTOS",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D3B66),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
              icon: const Icon(Icons.delete_forever), onPressed: _resetearTodo)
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
          double total = 0;
          for (var d in snapshot.data!.docs) {
            total += (d['monto'] as num).toDouble();
          }

          return Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(25),
              color: const Color(0xFFFFCC00),
              child: Column(children: [
                const Text("TOTAL ACUMULADO",
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Text("${total.toStringAsFixed(2)} €",
                    style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0D3B66))),
              ]),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, index) {
                  var doc = snapshot.data!.docs[index];
                  return ListTile(
                    leading: const Icon(Icons.euro, color: Colors.green),
                    title: Text(doc['descripcion']),
                    subtitle: Text(
                        "${(doc['fecha'] as Timestamp).toDate().toString().substring(0, 10)}"),
                    trailing: Text("${doc['monto']} €",
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () => _mostrarDialogo(
                        id: doc.id,
                        monto: doc['monto'],
                        desc: doc['descripcion']),
                  );
                },
              ),
            ),
          ]);
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF0D3B66),
        child: const Icon(Icons.add, color: Colors.white),
        onPressed: () => _mostrarDialogo(),
      ),
    );
  }
}
