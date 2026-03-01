import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Registrar un nuevo peregrino
  Future<String?> registerPilgrim({
    required String email,
    required String password,
    required String name,
    required String role,
    required String path,
    required String country,
  }) async {
    try {
      UserCredential result = await _auth.createUserWithEmailAndPassword(
          email: email, password: password);

      User? user = result.user;

      if (user != null) {
        await _db.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'name': name,
          'email': email,
          'role': role,
          'selectedPath': path,
          'country': country,
          'registrationDate': DateTime.now(),
        });
        return null;
      }
      return "Error al crear el usuario";
    } catch (e) {
      return e.toString();
    }
  }

  // Iniciar sesión (Login)
  Future<String?> loginPilgrim({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      return null; // Éxito
    } catch (e) {
      return e.toString();
    }
  }

  // Obtener datos del peregrino logueado
  Future<Map<String, dynamic>?> getPilgrimData() async {
    User? user = _auth.currentUser;
    if (user != null) {
      DocumentSnapshot doc = await _db.collection('users').doc(user.uid).get();
      return doc.data() as Map<String, dynamic>?;
    }
    return null;
  }
}
