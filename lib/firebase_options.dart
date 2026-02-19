import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDHbxbhFc5FZinSMpMZlPWe9aEaKfgNxZg',
    appId: '1:131365090726:web:8c631052936a0fcdf84b67',
    messagingSenderId: '131365090726',
    projectId: 'bigsoft-6d732',
    authDomain: 'bigsoft-6d732.firebaseapp.com',
    storageBucket: 'bigsoft-6d732.firebasestorage.app',
    measurementId: 'G-DN6QJF1DM6',
  );

  // Android configuration - Uses the same project
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDHbxbhFc5FZinSMpMZlPWe9aEaKfgNxZg',
    appId: '1:131365090726:android:bigsoft6d732', // This needs to be updated with actual Android app ID
    messagingSenderId: '131365090726',
    projectId: 'bigsoft-6d732',
    storageBucket: 'bigsoft-6d732.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDHbxbhFc5FZinSMpMZlPWe9aEaKfgNxZg',
    appId: '1:131365090726:ios:bigsoft6d732',
    messagingSenderId: '131365090726',
    projectId: 'bigsoft-6d732',
    storageBucket: 'bigsoft-6d732.firebasestorage.app',
    iosBundleId: 'com.example.totalComMobile',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyDHbxbhFc5FZinSMpMZlPWe9aEaKfgNxZg',
    appId: '1:131365090726:ios:bigsoft6d732',
    messagingSenderId: '131365090726',
    projectId: 'bigsoft-6d732',
    storageBucket: 'bigsoft-6d732.firebasestorage.app',
    iosBundleId: 'com.example.totalComMobile',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDHbxbhFc5FZinSMpMZlPWe9aEaKfgNxZg',
    appId: '1:131365090726:web:8c631052936a0fcdf84b67',
    messagingSenderId: '131365090726',
    projectId: 'bigsoft-6d732',
    authDomain: 'bigsoft-6d732.firebaseapp.com',
    storageBucket: 'bigsoft-6d732.firebasestorage.app',
    measurementId: 'G-DN6QJF1DM6',
  );
}
