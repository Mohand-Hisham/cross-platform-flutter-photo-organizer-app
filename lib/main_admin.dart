import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/config.dart';
import 'core/firebase/firebase_providers.dart';
import 'features/admin/admin_app.dart';

/// The staff console. A separate web build, so none of it ships inside the phone app:
/// `flutter build web -t lib/main_admin.dart`
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = AppConfig.firebaseOptions;
  final overrides = [cloudEnabledProvider.overrideWithValue(options != null)];
  if (options != null) {
    await Firebase.initializeApp(options: options);
    if (AppConfig.useEmulators) {
      final c = ProviderContainer();
      await c.read(authProvider).useAuthEmulator(AppConfig.emulatorHost, 9099);
      c.read(firestoreProvider).useFirestoreEmulator(AppConfig.emulatorHost, 8080);
      await c.read(storageProvider).useStorageEmulator(AppConfig.emulatorHost, 9199);
      c.read(functionsProvider).useFunctionsEmulator(AppConfig.emulatorHost, 5001);
      c.dispose();
    }
  }
  runApp(ProviderScope(overrides: overrides, child: const AdminApp()));
}
