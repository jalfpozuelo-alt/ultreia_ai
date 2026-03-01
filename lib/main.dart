import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'firebase_options.dart';

// Importaciones de tus pantallas
import 'package:ultreia_ai/features/auth/login_page.dart';
import 'package:ultreia_ai/features/auth/register_page.dart';
import 'package:ultreia_ai/features/home/home_page.dart';
import 'package:ultreia_ai/features/profile/profile_page.dart';
import 'package:ultreia_ai/features/profile/credential_card_page.dart';
import 'package:ultreia_ai/features/chat/chat_page.dart';
import 'package:ultreia_ai/features/expenses/expenses_page.dart'; // <--- NUEVA IMPORTACIÓN DE GASTOS

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

final GoRouter _router = GoRouter(
  initialLocation:
      FirebaseAuth.instance.currentUser == null ? '/login' : '/home',
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
    GoRoute(path: '/home', builder: (context, state) => const HomePage()),
    GoRoute(
        path: '/register', builder: (context, state) => const RegisterPage()),
    GoRoute(path: '/profile', builder: (context, state) => const ProfilePage()),
    GoRoute(
        path: '/credencial',
        builder: (context, state) => const CredentialCardPage()),

    // RUTA DEL CHAT IA
    GoRoute(path: '/chat', builder: (context, state) => const ChatPage()),

    // NUEVA RUTA DE GASTOS
    GoRoute(path: '/gastos', builder: (context, state) => const ExpensesPage()),
  ],
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Ultreia AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF0D3B66),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D3B66)),
      ),
      routerConfig: _router,
    );
  }
}
