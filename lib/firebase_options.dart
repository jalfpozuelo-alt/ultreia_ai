import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
            'DefaultFirebaseOptions are not supported for this platform.');
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBotWWAOn52KzWdGlxr714DF7SCrvi14q8',
    appId: '1:201054238869:web:abf076bec472bf3c4a839c',
    messagingSenderId: '201054238869',
    projectId: 'ultreia-ai',
    authDomain: 'ultreia-ai.firebaseapp.com',
    storageBucket: 'ultreia-ai.firebasestorage.app',
    measurementId: 'G-79KRFL13G3',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBotWWAOn52KzWdGlxr714DF7SCrvi14q8',
    appId:
        '1:201054238869:android:tu_id_android', // Estos ya los deberías tener de antes
    messagingSenderId: '201054238869',
    projectId: 'ultreia-ai',
    storageBucket: 'ultreia-ai.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBotWWAOn52KzWdGlxr714DF7SCrvi14q8',
    appId:
        '1:201054238869:ios:tu_id_ios', // Estos ya los deberías tener de antes
    messagingSenderId: '201054238869',
    projectId: 'ultreia-ai',
    storageBucket: 'ultreia-ai.firebasestorage.app',
  );
}
