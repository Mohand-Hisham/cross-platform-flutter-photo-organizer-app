import 'dart:math' as math;
import 'dart:typed_data';

import 'edit_recipe.dart';

/// Pixels in straight (non-premultiplied) RGBA order.
class PixelBuffer {
  const PixelBuffer(this.rgba, this.width, this.height);
  final Uint8List rgba;
  final int width, height;
}

/// Replays an [EditRecipe] at full resolution. Pure Dart, so it runs in a background isolate and in tests.
abstract final class PixelPipeline {
  static PixelBuffer render(PixelBuffer src, EditRecipe r) {
    final out = _geometry(src, r);
    if (r.blur > 0) _blur(out, r);
    _color(out, r.matrix);
    final v = r.value(Adjustment.vignette);
    if (v > 0) _vignette(out, v);
    return out;
  }

  static PixelBuffer _geometry(PixelBuffer src, EditRecipe r) {
    final sw = src.width, sh = src.height;
    final frame = r.frame(sw.toDouble(), sh.toDouble());
    final w = math.max(1, (r.crop.width * frame.width).round()), h = math.max(1, (r.crop.height * frame.height).round());
    final left = (r.crop.left * frame.width).round(), top = (r.crop.top * frame.height).round();
    // Work on whole pixels at a time; it is several times faster than byte by byte.
    final from = src.rgba.offsetInBytes % 4 == 0 ? src.rgba : Uint8List.fromList(src.rgba);
    final input = from.buffer.asUint32List(from.offsetInBytes, sw * sh);
    final bytes = Uint8List(w * h * 4);
    final output = bytes.buffer.asUint32List();

    if (r.straighten == 0) {
      for (var y = 0; y < h; y++) {
        final fy = y + top;
        for (var x = 0; x < w; x++) {
          var fx = x + left;
          if (r.flipped) fx = frame.width.toInt() - 1 - fx;
          final (sx, sy) = switch (r.quarterTurns) {
            0 => (fx, fy),
            1 => (fy, sh - 1 - fx),
            2 => (sw - 1 - fx, sh - 1 - fy),
            _ => (sw - 1 - fy, fx),
          };
          output[y * w + x] = input[sy.clamp(0, sh - 1) * sw + sx.clamp(0, sw - 1)];
        }
      }
      return PixelBuffer(bytes, w, h);
    }

    final a = r.straighten * math.pi / 180, k = 1 / EditRecipe.coverScale(frame, r.straighten);
    final c = math.cos(a) * k, s = math.sin(a) * k, cx = frame.width / 2, cy = frame.height / 2;
    for (var y = 0; y < h; y++) {
      final dy = y + top + .5 - cy;
      for (var x = 0; x < w; x++) {
        final dx = x + left + .5 - cx;
        var fx = dx * c + dy * s + cx;
        final fy = -dx * s + dy * c + cy;
        if (r.flipped) fx = frame.width - fx;
        final (sx, sy) = switch (r.quarterTurns) {
          0 => (fx, fy),
          1 => (fy, sh - fx),
          2 => (sw - fx, sh - fy),
          _ => (sw - fy, fx),
        };
        output[y * w + x] = _sample(input, sw, sh, sx - .5, sy - .5);
      }
    }
    return PixelBuffer(bytes, w, h);
  }

  static int _sample(Uint32List p, int w, int h, double x, double y) {
    final x0 = x.floor(), y0 = y.floor();
    final fx = ((x - x0) * 256).toInt(), fy = ((y - y0) * 256).toInt();
    final xa = x0.clamp(0, w - 1), xb = (x0 + 1).clamp(0, w - 1), ya = y0.clamp(0, h - 1) * w, yb = (y0 + 1).clamp(0, h - 1) * w;
    final a = p[ya + xa], b = p[ya + xb], c = p[yb + xa], d = p[yb + xb];
    final wa = (256 - fx) * (256 - fy), wb = fx * (256 - fy), wc = (256 - fx) * fy, wd = fx * fy;
    var out = 0;
    for (var shift = 0; shift < 32; shift += 8) {
      final v = (((a >> shift) & 255) * wa + ((b >> shift) & 255) * wb + ((c >> shift) & 255) * wc + ((d >> shift) & 255) * wd + 32768) >> 16;
      out |= v << shift;
    }
    return out;
  }

