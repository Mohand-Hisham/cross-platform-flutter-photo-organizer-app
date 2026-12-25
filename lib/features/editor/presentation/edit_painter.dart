import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../domain/edit_recipe.dart';

/// Draws [recipe] applied to [image], filling [dest]. The steps and constants mirror `PixelPipeline`,
/// so the preview is what gets saved.
void paintEdit(Canvas canvas, Rect dest, ui.Image image, EditRecipe recipe) {
  final r = recipe;
  final w = image.width.toDouble(), h = image.height.toDouble();
  final color = ui.ColorFilter.matrix(r.matrix);
  final sigma = r.sigma(dest.shortestSide);
  final blurred = r.blur > 0 && sigma >= .3;

  canvas.save();
  canvas.clipRect(dest);
  // Transparent areas are saved as white.
  canvas.drawRect(dest, Paint()..color = const Color(0xFFFFFFFF));
  if (blurred) {
    canvas.saveLayer(dest, Paint()
      ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp)
      ..colorFilter = color);
    _paintGeometry(canvas, dest, image, r, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
    if (r.blurMode == BlurMode.focus) {
      final center = dest.topLeft + Offset(r.focus.dx * dest.width, r.focus.dy * dest.height);
      final outer = EditRecipe.focusOuter * dest.shortestSide;
      canvas.saveLayer(dest, Paint());
      _paintGeometry(canvas, dest, image, r, Paint()..filterQuality = FilterQuality.medium..colorFilter = color);
      canvas.drawRect(dest, Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(center, outer, const [Color(0xFFFFFFFF), Color(0x00FFFFFF)], [EditRecipe.focusInner / EditRecipe.focusOuter, 1]));
      canvas.restore();
    }
  } else {
    _paintGeometry(canvas, dest, image, r, Paint()..filterQuality = FilterQuality.medium..colorFilter = color, w: w, h: h);
  }

  final vignette = r.value(Adjustment.vignette);
  if (vignette > 0) {
    canvas.save();
    canvas.translate(dest.center.dx, dest.center.dy);
    canvas.scale(dest.width / 2 * math.sqrt2, dest.height / 2 * math.sqrt2);
    canvas.drawRect(const Rect.fromLTRB(-1, -1, 1, 1), Paint()
      ..shader = ui.Gradient.radial(Offset.zero, 1, [const Color(0x00000000), Color.fromRGBO(0, 0, 0, vignette * EditRecipe.vignetteDepth)], const [EditRecipe.vignetteStart, 1]));
    canvas.restore();
  }
  canvas.restore();
}

void _paintGeometry(Canvas canvas, Rect dest, ui.Image image, EditRecipe r, Paint paint, {double? w, double? h}) {
  final sw = w ?? image.width.toDouble(), sh = h ?? image.height.toDouble();
  final frame = r.frame(sw, sh);
  canvas.save();
  canvas.translate(dest.left, dest.top);
  canvas.scale(dest.width / (r.crop.width * frame.width), dest.height / (r.crop.height * frame.height));
  canvas.translate(-r.crop.left * frame.width, -r.crop.top * frame.height);
  if (r.straighten != 0) {
    final k = EditRecipe.coverScale(frame, r.straighten);
    canvas.translate(frame.width / 2, frame.height / 2);
    canvas.rotate(r.straighten * math.pi / 180);
    canvas.scale(k);
    canvas.translate(-frame.width / 2, -frame.height / 2);
  }
  if (r.flipped) {
    canvas.translate(frame.width, 0);
    canvas.scale(-1, 1);
  }
  switch (r.quarterTurns) {
    case 1:
      canvas.translate(sh, 0);
    case 2:
      canvas.translate(sw, sh);
    case 3:
      canvas.translate(0, sw);
  }
  canvas.rotate(r.quarterTurns * math.pi / 2);
  canvas.drawImage(image, Offset.zero, paint);
  canvas.restore();
}

/// Size, in source pixels, of what the recipe produces.
Size outputSize(ui.Image image, EditRecipe r) {
  final f = r.frame(image.width.toDouble(), image.height.toDouble());
  return Size(math.max(1, f.width * r.crop.width), math.max(1, f.height * r.crop.height));
}

class EditPainter extends CustomPainter {
  const EditPainter(this.image, this.recipe);
  final ui.Image image;
  final EditRecipe recipe;
  @override
  void paint(Canvas canvas, Size size) => paintEdit(canvas, Offset.zero & size, image, recipe);
  @override
  bool shouldRepaint(EditPainter old) => old.image != image || old.recipe != recipe;
}
