import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tessera/features/albums/domain/library_store.dart';
import 'package:tessera/features/collage/data/collage_exporter.dart';
import 'package:tessera/features/collage/domain/collage.dart';
import 'package:tessera/features/collage/presentation/collage_painter.dart';
import 'package:tessera/features/gallery/domain/media.dart';

import '../support/fake_gallery.dart';
import '../support/fake_library.dart';

void main() {
  final items = {for (final id in ['a', 'b', 'c']) id: FakeGallery.photo(id, width: 400, height: 300)};
  final base = Collage.of(['a', 'b', 'c']);
  final gallery = FakeGallery(items: items.values.toList());

  Future<int Function(double, double)> pixels(ui.Image i) async {
    final d = (await i.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return (double x, double y) => d.getUint32(((y * i.height).floor() * i.width + (x * i.width).floor()) * 4) >> 8;
  }

  test('draws the background in the gaps and a photo in every cell', () async {
    const size = ui.Size(600, 600);
    final c = base.copyWith(spacing: 1, border: 1, corners: 0, background: const SolidBackground(ui.Color(0xFF2342D0)));
    final at = await pixels(await CollageExporter(gallery, FakeLibrary()).render(c, items, size: size));
    expect(at(.01, .01), 0x2342D0);
    final f = c.frames(size);
    expect(at((f[0].right + f[1].left) / 1200, .3), 0x2342D0);
    expect({for (final r in f) at(r.center.dx / 600, r.center.dy / 600)}.length, 3);
    expect([for (final r in f) at(r.center.dx / 600, r.center.dy / 600)], everyElement(isNot(0x2342D0)));
  });

  test('looks the same at preview and export size', () async {
    final c = base.copyWith(background: const PhotoBackground(), aspect: CollageAspect.portrait, corners: .5).withCell(0, const CellContent('a', zoom: 2, pan: ui.Offset(.6, -.4)));
    final e = CollageExporter(gallery, FakeLibrary());
    final small = await pixels(await e.render(c, items, size: const ui.Size(240, 300))), large = await pixels(await e.render(c, items, size: const ui.Size(960, 1200)));
    var close = 0;
    const n = 20;
    for (var x = 0; x < n; x++) {
      for (var y = 0; y < n; y++) {
        final a = small((x + .5) / n, (y + .5) / n), b = large((x + .5) / n, (y + .5) / n);
        if ([16, 8, 0].every((s) => (((a >> s) & 255) - ((b >> s) & 255)).abs() < 12)) close++;
      }
    }
    expect(close / (n * n), greaterThan(.95)); // The rest sit on edges.
  });

  test('loads photos only as large as their cells need, and more when zoomed', () {
    final big = {for (final id in ['a', 'b', 'c']) id: FakeGallery.photo(id, width: 8000, height: 6000)};
    final plain = CollageExporter.sizesNeeded(base, big, const ui.Size(1000, 1000));
    final zoomed = CollageExporter.sizesNeeded(base.withCell(1, const CellContent('b', zoom: 2)), big, const ui.Size(1000, 1000));
    expect(plain['a'], inInclusiveRange(800, 1400));
    expect(zoomed['b']!, closeTo(plain['b']! * 2, 2));
  });

  test('saves a full-size JPEG and remembers it as a creation', () async {
    final library = FakeLibrary();
    final MediaItem saved = await CollageExporter(gallery, library).save(base, items, size: const ui.Size(800, 800));
    final jpg = img.decodeJpg(gallery.saved[saved.id]!)!;
    expect((jpg.width, jpg.height), (800, 800));
    expect(await library.creations(kind: CreationKind.collage), [saved.id]);
    for (final a in CollageAspect.values) {
      expect(a.exportSize.longestSide, 4096);
    }
  });

  test('keeps a repaint cheap by comparing collages, not redrawing blindly', () {
    expect(CollagePainter(base, const {}, 1).shouldRepaint(CollagePainter(Collage.of(['a', 'b', 'c']), const {}, 1)), isFalse);
    expect(CollagePainter(base, const {}, 2).shouldRepaint(CollagePainter(base, const {}, 1)), isTrue);
  });
}
