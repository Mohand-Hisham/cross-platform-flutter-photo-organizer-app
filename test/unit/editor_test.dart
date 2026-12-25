import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tessera/features/editor/domain/color_matrix.dart';
import 'package:tessera/features/editor/domain/edit_recipe.dart';
import 'package:tessera/features/editor/domain/pixel_pipeline.dart';

/// Each pixel's red channel holds its index, so moves are easy to trace.
PixelBuffer indexed(int w, int h) {
  final p = Uint8List(w * h * 4);
  for (var i = 0; i < w * h; i++) {
    p.setAll(i * 4, [i, 100, 50, 255]);
  }
  return PixelBuffer(p, w, h);
}

List<int> reds(PixelBuffer b) => [for (var i = 0; i < b.rgba.length; i += 4) b.rgba[i]];
PixelBuffer flat(int w, int h, List<int> rgba) => PixelBuffer(Uint8List.fromList([for (var i = 0; i < w * h; i++) ...rgba]), w, h);

void main() {
  test('an untouched recipe returns identical pixels', () {
    final src = indexed(5, 4);
    expect(PixelPipeline.render(src, const EditRecipe()).rgba, src.rgba);
    expect(const EditRecipe().adjust(Adjustment.fade, .3).adjust(Adjustment.fade, 0).isIdentity, isTrue);
  });

  test('turning is clockwise and four turns come back round', () {
    final src = indexed(3, 2); // 0 1 2 / 3 4 5
    final once = PixelPipeline.render(src, const EditRecipe().turn());
    expect((once.width, once.height), (2, 3));
    expect(reds(once), [3, 0, 4, 1, 5, 2]);
    expect(const EditRecipe().turn().turn().turn().turn().isIdentity, isTrue);
    expect(reds(PixelPipeline.render(src, const EditRecipe().turn().turn())), [5, 4, 3, 2, 1, 0]);
    expect(reds(PixelPipeline.render(src, const EditRecipe().turn().turn().turn())), [2, 5, 1, 4, 0, 3]);
  });

  test('crop keeps the same pixels when the photo is turned or flipped afterwards', () {
    final src = indexed(4, 4);
    final cropped = const EditRecipe().copyWith(crop: const Rect.fromLTRB(0, 0, .5, .25)); // pixels 0 1
    expect(reds(PixelPipeline.render(src, cropped)), [0, 1]);
    expect(reds(PixelPipeline.render(src, cropped.turn())), [0, 1]);
    expect(reds(PixelPipeline.render(src, cropped.flip())), [1, 0]);
  });

  test('straightening never exposes empty corners', () {
    final src = flat(60, 40, [200, 10, 10, 255]);
    for (final deg in [-45.0, -12.0, 3.0, 30.0]) {
      final out = PixelPipeline.render(src, EditRecipe(straighten: deg));
      expect((out.width, out.height), (60, 40));
      expect(reds(out).toSet(), {200});
      // The inverse-mapped corners must land inside the source.
      expect(EditRecipe.coverScale(const Size(60, 40), deg), greaterThan(1));
    }
  });

  test('colour controls push in the direction their names say', () {
    List<int> px(EditRecipe r, [List<int> c = const [120, 100, 80, 255]]) => PixelPipeline.render(flat(1, 1, c), r).rgba;
    expect(px(const EditRecipe().adjust(Adjustment.brightness, .5))[0], greaterThan(120));
    expect(px(const EditRecipe().adjust(Adjustment.exposure, -.5))[0], lessThan(120));
    final warm = px(const EditRecipe().adjust(Adjustment.temperature, 1));
    expect(warm[0], greaterThan(120));
    expect(warm[2], lessThan(80));
    final grey = px(const EditRecipe().adjust(Adjustment.saturation, -1));
    expect((grey[0] - grey[1]).abs() + (grey[1] - grey[2]).abs(), lessThanOrEqualTo(1));
    expect(px(const EditRecipe().adjust(Adjustment.contrast, 1), [128, 128, 128, 255])[0], closeTo(128, 1));
    expect(px(const EditRecipe(filter: PhotoFilter.ink, filterStrength: 0)), [120, 100, 80, 255]);
  });

  test('composing two matrices equals applying them one after the other', () {
    final a = Matrices.saturation(-.4), b = Matrices.contrast(-.3);
    final once = PixelPipeline.render(flat(1, 1, [90, 140, 60, 255]), const EditRecipe());
    double run(ColorMatrix m, int row, List<double> v) => m[row * 5] * v[0] + m[row * 5 + 1] * v[1] + m[row * 5 + 2] * v[2] + m[row * 5 + 4];
    final v = [for (var i = 0; i < 3; i++) once.rgba[i].toDouble()];
    final step = [for (var r = 0; r < 3; r++) run(a, r, v)];
    final joined = Matrices.compose(a, b);
    for (var r = 0; r < 3; r++) {
      expect(run(joined, r, v), closeTo(run(b, r, step), 1e-9));
    }
  });

  test('blur preserves overall brightness, spreads edges, and focus keeps the centre sharp', () {
    final p = Uint8List(80 * 80 * 4);
    for (var i = 0; i < 80 * 80; i++) {
      final v = (i % 80) < 40 ? 0 : 200;
      p.setAll(i * 4, [v, v, v, 255]);
    }
    final src = PixelBuffer(p, 80, 80);
    final soft = reds(PixelPipeline.render(src, const EditRecipe(blur: 1)));
    expect(soft.reduce((a, b) => a + b) / soft.length, closeTo(100, 2));
    expect(soft[40 * 80 + 40], inExclusiveRange(60, 140));
    final focus = reds(PixelPipeline.render(src, const EditRecipe(blur: 1, blurMode: BlurMode.focus)));
    expect(focus[40 * 80 + 39], 0);
    expect(focus[40 * 80 + 40], 200);
    expect(focus[40], inExclusiveRange(30, 170));
  });

  test('vignette darkens corners only, and transparency is flattened onto white', () {
    final out = reds(PixelPipeline.render(flat(21, 21, [200, 200, 200, 255]), const EditRecipe().adjust(Adjustment.vignette, 1)));
    expect(out[10 * 21 + 10], 200);
    expect(out[0], lessThan(70));
    expect(PixelPipeline.render(flat(1, 1, [0, 0, 0, 0]), const EditRecipe()).rgba, [255, 255, 255, 255]);
  });
}
