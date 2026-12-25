import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tessera/core/design/theme.dart';
import 'package:tessera/features/albums/domain/library_store.dart';
import 'package:tessera/features/editor/domain/color_matrix.dart';
import 'package:tessera/features/editor/domain/edit_recipe.dart';
import 'package:tessera/features/editor/presentation/crop_view.dart';
import 'package:tessera/features/editor/presentation/edit_painter.dart';
import 'package:tessera/features/editor/presentation/editor_screen.dart';
import 'package:tessera/features/gallery/domain/media.dart';
import 'package:tessera/features/gallery/presentation/gallery_providers.dart';

import '../support/fake_gallery.dart';
import '../support/fake_library.dart';

/// Lets real image decoding and isolates finish, which a widget test's fake clock can't.
Future<void> settle(WidgetTester t, [bool Function()? until]) async {
  for (var i = 0; i < 100; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 100));
    if (i > 4 && (until?.call() ?? true)) return;
  }
  fail('Timed out');
}

void main() {
  late FakeGallery gallery;
  late FakeLibrary library;
  MediaItem? popped;
  final item = FakeGallery.photo('p', width: 200, height: 150, title: 'IMG_1.jpg');

  Future<void> open(WidgetTester t, {Size size = const Size(360, 740), double text = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    popped = null;
    gallery = FakeGallery(items: [item]);
    library = FakeLibrary();
    await t.pumpWidget(ProviderScope(
      overrides: [galleryRepositoryProvider.overrideWithValue(gallery), libraryStoreProvider.overrideWithValue(library)],
      child: MaterialApp(theme: buildTheme(Brightness.light), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: w!),
        home: Builder(builder: (c) => TextButton(child: const Text('open'), onPressed: () async =>
            popped = await Navigator.push(c, MaterialPageRoute<MediaItem>(builder: (_) => EditorScreen(item: item)))))),
    ));
    await t.tap(find.text('open'));
    await settle(t, () => find.byType(CropView).evaluate().isNotEmpty);
  }

  EditRecipe recipe(WidgetTester t) => t.widget<CropView>(find.byType(CropView)).recipe;
  EditRecipe shown(WidgetTester t) => [for (final p in t.widgetList<CustomPaint>(find.byType(CustomPaint))) if (p.painter case final EditPainter e) e.recipe].first;

  testWidgets('crops by dragging, turns, and undoes one step at a time', (t) async {
    await open(t);
    final box = t.getRect(find.descendant(of: find.byType(CropView), matching: find.byType(CustomPaint)).first);
    await t.dragFrom(box.topLeft + const Offset(4, 4), Offset(box.width * .3, box.height * .2), touchSlopY: 0, touchSlopX: 0);
    await t.pump();
    final crop = recipe(t).crop;
    expect(crop.left, closeTo(.3, .02));
    expect(crop.top, closeTo(.2, .02));
    expect(crop.right, 1);
    await t.tap(find.byTooltip('Turn a quarter clockwise'));
    await t.pump();
    expect(recipe(t).quarterTurns, 1);
    await t.tap(find.byTooltip('Undo'));
    await t.pump();
    expect(recipe(t), EditRecipe(crop: crop));
    await t.tap(find.byTooltip('Undo'));
    await t.pump();
    expect(recipe(t).isIdentity, isTrue);
    await t.tap(find.byTooltip('Redo'));
    await t.pump();
    expect(recipe(t).crop, crop);
  });

  testWidgets('a shape locks the crop, and tapping it again turns it on its side', (t) async {
    await open(t);
    double ratio() => recipe(t).crop.width * 200 / (recipe(t).crop.height * 150);
    await t.ensureVisible(find.text('4:5'));
    await t.tap(find.text('4:5'));
    await t.pump();
    expect(ratio(), closeTo(.8, .001));
    await t.tap(find.text('4:5'));
    await t.pump();
    expect(ratio(), closeTo(1.25, .001));
    expect(find.text('5:4'), findsOneWidget);
  });

  testWidgets('adjusts, filters, compares with the original, then saves a copy', (t) async {
    await open(t);
    await t.tap(find.text('Adjust'));
    await t.pumpAndSettle();
    await t.drag(find.byType(Slider), const Offset(80, 0));
    await t.pump();
    expect(shown(t).value(Adjustment.brightness), greaterThan(.1));
    await t.tap(find.text('Filters'));
    await t.pumpAndSettle();
    await t.tap(find.text('Saffron'));
    await t.pumpAndSettle();
    expect(shown(t).filter, PhotoFilter.saffron);
    final hold = await t.startGesture(t.getCenter(find.byKey(const ValueKey('compare'))));
    await t.pump();
    expect(shown(t).isIdentity, isTrue);
    await hold.up();
    await t.pump();
    expect(shown(t).filter, PhotoFilter.saffron);

    await t.tap(find.text('Save'));
    await settle(t, () => gallery.saved.isNotEmpty && find.text('Saved as a new photo').evaluate().isNotEmpty);
    expect(gallery.items.map((m) => m.title), containsAll(['IMG_1.jpg', 'IMG_1_edit.jpg']));
    expect(await library.creations(kind: CreationKind.edit), ['saved-1']);
    await t.tapAt(const Offset(180, 20)); // Dismiss the sheet.
    await t.pumpAndSettle();
    expect(popped?.id, 'saved-1');
    expect(find.byType(EditorScreen), findsNothing);
  });

  testWidgets('blur can keep a tapped spot sharp', (t) async {
    await open(t);
    await t.tap(find.text('Blur'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep a spot sharp'));
    await t.pumpAndSettle();
    final photo = t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is EditPainter));
    await t.tapAt(photo.topLeft + Offset(photo.width * .25, photo.height * .75));
    await t.pumpAndSettle();
    final r = shown(t);
    expect(r.blurMode, BlurMode.focus);
    expect(r.blur, greaterThan(0));
    expect(r.focus.dx, closeTo(.25, .01));
    expect(r.focus.dy, closeTo(.75, .01));
  });

  testWidgets('asks before discarding, and leaves freely when nothing changed', (t) async {
    await open(t);
    await t.tap(find.byTooltip('Mirror'));
    await t.pump();
    await t.tap(find.byTooltip('Close editor'));
    await t.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.byType(EditorScreen), findsOneWidget);
    await t.tap(find.byTooltip('Undo'));
    await t.pump();
    await t.tap(find.byTooltip('Close editor'));
    await t.pumpAndSettle();
    expect(find.byType(EditorScreen), findsNothing);
    expect(gallery.saved, isEmpty);
  });

  testWidgets('fits a small phone with large text on every tab, with full-size touch targets', (t) async {
    final semantics = t.ensureSemantics();
    await open(t, size: const Size(360, 600), text: 1.8);
    for (final tab in ['Adjust', 'Filters', 'Blur', 'Crop']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: tab);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    }
    semantics.dispose();
  });
}
