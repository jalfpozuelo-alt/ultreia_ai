// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.

import 'package:flutter/material.dart';
import 'package:ultreia_ai/services/mapa_offline_service.dart';
import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MapasGestionPage extends StatefulWidget {
  const MapasGestionPage({super.key});

  @override
  State<MapasGestionPage> createState() => _MapasGestionPageState();
}

class _MapasGestionPageState extends State<MapasGestionPage> {
  final MapaOfflineService _mapaService = MapaOfflineService();
  final CaminoManager _caminoManager = CaminoManager();
  String _caminoIdActual = "";

  static const Color azulPremium = Color(0xFF041E42);
  static const Color oroPremium = Color(0xFFFFCD00);
  static const Color grisFondoArchivo = Color(0xFFF7F8FA);

  @override
  void initState() {
    super.initState();
    _cargarConfiguracion();
  }

  Future<void> _cargarConfiguracion() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _caminoIdActual =
          prefs.getString('camino_folder_id') ?? "camino_de_ucles";
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("GESTIÓN DE CARTOGRAFÍA",
            style: TextStyle(
                fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 2)),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: azulPremium,
      ),
      body: StreamBuilder<Map<String, double>>(
          stream: _mapaService.progresoStream,
          builder: (context, snapshot) {
            final progresos = snapshot.data ?? {};

            return ListView(
              padding: const EdgeInsets.only(bottom: 50),
              children: [
                _buildCabecera("MAPAS REGIONALES (ALTA CAPACIDAD)"),

                // --- SECCIÓN DINÁMICA DESDE FIRESTORE ---
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('mapas_offline')
                      .snapshots(),
                  builder: (context, fsSnapshot) {
                    if (!fsSnapshot.hasData)
                      return const LinearProgressIndicator(color: oroPremium);

                    return Column(
                      children: fsSnapshot.data!.docs.map((doc) {
                        final data = doc.data() as Map<String, dynamic>;
                        // Usamos el campo 'url' de Firestore. Si empieza por '/', lo quitamos para Storage.
                        String pathStorage = data['url'] ?? "";
                        if (pathStorage.startsWith('/'))
                          pathStorage = pathStorage.substring(1);

                        return _buildFilaMapa(
                          id: doc.id, // Ej: 'norte'
                          nombre: data['nombre'] ?? "Mapa Regional",
                          subtitulo:
                              "${data['tamano'] ?? ''} • Resolución Base",
                          url:
                              pathStorage, // La ruta exacta que sacamos de la BD
                          progreso: progresos[doc.id],
                        );
                      }).toList(),
                    );
                  },
                ),

                const Divider(
                    height: 40, thickness: 1, indent: 20, endIndent: 20),

                _buildCabecera("ETAPAS DEL CAMINO ACTIVO"),
                ..._caminoManager.etapas.map((e) {
                  final int numEtapa = e['numero'] ?? 0;
                  final String idEtapa = "${_caminoIdActual}_$numEtapa";
                  return _buildFilaMapa(
                    id: idEtapa,
                    nombre: "Etapa $numEtapa: ${e['nombre'] ?? ''}",
                    subtitulo: "Detalle máximo Z17-Z18",
                    url: "mapas/$_caminoIdActual/$idEtapa.mbtiles",
                    progreso: progresos[idEtapa],
                  );
                }),
              ],
            );
          }),
    );
  }

  Widget _buildCabecera(String titulo) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 5),
      child: Text(titulo,
          style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.black45,
              letterSpacing: 1)),
    );
  }

  Widget _buildFilaMapa({
    required String id,
    required String nombre,
    required String subtitulo,
    required String url,
    double? progreso,
  }) {
    return FutureBuilder<bool>(
      future: MapaOfflineService.existeMapaLocal(id),
      builder: (context, snapshot) {
        final existe = snapshot.data ?? false;
        final enDescarga = progreso != null;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          decoration: BoxDecoration(
            color: existe ? Colors.white : grisFondoArchivo,
            border: Border.all(color: Colors.black12),
          ),
          child: Column(
            children: [
              ListTile(
                dense: true,
                leading: Icon(Icons.layers_outlined,
                    color: existe ? oroPremium : Colors.grey, size: 20),
                title: Text(nombre,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text(subtitulo, style: const TextStyle(fontSize: 10)),
                trailing: enDescarga
                    ? Text("${(progreso! * 100).toInt()}%",
                        style: const TextStyle(
                            color: azulPremium, fontWeight: FontWeight.bold))
                    : existe
                        ? IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent, size: 18),
                            onPressed: () => _borrar(id))
                        : IconButton(
                            icon: const Icon(
                                Icons.download_for_offline_outlined,
                                color: azulPremium,
                                size: 18),
                            onPressed: () => _descargar(id, url)),
              ),
              if (enDescarga)
                LinearProgressIndicator(
                    value: progreso,
                    minHeight: 2,
                    backgroundColor: Colors.transparent,
                    color: oroPremium),
            ],
          ),
        );
      },
    );
  }

  void _descargar(String id, String url) {
    _mapaService.descargarMapaConProgreso(
      urlStorage: url,
      etapaId: id,
      alTerminar: () => setState(() {}),
      alError: (e) => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e))),
    );
  }

  void _borrar(String id) async {
    await MapaOfflineService.borrarMapaLocal(id);
    setState(() {});
  }
}
