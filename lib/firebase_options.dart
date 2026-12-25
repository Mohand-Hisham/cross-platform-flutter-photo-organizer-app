import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Placeholder that `flutterfire configure` replaces with your project's values.
///
/// Until then the values come from `--dart-define-from-file=config/firebase.json`, and when they
/// are absent the app runs with its on-device features only. See docs/SETUP.md.
abstract final class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return _web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => _android,
      TargetPlatform.iOS => _ios,
      _ => throw UnsupportedError('Tessera runs on Android and iOS.'),
    };
  }

  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _sender = String.fromEnvironment('FIREBASE_SENDER_ID');

  static const _android = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_ANDROID_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    messagingSenderId: _sender,
    projectId: _project,
    storageBucket: _bucket,
  );
  static const _ios = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_IOS_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_IOS_APP_ID'),
    messagingSenderId: _sender,
    projectId: _project,
    storageBucket: _bucket,
    iosClientId: String.fromEnvironment('FIREBASE_IOS_CLIENT_ID'),
    iosBundleId: String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID'),
  );
  static const _web = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_WEB_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_WEB_APP_ID'),
    messagingSenderId: _sender,
    projectId: _project,
    storageBucket: _bucket,
    authDomain: '$_project.firebaseapp.com',
  );
}
