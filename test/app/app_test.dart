import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tessera/app/app.dart';
import 'package:tessera/core/firebase/firebase_providers.dart';
import 'package:tessera/features/gallery/domain/media.dart';
import 'package:tessera/features/gallery/presentation/gallery_providers.dart';
import 'package:tessera/features/gallery/presentation/media_tile.dart';
import 'package:tessera/features/onboarding/onboarding_screen.dart';

import '../support/fake_gallery.dart';
import '../support/fake_library.dart';

void main() {
  late FakeGallery gallery;
  late FakeLibrary library;

  Future<void> launch(WidgetTester t, {bool onboarded = true, Size size = const Size(400, 860), double text = 1}) async {
    SharedPreferences.setMockInitialValues({if (onboarded) onboardedKey: true});
    final prefs = await SharedPreferences.getInstance();
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(ProviderScope(overrides: [
      prefsProvider.overrideWithValue(prefs), cloudEnabledProvider.overrideWithValue(false),
      galleryRepositoryProvider.overrideWithValue(gallery), libraryStoreProvider.overrideWithValue(library),
    ], child: const TesseraApp()));
    await t.pumpAndSettle();
  }

  setUp(() {
    gallery = FakeGallery.seeded();
    library = FakeLibrary();
  });

  testWidgets('explains photo access before the system is asked, then opens the library', (t) async {
    gallery.state = GalleryAccess.undecided;
    await launch(t, onboarded: false);
    expect(gallery.requests, 0);
    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    for (final s in ['display, organise and edit', 'only when you turn on backup or choose to send', 'opened by the people you send them to', 'don’t receive your private photos']) {
      expect(find.textContaining(s), findsOneWidget, reason: s);
    }
    expect(gallery.requests, 0, reason: 'nothing may be requested before the person continues');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(gallery.requests, 1);
    expect(find.byType(MediaTile), findsWidgets);
  });

  testWidgets('saying no is respected and explained', (t) async {
    gallery
      ..state = GalleryAccess.undecided
      ..stateAfterRequest = GalleryAccess.blocked;
    await launch(t, onboarded: false);
    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await t.tap(find.text('Open settings'));
    expect((gallery.settingsOpened, gallery.requests), (1, 1));
    await t.tap(find.text('Not now'));
    await t.pumpAndSettle();
    expect(find.byType(MediaTile), findsNothing);
    // Access given in system settings is picked up on return.
    gallery.state = GalleryAccess.full;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.byType(MediaTile), findsWidgets);
  });

  testWidgets('limited access shows a way to choose more', (t) async {
    gallery.state = GalleryAccess.limited;
    await launch(t);
    await t.tap(find.text('Add more'));
    await t.pumpAndSettle();
    expect(gallery.limitedOpened, 1);
  });

  testWidgets('selects several photos and puts them in a new album', (t) async {
    await launch(t);
    await t.longPress(find.byType(MediaTile).first);
    await t.pumpAndSettle();
    await t.tap(find.byType(MediaTile).at(2));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('2')), findsOneWidget);
    await t.tap(find.byTooltip('Add to album'));
    await t.pumpAndSettle();
    await t.tap(find.text('New album'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Summer');
    await t.tap(find.text('Create').last);
    await t.pumpAndSettle();
    final a = (await library.albums()).single;
    expect((a.name, a.count), ('Summer', 2));
  });

  testWidgets('deletes only after the system confirms', (t) async {
    await launch(t);
    final before = gallery.items.length;
    Future<void> remove() async {
      await t.tap(find.byTooltip('More actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete from device'));
      await t.pumpAndSettle();
    }

    await t.longPress(find.byType(MediaTile).first);
    await t.pumpAndSettle();

    gallery.allowDelete = false;
    await remove();
    expect(gallery.items.length, before);
    gallery.allowDelete = true;
    await remove();
    expect(gallery.items.length, before - 1);
  });

  for (final (size, text) in const [(Size(360, 640), 1.0), (Size(360, 640), 1.8), (Size(844, 390), 1.0), (Size(1024, 1366), 1.0)]) {
    testWidgets('every tab fits ${size.width.toInt()}×${size.height.toInt()} at $text× text', (t) async {
      await launch(t, size: size, text: text);
      for (final tab in ['Albums', 'Create', 'Sharing', 'Profile', 'Photos']) {
        await t.tap(find.bySemanticsLabel(tab).last);
        await t.pumpAndSettle();
        final e = t.takeException();
        expect(e, isNull, reason: '$tab ${e is FlutterError ? e.toStringDeep() : e}');
      }
    });
    testWidgets('onboarding fits ${size.width.toInt()}×${size.height.toInt()} at $text× text', (t) async {
      gallery.state = GalleryAccess.undecided;
      await launch(t, onboarded: false, size: size, text: text);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Get started'));
      await t.tap(find.text('Get started'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
