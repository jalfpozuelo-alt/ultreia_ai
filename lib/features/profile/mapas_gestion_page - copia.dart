// Este software es propiedad de Alfonso Pozuelo.
// Copyright © 2026 Alfonso Pozuelo. Todos los derechos reservados.
// Prohibida su reproducción, distribución o modificación sin autorización explícita.

import 'package:flutter/material.dart';
import 'package:ultreia_ai/services/mapa_offline_service.dart';

/**
 * ############################################################################
 * PÁGINA: MapasGestionPage v9.2 (FULL SOURCE - STABLE)
 * ############################################################################
 * - UI: Diseño premium con estética de archivos y bordes rectos.
 * - REACTIVIDAD: Uso de Streams anidados para progreso y lista de archivos.
 * - OPTIMIZACIÓN: Eliminación de setState en el progreso para evitar bloqueos.
 * ############################################################################
 */

class MapasGestionPage extends StatefulWidget {
  const MapasGestionPage({super.key});

  @override
  State<MapasGestionPage> createState() => _MapasGestionPageState();
}

class _MapasGestionPageState extends State<MapasGestionPage> {
  // Referencia al Singleton del servicio
  final MapaOfflineService _mapaService = MapaOfflineService();

  // Paleta de colores corporativa
  static const Color azulPremium = Color(0xFF041E42);
  static const Color oroPremium = Color(0xFFFFCD00);
  static const Color grisFondoArchivo = Color(0xFFF7F8FA);
  static const Color blanco = Colors.white;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: blanco,
      appBar: AppBar(
        title: const Text(
          "GESTIÓN DE MAPAS",
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: oroPremium),
        ),
        backgroundColor: azulPremium,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: oroPremium),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<Map<String, double>>(
        // CAPA 1: Escucha el progreso de las descargas activas
        stream: _mapaService.progresoStream,
        builder: (context, progresoSnapshot) {
          final progresosActivos = progresoSnapshot.data ?? {};

          return StreamBuilder<List<MapaOfflineModel>>(
            // CAPA 2: Escucha la lista de mapas de Firestore y su estado en disco
            stream: _mapaService.getMapasDisponibles(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(
                    child: CircularProgressIndicator(
                        color: azulPremium, strokeWidth: 2));
              }

              if (snapshot.hasError) {
                return const Center(
                    child: Text("Error al sincronizar con el servidor."));
              }

              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(
                    child: Text("No hay paquetes cartográficos disponibles."));
              }

              final mapas = snapshot.data!;

              return Column(
                children: [
                  _buildHeaderRectangular(),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(15),
                      itemCount: mapas.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final mapa = mapas[index];

                        // Estado: ¿Se está descargando según el motor?
                        final bool estaSiendoDescargado = _mapaService
                            .mapasEnDescargaActiva
                            .contains(mapa.id);

                        // Valor de progreso recuperado del Stream global
                        final double valorProgreso =
                            progresosActivos[mapa.id] ??
                                _mapaService.obtenerProgresoActual(mapa.id);

                        return _buildMapaFileRow(
                            mapa, estaSiendoDescargado, valorProgreso);
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildHeaderRectangular() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      color: azulPremium,
      child: const Text(
        "VERIFICACIÓN DE ESTADO: Los mapas se verifican en tiempo real. El proceso en segundo plano garantiza la integridad del archivo aunque salga de esta pantalla.",
        style: TextStyle(
            color: Colors.white70,
            fontSize: 10,
            fontWeight: FontWeight.w400,
            height: 1.4),
      ),
    );
  }

  Widget _buildMapaFileRow(
      MapaOfflineModel mapa, bool descargando, double progreso) {
    // Un mapa solo tiene el "Check" si el archivo existe y el servicio ya no está escribiendo en él
    final bool mostrarCheckFinal = mapa.estaDescargado && !descargando;

    return Container(
      decoration: BoxDecoration(
        color: grisFondoArchivo,
        border: Border.all(color: Colors.black.withOpacity(0.05)),
        borderRadius: BorderRadius.zero, // Estética técnica, sin redondeos
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.insert_drive_file_outlined,
                    color: azulPremium.withOpacity(0.5), size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mapa.nombre.toUpperCase(),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: azulPremium)),
                      Text("${mapa.tamano} • ${mapa.categoria}",
                          style: const TextStyle(
                              fontSize: 10, color: Colors.black54)),
                    ],
                  ),
                ),
                _buildActionArea(mapa, descargando, mostrarCheckFinal),
              ],
            ),
          ),
          // La barra de progreso solo aparece si el mapa está activo en el motor
          if (descargando)
            LinearProgressIndicator(
              value: progreso > 0 ? progreso : null,
              minHeight: 2,
              backgroundColor: Colors.black12,
              valueColor: const AlwaysStoppedAnimation<Color>(azulPremium),
            ),
        ],
      ),
    );
  }

  Widget _buildActionArea(MapaOfflineModel mapa, bool enProgreso, bool listo) {
    if (enProgreso) {
      return const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: azulPremium));
    }

    if (listo) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 20),
          const SizedBox(width: 8),
          IconButton(
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.delete_outline,
                color: Colors.redAccent, size: 20),
            onPressed: () => _confirmarBorrado(mapa),
          ),
        ],
      );
    }

    return IconButton(
      constraints: const BoxConstraints(),
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.download_sharp, color: azulPremium, size: 22),
      onPressed: () => _lanzarDescarga(mapa),
    );
  }

  void _lanzarDescarga(MapaOfflineModel mapa) {
    // Feedback táctil/visual al usuario
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text("Descarga iniciada. Verificando espacio..."),
      duration: Duration(seconds: 2),
      behavior: SnackBarBehavior.floating,
    ));

    // Ejecución en el motor Singleton
    _mapaService.descargarMapa(
      mapa: mapa,
      alProgresar: (_) {
        // No llamamos a setState aquí. El StreamBuilder se encarga de redibujar
        // cuando el Stream del servicio emite un nuevo valor.
      },
      alTerminar: () {
        if (mounted)
          setState(() {}); // Refresco final para cambiar icono a Check
      },
      alError: (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text("Error: $e"), backgroundColor: Colors.redAccent));
        }
      },
    );
  }

  void _confirmarBorrado(MapaOfflineModel mapa) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Text("GESTIÓN DE ARCHIVOS",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        content: Text("¿Desea eliminar '${mapa.nombre}' para liberar espacio?"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text("CANCELAR", style: TextStyle(color: Colors.grey))),
          TextButton(
              onPressed: () async {
                await MapaOfflineService.borrarMapaLocal(mapa.id);
                Navigator.pop(ctx);
                if (mounted) setState(() {}); // Refresca para ocultar el Check
              },
              child: const Text("ELIMINAR",
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }
}
