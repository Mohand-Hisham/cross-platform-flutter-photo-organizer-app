import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import 'config.dart';

/// Connects to Firebase when a project is configured. Returns whether cloud features are available.
Future<bool> initFirebase() async {
  final options = AppConfig.firebaseOptions;
  if (options == null) return false;
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
    if (AppConfig.useEmulators) {
      const host = AppConfig.emulatorHost;
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
      await FirebaseStorage.instance.useStorageEmulator(host, 9199);
      FirebaseFunctions.instanceFor(region: AppConfig.functionsRegion).useFunctionsEmulator(host, 5001);
    } else if (AppConfig.appCheck && !kIsWeb) {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode ? const AppleDebugProvider() : const AppleDeviceCheckProvider());
    }
    FirebaseStorage.instance
      ..setMaxUploadRetryTime(const Duration(minutes: 5))
      ..setMaxDownloadRetryTime(const Duration(minutes: 2));
    return true;
  } catch (e, s) {
    // A bad configuration must not take the on-device features down with it.
    FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'tessera', context: ErrorDescription('while connecting to Firebase')));
    return false;
  }
}
