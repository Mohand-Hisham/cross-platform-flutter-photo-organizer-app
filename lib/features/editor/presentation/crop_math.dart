import 'dart:math' as math;
import 'dart:ui';

/// Crop-frame arithmetic, all in fractions of the full frame.
abstract final class CropMath {
  static const minSide = .08;

  /// Drags the handle at ([hx], [hy]), each −1, 0 or 1, by [delta]. With a [ratio] (normalised
  /// width ÷ height) the shape is kept and the opposite side or corner stays put.
  static Rect resize(Rect r, int hx, int hy, Offset delta, {double? ratio}) {
    if (ratio == null) {
      return Rect.fromLTRB(
        hx < 0 ? (r.left + delta.dx).clamp(0.0, r.right - minSide) : r.left,
        hy < 0 ? (r.top + delta.dy).clamp(0.0, r.bottom - minSide) : r.top,
        hx > 0 ? (r.right + delta.dx).clamp(r.left + minSide, 1.0) : r.right,
        hy > 0 ? (r.bottom + delta.dy).clamp(r.top + minSide, 1.0) : r.bottom,
      );
    }
    double room(int h, double from, double to) => switch (h) { < 0 => to, > 0 => 1 - from, _ => 2 * math.min((from + to) / 2, 1 - (from + to) / 2) };
    // On a corner, whichever direction the finger moved further decides the size.
    final byWidth = hx * delta.dx, byHeight = hy * delta.dy * ratio;
    final grow = hx == 0 ? byHeight : hy == 0 ? byWidth : byWidth.abs() > byHeight.abs() ? byWidth : byHeight;
    final most = math.min(room(hx, r.left, r.right), room(hy, r.top, r.bottom) * ratio);
    final least = math.min(most, math.max(minSide, minSide * ratio));
    final w = (r.width + grow).clamp(least, most), h = w / ratio;
    double start(int handle, double from, double to, double size) => switch (handle) { < 0 => to - size, > 0 => from, _ => (from + to - size) / 2 };
    return Rect.fromLTWH(start(hx, r.left, r.right, w), start(hy, r.top, r.bottom, h), w, h);
  }

  static Rect move(Rect r, Offset delta) =>
      r.shift(Offset(delta.dx.clamp(-r.left, 1 - r.right), delta.dy.clamp(-r.top, 1 - r.bottom)));

  /// The largest frame of [ratio] that fits, as close as possible to where [r] was.
  static Rect fit(Rect r, double ratio) {
    final w = math.min(1.0, ratio), h = w / ratio;
    return Rect.fromLTWH((r.center.dx - w / 2).clamp(0.0, 1 - w), (r.center.dy - h / 2).clamp(0.0, math.max(0.0, 1 - h)), w, h);
  }
}
