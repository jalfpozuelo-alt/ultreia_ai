import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'firebase_options.dart';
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
    WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
    FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

    bool firebaseOk = false;

    try {
      // 🔥 Firebase init seguro
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      firebaseOk = true;
    } catch (e) {
      debugPrint("🚨 Firebase init error: $e");
    }

    // 🚀 Init no bloqueante
    CaminoManager().init().catchError((e) {
      debugPrint("⚠️ Error no crítico en assets: $e");
    });

    FlutterNativeSplash.remove();

    runApp(MyApp(firebaseReady: firebaseOk));
  }, (error, stack) {
    debugPrint("🚨 Error asíncrono capturado: $error");
  });
}

class MyApp extends StatelessWidget {
  final bool firebaseReady;
  const MyApp({super.key, required this.firebaseReady});

  @override
  Widget build(BuildContext context) {
    const Color azulOficial = Color(0xFF041E42);
    const Color amarilloOficial = Color(0xFFFFCD00);

    final GoRouter router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginPage(),
        ),
        GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterPage(),
        ),

        ShellRoute(
          builder: (context, state, child) => MainWrapper(child: child),
          routes: [
            GoRoute(path: '/home', builder: (context, state) => HomePage()),
            GoRoute(path: '/gastos', builder: (context, state) => ExpensesPage()),
            GoRoute(path: '/chat', builder: (context, state) => ChatPage()),
            GoRoute(path: '/diario', builder: (context, state) => DiarioPage()),
            GoRoute(
              path: '/chat-social',
              builder: (context, state) => PeregrinosChatPage(),
            ),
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
          },
        ),

        GoRoute(
          path: '/editor-diario',
          builder: (context, state) {
            final extra = state.extra as Map<String, dynamic>?;
            return EditorDiarioPage(
              etapaSugerida: extra?['etapaSugerida'] as String?,
              entradaExistente:
                  extra?['entradaExistente'] as DocumentSnapshot?,
            );
          },
        ),

        GoRoute(
          path: '/profile',
          builder: (context, state) => ProfilePage(),
        ),
      ],
    );

    return MaterialApp.router(
      title: 'ULTRE.IA',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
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
        ),
      ),
      builder: (context, child) {
        if (!firebaseReady) {
          return const Scaffold(
            body: Center(
              child: Text(
                'Error inicializando Firebase.\nRevisa configuración del proyecto.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return child!;
      },
    );
  }
}

class MainWrapper extends StatelessWidget {
  final Widget child;
  const MainWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final GoRouterState state = GoRouterState.of(context);
    final String location = state.uri.toString();
    final bool keyboardOpen =
        MediaQuery.of(context).viewInsets.bottom > 0;

    int indexNav = 0;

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
    }

    return Scaffold(
      body: child,
      bottomNavigationBar: keyboardOpen
          ? const SizedBox.shrink()
          : BottomNavigationBar(
              currentIndex: indexNav,
              onTap: (index) {
                final routes = [
                  '/home',
                  '/gastos',
                  '/chat',
                  '/diario',
                  '/chat-social'
                ];
                context.go(routes[index]);
              },
              type: BottomNavigationBarType.fixed,
              backgroundColor: const Color(0xFF041E42),
              selectedItemColor: const Color(0xFFFFCD00),
              unselectedItemColor: Colors.white60,
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: "Inicio"),
                BottomNavigationBarItem(icon: Icon(Icons.payments), label: "Gastos"),
                BottomNavigationBarItem(icon: Icon(Icons.auto_awesome), label: "IA"),
                BottomNavigationBarItem(icon: Icon(Icons.book), label: "Diario"),
                BottomNavigationBarItem(icon: Icon(Icons.forum), label: "Social"),
              ],
            ),
    );
  }
}