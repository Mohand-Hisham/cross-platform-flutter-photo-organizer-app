import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tessera/features/editor/presentation/crop_math.dart';

void main() {
  const full = Rect.fromLTRB(0, 0, 1, 1), mid = Rect.fromLTRB(.2, .2, .8, .8);
  void inside(Rect r) {
    expect(r.left, greaterThanOrEqualTo(-1e-9));
    expect(r.top, greaterThanOrEqualTo(-1e-9));
    expect(r.right, lessThanOrEqualTo(1 + 1e-9));
    expect(r.bottom, lessThanOrEqualTo(1 + 1e-9));
  }

  test('free handles move only their own sides and stop at the photo and the minimum', () {
    expect(CropMath.resize(full, -1, -1, const Offset(.1, .2)), const Rect.fromLTRB(.1, .2, 1, 1));
    expect(CropMath.resize(mid, 1, 0, const Offset(.1, .5)).right, closeTo(.9, 1e-9));
    expect(CropMath.resize(mid, 1, 0, const Offset(.1, .5)).bottom, .8);
    expect(CropMath.resize(mid, 1, 1, const Offset(5, 5)), const Rect.fromLTRB(.2, .2, 1, 1));
    expect(CropMath.resize(mid, -1, 0, const Offset(5, 0)).width, closeTo(CropMath.minSide, 1e-9));
  });

  test('locked shapes hold from every handle, stay inside, and pin the opposite corner', () {
    for (final ratio in [.5, 1.0, 1.7]) {
      final start = CropMath.fit(mid, ratio);
      expect(start.width / start.height, closeTo(ratio, 1e-9));
      inside(start);
      for (final hx in [-1, 0, 1]) {
        for (final hy in [-1, 0, 1]) {
          if (hx == 0 && hy == 0) continue;
          for (final d in const [Offset(.1, .05), Offset(-.3, .2), Offset(3, -3), Offset(-3, 3)]) {
            final r = CropMath.resize(start, hx, hy, d, ratio: ratio);
            expect(r.width / r.height, closeTo(ratio, 1e-6), reason: '$ratio $hx $hy $d');
            expect(r.width, greaterThan(0));
            inside(r);
            if (hx < 0) expect(r.right, closeTo(start.right, 1e-9));
            if (hx > 0) expect(r.left, closeTo(start.left, 1e-9));
            if (hy < 0) expect(r.bottom, closeTo(start.bottom, 1e-9));
          }
        }
      }
    }
  });

  test('moving keeps the size and stops at the edges', () {
    final r = CropMath.move(mid, const Offset(.9, -.1));
    expect(r.right, closeTo(1, 1e-9));
    expect(r.top, closeTo(.1, 1e-9));
    expect(r.size.width, closeTo(.6, 1e-9));
  });
}
