import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static bool get isConfigured => true;

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBUGY66tl1qEcA2ZhBmSeTCKaP7nVvOJjo',
    appId: '1:785752001657:web:b5ee37b6800635aceb98a8',
    messagingSenderId: '785752001657',
    projectId: 'mujeebapp',
    authDomain: 'mujeebapp.firebaseapp.com',
    storageBucket: 'mujeebapp.firebasestorage.app',
    measurementId: 'G-SP8TQL3EDV',
  );

  static const FirebaseOptions android = web;
  static const FirebaseOptions ios = web;
}
