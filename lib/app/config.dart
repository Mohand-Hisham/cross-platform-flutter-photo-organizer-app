import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';

/// Build-time settings, passed with `--dart-define` or `--dart-define-from-file`.
/// None of these are secrets: they identify the Firebase project, they don't grant access to it.
abstract final class AppConfig {
  static const appName = 'Tessera';

  /// Runs against the local Firebase Emulator Suite instead of a real project.
  static const useEmulators = bool.fromEnvironment('USE_EMULATORS');
  static const emulatorHost = String.fromEnvironment('EMULATOR_HOST', defaultValue: '10.0.2.2');

  /// OAuth "Web client" id. Needed for Google Sign-In on Android.
  static const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static const appCheck = bool.fromEnvironment('APP_CHECK');

  /// Set for iPhone test builds installed with a free Apple ID (docs/IPHONE_FREE.md). Apple gives
  /// those neither push notifications nor Sign in with Apple, so the app doesn't offer them.
  static const freeSigning = bool.fromEnvironment('FREE_SIGNING');
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL');
  static const functionsRegion = 'us-central1';

  /// Null when no Firebase project has been connected yet. On-device features work regardless.
  static FirebaseOptions? get firebaseOptions {
    if (useEmulators) {
      return const FirebaseOptions(
        apiKey: 'demo-key',
        appId: '1:1:web:1',
        messagingSenderId: '1',
        projectId: 'demo-tessera',
        storageBucket: 'demo-tessera.appspot.com',
      );
    }
    try {
      final o = DefaultFirebaseOptions.currentPlatform;
      return o.apiKey.isEmpty || o.projectId.isEmpty ? null : o;
    } on UnsupportedError {
      return null;
    }
  }
}
