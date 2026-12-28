// Podaci za povezivanje s VAŠIM Firebase projektom.
//
// Ovaj fajl popunjavate jednom, prema uputstvu u README.md (poglavlje
// "Povezivanje s Firebaseom"). Vrijednosti nalazite u Firebase konzoli:
// Project settings > General > Your apps.
//
// Ako imate instaliran FlutterFire CLI, komanda `flutterfire configure`
// automatski prepisuje ovaj fajl ispravnim vrijednostima.
//
// Ove vrijednosti nisu tajne lozinke: pristup podacima štite sigurnosna
// pravila (firestore.rules), pa fajl smije biti u repozitoriju.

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
      case TargetPlatform.macOS:
        return ios;
      default:
        return web;
    }
  }

  /// Zajedničko za sve platforme.
  static const String _projectId = 'duha-dbc3b';
  static const String _messagingSenderId = '669552227371';

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAaiwfNbqN5KySpJ6ZHprH811bj7tGqgME',
    appId: '1:669552227371:android:301e8a424c528de188e66e',
    messagingSenderId: _messagingSenderId,
    projectId: _projectId,
    storageBucket: '$_projectId.firebasestorage.app',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'POPUNITI_WEB_API_KEY',
    appId: 'POPUNITI_WEB_APP_ID',
    messagingSenderId: _messagingSenderId,
    projectId: _projectId,
    authDomain: '$_projectId.firebaseapp.com',
    storageBucket: '$_projectId.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'POPUNITI_IOS_API_KEY',
    appId: 'POPUNITI_IOS_APP_ID',
    messagingSenderId: _messagingSenderId,
    projectId: _projectId,
    storageBucket: '$_projectId.firebasestorage.app',
    iosBundleId: 'com.medinmujkovic.duhaApp',
  );
}
