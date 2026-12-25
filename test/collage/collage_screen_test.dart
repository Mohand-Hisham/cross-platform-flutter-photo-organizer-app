import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tessera/core/design/theme.dart';
import 'package:tessera/features/collage/domain/collage.dart';
import 'package:tessera/features/collage/presentation/collage_painter.dart';
import 'package:tessera/features/collage/presentation/collage_screen.dart';
import 'package:tessera/features/gallery/presentation/gallery_providers.dart';

import '../editor/editor_screen_test.dart' show settle;
import '../support/fake_gallery.dart';
import '../support/fake_library.dart';

void main() {
  Future<FakeGallery> open(WidgetTester t, {int photos = 3, Size size = const Size(360, 740), double text = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final gallery = FakeGallery(items: [for (var i = 0; i < photos; i++) FakeGallery.photo('$i', width: 200, height: 150)]);
    await t.pumpWidget(ProviderScope(
      overrides: [galleryRepositoryProvider.overrideWithValue(gallery), libraryStoreProvider.overrideWithValue(FakeLibrary())],
      child: MaterialApp(theme: buildTheme(Brightness.light), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: w!),
          home: CollageScreen(items: gallery.items)),
    ));
    await settle(t);
    return gallery;
  }

  CollagePainter painter(WidgetTester t) => [for (final p in t.widgetList<CustomPaint>(find.byType(CustomPaint))) if (p.painter case final CollagePainter c) c].first;
  Collage collage(WidgetTester t) => painter(t).collage;
  List<String> order(WidgetTester t) => [for (final c in collage(t).cells) c.mediaId];
  Offset center(WidgetTester t, int cell) => t.getCenter(find.bySemanticsLabel('Photo ${cell + 1} of ${collage(t).cells.length}'));

  testWidgets('loads every photo and changes layout, shape and background', (t) async {
    final s = t.ensureSemantics();
    await open(t);
    expect(painter(t).images.length, 3);
    await t.tap(find.bySemanticsLabel('Layout 3'));
    await t.pumpAndSettle();
    expect(collage(t).layout.id, '3-2');
    await t.tap(find.text('Shape'));
    await t.pumpAndSettle();
    await t.tap(find.text('4:5'));
    await t.pumpAndSettle();
    expect(collage(t).aspect, CollageAspect.portrait);
    await t.tap(find.text('Background'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Ink background'));
    await t.pumpAndSettle();
    expect(collage(t).background, const SolidBackground(Color(0xFF121722)));
    await t.tap(find.text('Spacing'));
    await t.pumpAndSettle();
    await t.drag(find.byType(Slider).first, const Offset(100, 0));
    await t.pump();
    expect(collage(t).spacing, greaterThan(.25));
    s.dispose();
  });

  testWidgets('dragging frames a photo; selecting one can zoom, swap and remove it', (t) async {
    final s = t.ensureSemantics();
    await open(t);
    await t.dragFrom(center(t, 0), const Offset(-40, 0));
    await t.pumpAndSettle();
    expect(collage(t).cells[0].pan.dx, greaterThan(0));
    expect(collage(t).cells[0].pan.dy, 0);
    await t.tapAt(center(t, 0));
    await t.pumpAndSettle();
    await t.drag(find.byType(Slider), const Offset(60, 0));
    await t.pump();
    expect(collage(t).cells[0].zoom, greaterThan(1));
    await t.tap(find.text('Reset'));
    await t.pump();
    expect(collage(t).cells[0], CellContent(order(t)[0]));
    final before = order(t);
    await t.tap(find.text('Swap'));
    await t.pump();
    await t.tapAt(center(t, 2));
    await t.pumpAndSettle();
    expect(order(t), [before[2], before[1], before[0]]);
    await t.tap(find.text('Remove'));
    await t.pumpAndSettle();
    expect(order(t).length, 2);
    expect(collage(t).layout.count, 2);
    expect(painter(t).images.length, 2);
    s.dispose();
  });

  testWidgets('a long press picks a photo up and drops it on another', (t) async {
    final s = t.ensureSemantics();
    await open(t);
    final before = order(t);
    final g = await t.startGesture(center(t, 0));
    await t.pump(const Duration(milliseconds: 700));
    await g.moveTo(center(t, 1));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(order(t), [before[1], before[0], before[2]]);
    s.dispose();
  });

  testWidgets('pinching zooms the photo under the fingers', (t) async {
    final s = t.ensureSemantics();
    await open(t);
    final c = center(t, 0);
    final a = await t.startGesture(c - const Offset(20, 0), pointer: 1), b = await t.startGesture(c + const Offset(20, 0), pointer: 2);
    for (var i = 0; i < 6; i++) {
      await a.moveBy(const Offset(-8, 0));
      await b.moveBy(const Offset(8, 0));
      await t.pump();
    }
    await a.up();
    await b.up();
    await t.pumpAndSettle();
    expect(collage(t).cells[0].zoom, greaterThan(1.3));
    s.dispose();
  });

  testWidgets('fits a small phone with large text and nine photos', (t) async {
    final s = t.ensureSemantics();
    await open(t, photos: 9, size: const Size(360, 600), text: 1.8);
    for (final tab in ['Shape', 'Spacing', 'Background', 'Layout']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: tab);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    }
    await t.tapAt(center(t, 4));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    s.dispose();
  });
}
