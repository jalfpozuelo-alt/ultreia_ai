import 'package:cloud_firestore/cloud_firestore.dart';

class DiarioEntry {
  final String? id;
  final DateTime fecha;
  final String contenido;
  final String etapaNombre;
  final List<String> fotos;
  final String? audioUrl;
  final String mood; // Ej: 😊, 😫, 🧘
  final GeoPoint? posicion;

  DiarioEntry({
    this.id,
    required this.fecha,
    required this.contenido,
    required this.etapaNombre,
    this.fotos = const [],
    this.audioUrl,
    this.mood = "👣",
    this.posicion,
  });

  // Para enviar a Firebase
  Map<String, dynamic> toMap() {
    return {
      'fecha': Timestamp.fromDate(fecha),
      'contenido': contenido,
      'etapaNombre': etapaNombre,
      'fotos': fotos,
      'audioUrl': audioUrl,
      'mood': mood,
      'posicion': posicion,
    };
  }

  // Para leer de Firebase
  factory DiarioEntry.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return DiarioEntry(
      id: doc.id,
      fecha: (data['fecha'] as Timestamp).toDate(),
      contenido: data['contenido'] ?? '',
      etapaNombre: data['etapaNombre'] ?? '',
      fotos: List<String>.from(data['fotos'] ?? []),
      audioUrl: data['audioUrl'],
      mood: data['mood'] ?? "👣",
      posicion: data['posicion'],
    );
  }
}
