import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/config.dart';
import 'app/firebase_init.dart';
import 'core/db/app_database.dart';
import 'core/firebase/firebase_providers.dart';
import 'features/albums/data/sqlite_library_store.dart';
import 'features/backup/data/backup_data.dart';
import 'features/backup/presentation/backup_controller.dart';
import 'features/gallery/data/device_gallery_repository.dart';
import 'features/gallery/presentation/gallery_providers.dart';
import 'features/notifications/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  PaintingBinding.instance.imageCache.maximumSizeBytes = 160 << 20;
  _registerFontLicences();

  final (prefs, db, cloud) = await (SharedPreferences.getInstance(), AppDatabase.open(), initFirebase()).wait;
  if (cloud && !kIsWeb && !AppConfig.useEmulators && !AppConfig.freeSigning) FirebaseMessaging.onBackgroundMessage(onBackgroundPush);

  runApp(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      cloudEnabledProvider.overrideWithValue(cloud),
      galleryRepositoryProvider.overrideWithValue(DeviceGalleryRepository(prefs)),
      libraryStoreProvider.overrideWithValue(SqliteLibraryStore(db)),
      backupLedgerProvider.overrideWithValue(SqliteBackupLedger(db)),
    ],
    child: const TesseraApp(),
  ));
}

void _registerFontLicences() => LicenseRegistry.addLicense(() async* {
  for (final f in const ['BricolageGrotesque', 'Figtree']) {
    yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/OFL-$f.txt'));
  }
});
