import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../domain/edit_recipe.dart';
import 'crop_math.dart';
import 'edit_painter.dart';

/// The whole turned and straightened photo with a draggable frame over it.
class CropView extends StatefulWidget {
  const CropView({super.key, required this.image, required this.recipe, required this.ratio, required this.onChanged, required this.onDone});
  final ui.Image image;
  final EditRecipe recipe;

  /// Locked width ÷ height in pixels, or null for a free shape.
  final double? ratio;
  final ValueChanged<Rect> onChanged;
  final VoidCallback onDone;
  @override
  State<CropView> createState() => _CropViewState();
}

class _CropViewState extends State<CropView> {
  static const _touch = 48.0;
  int _hx = 0, _hy = 0;
  bool _dragging = false;
  Rect _start = Rect.zero;
  Offset _moved = Offset.zero;

  void _down(Offset at, Size size) {
    final c = widget.recipe.crop;
    final r = Rect.fromLTRB(c.left * size.width, c.top * size.height, c.right * size.width, c.bottom * size.height);
    // Handles shrink with the frame, so there is always a middle left to move it by.
    int side(double v, double a, double b) {
      final reach = math.min(_touch / 2, (b - a) / 3);
      return (v - a).abs() <= reach || v < a ? -1 : (v - b).abs() <= reach || v > b ? 1 : 0;
    }

    _hx = side(at.dx, r.left, r.right);
    _hy = side(at.dy, r.top, r.bottom);
    _start = c;
    _moved = Offset.zero;
    setState(() => _dragging = true);
  }

  void _move(Offset delta, Size size, Size frame) {
    _moved += Offset(delta.dx / size.width, delta.dy / size.height);
    final ratio = widget.ratio == null ? null : widget.ratio! * frame.height / frame.width;
    widget.onChanged(_hx == 0 && _hy == 0 ? CropMath.move(_start, _moved) : CropMath.resize(_start, _hx, _hy, _moved, ratio: ratio));
  }

  void _end() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.recipe.frame(widget.image.width.toDouble(), widget.image.height.toDouble());
    final full = widget.recipe.copyWith(crop: const Rect.fromLTRB(0, 0, 1, 1), blur: 0).adjust(Adjustment.vignette, 0);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(child: AspectRatio(
        aspectRatio: frame.width / frame.height,
        child: LayoutBuilder(builder: (context, c) {
          final size = c.biggest;
          return Semantics(
            label: 'Crop frame. Drag the edges or corners to crop, or drag the middle to move it.',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => _down(d.localPosition, size), onPanUpdate: (d) => _move(d.delta, size, frame),
              onPanEnd: (_) => _end(), onPanCancel: () => setState(() => _dragging = false),
              child: CustomPaint(size: size, painter: EditPainter(widget.image, full), foregroundPainter: _FramePainter(widget.recipe.crop, _dragging, widget.recipe.straighten != 0)),
            ),
          );
        }),
      )),
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.crop, this.dragging, this.level);
  final Rect crop;
  final bool dragging, level;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTRB(crop.left * s.width, crop.top * s.height, crop.right * s.width, crop.bottom * s.height);
    canvas.drawPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & s), Path()..addRect(r)), Paint()..color = Color.fromRGBO(12, 15, 21, dragging ? .55 : .78));
    final line = Paint()..color = const Color(0x8CFFFFFF)..strokeWidth = 1;
    if (dragging || level) {
      for (var i = 1; i < 3; i++) {
        final x = r.left + r.width * i / 3, y = r.top + r.height * i / 3;
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), line);
        canvas.drawLine(Offset(r.left, y), Offset(r.right, y), line);
      }
    }
    const white = Color(0xFFFFFFFF);
    canvas.drawRect(r, Paint()..color = white..style = PaintingStyle.stroke..strokeWidth = 1.5);
    final thick = Paint()..color = white..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final n = math.min(20.0, r.shortestSide / 3);
    for (final (c, dx, dy) in [(r.topLeft, 1, 1), (r.topRight, -1, 1), (r.bottomLeft, 1, -1), (r.bottomRight, -1, -1)]) {
      canvas.drawPath(Path()..moveTo(c.dx + n * dx, c.dy)..lineTo(c.dx, c.dy)..lineTo(c.dx, c.dy + n * dy), thick);
    }
    final m = n / 2;
    canvas.drawLine(r.topCenter.translate(-m, 0), r.topCenter.translate(m, 0), thick);
    canvas.drawLine(r.bottomCenter.translate(-m, 0), r.bottomCenter.translate(m, 0), thick);
    canvas.drawLine(r.centerLeft.translate(0, -m), r.centerLeft.translate(0, m), thick);
    canvas.drawLine(r.centerRight.translate(0, -m), r.centerRight.translate(0, m), thick);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.crop != crop || old.dragging != dragging || old.level != level;
}
