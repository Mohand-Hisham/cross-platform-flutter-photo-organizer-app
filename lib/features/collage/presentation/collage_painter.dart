import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../domain/collage.dart';

/// Draws a collage at any size. The editor and the exporter both use this, so they can't disagree.
void paintCollage(Canvas canvas, Size size, Collage collage, Map<String, ui.Image> images) {
  final all = Offset.zero & size;
  canvas.save();
  canvas.clipRect(all);
  _background(canvas, all, collage, images);
  final frames = collage.frames(size), radius = Radius.circular(collage.cornerRadius(size));
  for (final (i, frame) in frames.indexed) {
    if (frame.width <= 0 || frame.height <= 0) continue;
    final cell = collage.cells[i], image = images[cell.mediaId];
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(frame, radius));
    if (image == null) {
      canvas.drawRect(frame, Paint()..color = const Color(0x22808A9E));
    } else {
      final source = cell.source(Size(image.width.toDouble(), image.height.toDouble()), frame.size);
      canvas.drawImageRect(image, source, frame, Paint()..filterQuality = FilterQuality.medium);
    }
    canvas.restore();
  }
  canvas.restore();
}

void _background(Canvas canvas, Rect all, Collage collage, Map<String, ui.Image> images) {
  switch (collage.background) {
    case SolidBackground(:final color):
      canvas.drawRect(all, Paint()..color = color);
    case GradientBackground(:final from, :final to):
      canvas.drawRect(all, Paint()..shader = ui.Gradient.linear(all.topLeft, all.bottomRight, [from, to]));
    case PhotoBackground():
      final image = images[collage.cells.first.mediaId];
      canvas.drawRect(all, Paint()..color = const Color(0xFF3A4152));
      if (image != null) {
        final sigma = all.shortestSide * .04;
        // Overscan hides the soft edge a blur leaves at the canvas border.
        final dest = all.inflate(sigma * 2);
        final cover = const CellContent('').source(Size(image.width.toDouble(), image.height.toDouble()), dest.size);
        canvas.saveLayer(all, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp));
        canvas.drawImageRect(image, cover, dest, Paint()..filterQuality = FilterQuality.medium);
        canvas.restore();
      }
      canvas.drawRect(all, Paint()..color = const Color(0x33000000));
  }
}

class CollagePainter extends CustomPainter {
  /// [version] changes whenever an image finishes loading.
  const CollagePainter(this.collage, this.images, this.version);
  final Collage collage;
  final Map<String, ui.Image> images;
  final int version;
  @override
  void paint(Canvas canvas, Size size) => paintCollage(canvas, size, collage, images);
  @override
  bool shouldRepaint(CollagePainter old) => old.collage != collage || old.version != version;
}

/// A miniature of a layout, for choosing between them.
class LayoutThumbPainter extends CustomPainter {
  const LayoutThumbPainter(this.layout, this.color);
  final CollageLayout layout;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final gap = math.max(1.5, size.shortestSide * .045);
    final area = (Offset.zero & size).inflate(gap / 2);
    for (final c in layout.cells) {
      final r = Rect.fromLTRB(area.left + c.left * area.width, area.top + c.top * area.height, area.left + c.right * area.width, area.top + c.bottom * area.height).deflate(gap / 2);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(LayoutThumbPainter old) => old.layout.id != layout.id || old.color != color;
}