  /// Applies the matrix and flattens any transparency onto white, because the result is saved as JPEG.
  static void _color(PixelBuffer b, List<double> m) {
    final p = b.rgba;
    for (var i = 0; i < p.length; i += 4) {
      final r = p[i], g = p[i + 1], bl = p[i + 2], a = p[i + 3];
      var nr = m[0] * r + m[1] * g + m[2] * bl + m[4];
      var ng = m[5] * r + m[6] * g + m[7] * bl + m[9];
      var nb = m[10] * r + m[11] * g + m[12] * bl + m[14];
      nr = nr < 0 ? 0 : nr > 255 ? 255 : nr;
      ng = ng < 0 ? 0 : ng > 255 ? 255 : ng;
      nb = nb < 0 ? 0 : nb > 255 ? 255 : nb;
      if (a != 255) {
        final t = a / 255, white = 255 * (1 - t);
        nr = nr * t + white;
        ng = ng * t + white;
        nb = nb * t + white;
      }
      p[i] = (nr + .5).toInt();
      p[i + 1] = (ng + .5).toInt();
      p[i + 2] = (nb + .5).toInt();
      p[i + 3] = 255;
    }
  }

  static void _vignette(PixelBuffer b, double v) {
    final p = b.rgba, w = b.width, h = b.height;
    const start = EditRecipe.vignetteStart;
    final depth = v * EditRecipe.vignetteDepth;
    for (var y = 0, i = 0; y < h; y++) {
      final ny = (y + .5) / h * 2 - 1;
      for (var x = 0; x < w; x++, i += 4) {
        final nx = (x + .5) / w * 2 - 1;
        // An ellipse through the corners: r is 1 exactly at each corner.
        final r = math.sqrt((nx * nx + ny * ny) / 2);
        if (r <= start) continue;
        final k = 1 - depth * (r - start) / (1 - start);
        p[i] = (p[i] * k).round();
        p[i + 1] = (p[i + 1] * k).round();
        p[i + 2] = (p[i + 2] * k).round();
      }
    }
  }

  static void _blur(PixelBuffer b, EditRecipe r) {
    final short = math.min(b.width, b.height).toDouble();
    final sigma = r.sigma(short);
    if (sigma < .3) return;
    final sharp = r.blurMode == BlurMode.focus ? Uint8List.fromList(b.rgba) : null;
    final tmp = Uint8List(b.rgba.length);
    for (final radius in _boxes(sigma)) {
      _box(b.rgba, tmp, b.width, b.height, radius, 4, b.width * 4);
      _box(tmp, b.rgba, b.height, b.width, radius, b.width * 4, 4);
    }
    if (sharp == null) return;
    final p = b.rgba, cx = r.focus.dx * b.width, cy = r.focus.dy * b.height;
    for (var y = 0, i = 0; y < b.height; y++) {
      final dy = y + .5 - cy;
      for (var x = 0; x < b.width; x++, i += 4) {
        final dx = x + .5 - cx;
        final d = math.sqrt(dx * dx + dy * dy) / short;
        final t = ((d - EditRecipe.focusInner) / (EditRecipe.focusOuter - EditRecipe.focusInner)).clamp(0.0, 1.0);
        for (var c = 0; c < 4; c++) {
          p[i + c] = (sharp[i + c] + (p[i + c] - sharp[i + c]) * t).round();
        }
      }
    }
  }

  /// Three box blurs that together approximate a Gaussian of [sigma].
  static List<int> _boxes(double sigma) {
    final ideal = math.sqrt(12 * sigma * sigma / 3 + 1);
    var low = ideal.floor();
    if (low.isEven) low--;
    final m = ((12 * sigma * sigma - 3 * low * low - 12 * low - 9) / (-4 * low - 4)).round();
    return [for (var i = 0; i < 3; i++) ((i < m ? low : low + 2) - 1) ~/ 2];
  }

  /// One sliding-window pass along lines of [n] pixels spaced by [step]; lines are spaced by [stride].
  static void _box(Uint8List src, Uint8List dst, int n, int lines, int radius, int step, int stride) {
    if (radius <= 0) {
      dst.setAll(0, src);
      return;
    }
    final size = radius * 2 + 1, last = n - 1;
    for (var l = 0; l < lines; l++) {
      for (var c = 0; c < 4; c++) {
        final base = l * stride + c;
        final first = src[base], end = src[base + last * step];
        var sum = first * (radius + 1);
        for (var i = 1; i <= radius; i++) {
          sum += i <= last ? src[base + i * step] : end;
        }
        for (var i = 0; i < n; i++) {
          dst[base + i * step] = (sum + radius) ~/ size;
          final add = i + radius + 1, drop = i - radius;
          sum += (add <= last ? src[base + add * step] : end) - (drop >= 0 ? src[base + drop * step] : first);
        }
      }
    }
  }
}
