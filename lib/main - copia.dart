// PATH: lib/main.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'firebase_options.dart'; //[cite: 1]
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'package:ultreia_ai/core/managers/camino_manager.dart';
import 'package:ultreia_ai/features/auth/login_page.dart';
import 'package:ultreia_ai/features/auth/register_page.dart';
import 'package:ultreia_ai/features/home/home_page.dart';
import 'package:ultreia_ai/features/chat/chat_page.dart';
import 'package:ultreia_ai/features/chat/peregrinos_chat_page.dart';
import 'package:ultreia_ai/features/expenses/expenses_page.dart';
import 'package:ultreia_ai/features/profile/profile_page.dart';
import 'package:ultreia_ai/features/tablon/tablon_page.dart';
import 'package:ultreia_ai/features/mapa/mapa_real_page.dart';
import 'package:ultreia_ai/features/diario/diario_page.dart';
import 'package:ultreia_ai/features/diario/editor_diario_page.dart';

void main() async {
  runZonedGuarded(() async {
    // 1. Inicialización básica del motor
    WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
    FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

    // 2. FORZAR REMOCIÓN DEL SPLASH (Evita el círculo infinito)
    // Lo quitamos antes de las cargas pesadas para que el usuario vea progreso
    Timer(const Duration(milliseconds: 500), () {
      FlutterNativeSplash.remove();
    });

    try {
      // 3. Inicialización de Firebase con tiempo límite estricto
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform, //[cite: 1]
        ).timeout(const Duration(seconds: 8));
      }

      // 4. Inicialización de CaminoManager en segundo plano
      // No bloqueamos el arranque por los assets[cite: 2]
      CaminoManager().init().catchError((e) {
        debugPrint("⚠️ Error no crítico en assets: $e");
      });
    } catch (e) {
      debugPrint("🚨 Error en inicialización inicial: $e");
      // Aun con error, intentamos arrancar la app
    }

    runApp(const MyApp());
  }, (error, stack) {
    debugPrint("🚨 Error asíncrono capturado: $error");
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    const Color azulOficial = Color(0xFF041E42);
    const Color amarilloOficial = Color(0xFFFFCD00);

    final GoRouter _router = GoRouter(
      initialLocation:
          FirebaseAuth.instance.currentUser == null ? '/login' : '/home',
      errorBuilder: (context, state) => Scaffold(
        body: Center(child: Text("Error de navegación: ${state.error}")),
      ),
      routes: [
        GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
        GoRoute(
            path: '/register',
            builder: (context, state) => const RegisterPage()),
        ShellRoute(
          builder: (context, state, child) => MainWrapper(child: child),
          routes: [
            GoRoute(path: '/home', builder: (context, state) => HomePage()),
            GoRoute(
                path: '/gastos', builder: (context, state) => ExpensesPage()),
            GoRoute(path: '/chat', builder: (context, state) => ChatPage()),
            GoRoute(path: '/diario', builder: (context, state) => DiarioPage()),
            GoRoute(
                path: '/chat-social',
                builder: (context, state) => PeregrinosChatPage()),
            GoRoute(
              path: '/mapa',
              builder: (context, state) {
                final extra = state.extra as Map<String, dynamic>?;
                return MapaRealPage(etapaSeleccionada: extra);
              },
            ),
          ],
        ),
        GoRoute(
            path: '/tablon',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return TablonPage(mensajeIdResaltado: extra?['id']);
            }),
        GoRoute(
            path: '/editor-diario',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return EditorDiarioPage(
                etapaSugerida: extra?['etapaSugerida'] as String?,
                entradaExistente:
                    extra?['entradaExistente'] as DocumentSnapshot?,
              );
            }),
        GoRoute(path: '/profile', builder: (context, state) => ProfilePage()),
      ],
    );

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: MaterialApp.router(
        title: 'ULTRE.IA',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('es', 'ES')],
        locale: const Locale('es', 'ES'),
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: azulOficial),
          appBarTheme: const AppBarTheme(
            backgroundColor: azulOficial,
            foregroundColor: amarilloOficial,
            centerTitle: true,
            titleTextStyle:
                TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ),
        routerConfig: _router,
      ),
    );
  }
}

class MainWrapper extends StatelessWidget {
  final Widget child;
  const MainWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    // PROTECCIÓN DE NAVEGACIÓN[cite: 1]
    final GoRouterState? state = GoRouterState.of(context);
    final String location = state?.uri.toString() ?? '/home';
    final bool isKeyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    int indexNav;
    if (location.startsWith('/home') || location.startsWith('/mapa')) {
      indexNav = 0;
    } else if (location.startsWith('/gastos')) {
      indexNav = 1;
    } else if (location.startsWith('/chat') &&
        !location.startsWith('/chat-social')) {
      indexNav = 2;
    } else if (location.startsWith('/diario')) {
      indexNav = 3;
    } else if (location.startsWith('/chat-social')) {
      indexNav = 4;
    } else {
      indexNav = 0;
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: AutofillGroup(child: child),
      bottomNavigationBar: isKeyboardVisible
          ? const SizedBox.shrink()
          : BottomNavigationBar(
              currentIndex: indexNav,
              onTap: (index) {
                final paths = [
                  '/home',
                  '/gastos',
                  '/chat',
                  '/diario',
                  '/chat-social'
                ];
                context.go(paths[index]);
              },
              type: BottomNavigationBarType.fixed,
              backgroundColor: const Color(0xFF041E42),
              selectedItemColor: const Color(0xFFFFCD00),
              unselectedItemColor: Colors.white60,
              selectedLabelStyle:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 10),
              unselectedLabelStyle: const TextStyle(fontSize: 10),
              items: [
                const BottomNavigationBarItem(
                    icon: Icon(Icons.home_filled), label: "Inicio"),
                const BottomNavigationBarItem(
                    icon: Icon(Icons.payments_outlined), label: "Gastos"),
                BottomNavigationBarItem(
                  icon: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                        color: Color(0xFFFFCD00), shape: BoxShape.circle),
                    child: const Icon(Icons.auto_awesome,
                        color: Color(0xFF041E42), size: 24),
                  ),
                  label: "Guía AI",
                ),
                const BottomNavigationBarItem(
                    icon: Icon(Icons.auto_stories_outlined), label: "Diario"),
                const BottomNavigationBarItem(
                    icon: Icon(Icons.forum_outlined), label: "Social"),
              ],
            ),
    );
  }
}
