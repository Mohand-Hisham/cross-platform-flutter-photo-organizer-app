import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tessera/features/collage/domain/collage.dart';

void main() {
  test('every template fills the canvas exactly, without overlaps', () {
    for (var n = CollageLayout.minPhotos; n <= CollageLayout.maxPhotos; n++) {
      final layouts = CollageLayout.forCount(n);
      expect(layouts.length, greaterThanOrEqualTo(4), reason: '$n photos');
      expect({for (final l in layouts) l.id}.length, layouts.length);
      for (final l in layouts) {
        expect(l.count, n, reason: l.id);
        expect(l.cells.fold(0.0, (a, r) => a + r.width * r.height), closeTo(1, 1e-9), reason: l.id);
        for (var i = 0; i < n; i++) {
          for (var j = i + 1; j < n; j++) {
            final o = l.cells[i].intersect(l.cells[j]);
            expect(o.width > 1e-9 && o.height > 1e-9, isFalse, reason: '${l.id}: $i overlaps $j');
          }
        }
      }
    }
  });

  test('spacing and border are even, and scale with the canvas', () {
    final c = Collage.of(['a', 'b']).copyWith(spacing: 1, border: 1);
    final f = c.frames(const Size(1000, 1000));
    expect(f[0].left, closeTo(80, .01));
    expect(1000 - f[1].right, closeTo(80, .01));
    expect(f[1].left - f[0].right, closeTo(50, .01));
    final big = c.frames(const Size(4000, 4000));
    expect(big[0].left, closeTo(f[0].left * 4, .01));
    expect(big[1].width, closeTo(f[1].width * 4, .01));
  });

  test('a photo always covers its cell and dragging follows the finger up to the edge', () {
    const image = Size(4000, 3000), cell = Size(300, 300);
    const c = CellContent('a');
    expect(c.source(image, cell), const Rect.fromLTWH(500, 0, 3000, 3000));
    final right = c.drag(const Offset(20, 40), image, cell); // 10 source px per screen px
    expect(right.source(image, cell).left, closeTo(300, .01));
    expect(right.source(image, cell).top, 0); // No room to move vertically.
    final far = c.drag(const Offset(9999, 0), image, cell);
    expect(far.source(image, cell).left, 0);
    final zoomed = c.copyWith(zoom: 3, pan: const Offset(1, 1)).source(image, cell);
    expect(zoomed.right, closeTo(4000, .01));
    expect(zoomed.bottom, closeTo(3000, .01));
  });

  test('changing photos keeps framing for the ones that stay', () {
    final c = Collage.of(['a', 'b', 'c']).withCell(1, const CellContent('b', zoom: 2));
    final less = c.withPhotos(['a', 'b']);
    expect(less.layout.count, 2);
    expect(less.cells[1].zoom, 2);
    final swapped = c.swap(0, 2);
    expect([for (final x in swapped.cells) x.mediaId], ['c', 'b', 'a']);
  });
}
