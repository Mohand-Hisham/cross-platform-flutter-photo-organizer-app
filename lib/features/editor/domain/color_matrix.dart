import 'dart:math' as math;

/// 4×5 colour matrices in the layout `ColorFilter.matrix` expects (offsets on a 0–255 scale).
/// The live preview hands these to the GPU and the exporter applies the same numbers on the CPU,
/// so what is saved is what was shown.
typedef ColorMatrix = List<double>;

abstract final class Matrices {
  static const ColorMatrix identity = [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

  /// The matrix that applies [first], then [then].
  static ColorMatrix compose(ColorMatrix first, ColorMatrix then) {
    final out = List<double>.filled(20, 0);
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 5; c++) {
        var v = c == 4 ? then[r * 5 + 4] : 0.0;
        for (var k = 0; k < 4; k++) {
          v += then[r * 5 + k] * first[k * 5 + c];
        }
        out[r * 5 + c] = v;
      }
    }
    return out;
  }

  static ColorMatrix chain(Iterable<ColorMatrix> steps) => steps.fold(identity, compose);

  static ColorMatrix lerp(ColorMatrix a, ColorMatrix b, double t) => [for (var i = 0; i < 20; i++) a[i] + (b[i] - a[i]) * t];

  static ColorMatrix scale(double r, double g, double b, [double offset = 0]) =>
      [r, 0, 0, 0, offset, 0, g, 0, 0, offset, 0, 0, b, 0, offset, 0, 0, 0, 1, 0];

  // Each control takes −1…1, with 0 meaning no change.
  static ColorMatrix brightness(double v) => scale(1, 1, 1, v * 72);
  static ColorMatrix exposure(double v) {
    final k = math.pow(2, v * 1.2).toDouble();
    return scale(k, k, k);
  }

  static ColorMatrix contrast(double v) {
    final k = v < 0 ? 1 + v * .7 : 1 + v * .9;
    return scale(k, k, k, 127.5 * (1 - k));
  }

  static ColorMatrix saturation(double v) {
    final s = v < 0 ? 1 + v : 1 + v * 1.2;
    const lr = .2126, lg = .7152, lb = .0722;
    final i = 1 - s;
    return [lr * i + s, lg * i, lb * i, 0, 0, lr * i, lg * i + s, lb * i, 0, 0, lr * i, lg * i, lb * i + s, 0, 0, 0, 0, 0, 1, 0];
  }

  /// Positive is warmer.
  static ColorMatrix temperature(double v) => scale(1 + v * .16, 1 + v * .02, 1 - v * .2);

  /// Positive leans magenta, negative leans green.
  static ColorMatrix tint(double v) => scale(1 + v * .06, 1 - v * .1, 1 + v * .06);

  /// 0…1. Lifts the blacks, like an old print.
  static ColorMatrix fade(double v) => scale(1 - v * .28, 1 - v * .28, 1 - v * .28, v * 52);
}

/// One-tap looks, named after glazes and stone.
enum PhotoFilter {
  none('Original'),
  porcelain('Porcelain'),
  saffron('Saffron'),
  cobalt('Cobalt'),
  terracotta('Terracotta'),
  celadon('Celadon'),
  linen('Linen'),
  dusk('Dusk'),
  slate('Slate'),
  ink('Ink');

  const PhotoFilter(this.label);
  final String label;

  ColorMatrix get matrix => switch (this) {
    none => Matrices.identity,
    porcelain => Matrices.chain([Matrices.brightness(.16), Matrices.contrast(-.12), Matrices.saturation(-.1), Matrices.temperature(-.12)]),
    saffron => Matrices.chain([Matrices.temperature(.55), Matrices.saturation(.16), Matrices.contrast(.08)]),
    cobalt => Matrices.chain([Matrices.temperature(-.5), Matrices.contrast(.14), Matrices.saturation(-.06)]),
    terracotta => Matrices.chain([Matrices.scale(1.1, .98, .86), Matrices.contrast(.12), Matrices.fade(.18)]),
    celadon => Matrices.chain([Matrices.tint(-.5), Matrices.saturation(-.22), Matrices.brightness(.06)]),
    linen => Matrices.chain([Matrices.saturation(-.32), Matrices.temperature(.2), Matrices.fade(.42)]),
    dusk => Matrices.chain([Matrices.tint(.6), Matrices.temperature(-.18), Matrices.contrast(.1), Matrices.fade(.14)]),
    slate => Matrices.chain([Matrices.saturation(-1), Matrices.contrast(.12)]),
    ink => Matrices.chain([Matrices.saturation(-1), Matrices.contrast(.5), Matrices.brightness(-.08)]),
  };
}
