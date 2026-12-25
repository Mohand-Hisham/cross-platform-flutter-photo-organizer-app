import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import 'admin_models.dart';

/// Daily totals for one measure. One series, so the title names it and there is no legend.
/// Hover, tap or use the arrow keys to read a day.
class DayChart extends StatefulWidget {
  const DayChart({super.key, required this.title, required this.total, required this.days, required this.values, required this.format, this.bytes = false});
  final String title, total;
  final List<DateTime> days;
  final List<int> values;
  final String Function(num) format;
  final bool bytes;
  @override
  State<DayChart> createState() => _DayChartState();
}

class _DayChartState extends State<DayChart> {
  static const _axis = 58.0, _height = 132.0;
  int? _at;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _move(double x, double width) {
    final i = ((x - _axis) / ((width - _axis) / widget.values.length)).floor();
    setState(() => _at = x < _axis ? null : i.clamp(0, widget.values.length - 1));
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final step = switch (e.logicalKey) { LogicalKeyboardKey.arrowLeft => -1, LogicalKeyboardKey.arrowRight => 1, _ => 0 };
    if (step == 0) return KeyEventResult.ignored;
    setState(() => _at = ((_at ?? (step > 0 ? -1 : widget.values.length)) + step).clamp(0, widget.values.length - 1));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette, n = widget.values.length;
    // A step darker than the interface cobalt, so bars don't glare on the dark surface.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final top = niceMax(widget.values.fold(0, (a, b) => a > b ? a : b), bytes: widget.bytes);
    final peak = widget.values.indexed.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final short = DateFormat('d MMM');
    final small = context.type.labelSmall!;
    return Container(
      padding: const EdgeInsets.all(Space.l), decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.title, style: context.type.titleSmall!.copyWith(color: p.muted)),
        const SizedBox(height: 2),
        Text(widget.total, style: context.type.headlineSmall),
        const SizedBox(height: Space.l),
        Semantics(
          label: '${widget.title} per day. ${widget.total} in $n days. ${peak.$2 == 0 ? 'Nothing recorded.' : 'Highest: ${widget.format(peak.$2)} on ${short.format(widget.days[peak.$1])}.'}',
          value: _at == null ? null : '${short.format(widget.days[_at!])}: ${widget.format(widget.values[_at!])}',
          child: ExcludeSemantics(child: LayoutBuilder(builder: (context, c) {
            final band = (c.maxWidth - _axis) / n;
            return Focus(
              focusNode: _focus, onKeyEvent: _key, onFocusChange: (f) => setState(() => _at = f ? _at ?? n - 1 : null),
              child: MouseRegion(
                onHover: (e) => _move(e.localPosition.dx, c.maxWidth), onExit: (_) => setState(() => _at = _focus.hasFocus ? _at : null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque, onTapDown: (d) => _move(d.localPosition.dx, c.maxWidth),
                  child: SizedBox(height: _height + 24, width: c.maxWidth, child: Stack(clipBehavior: Clip.none, children: [
                    Positioned(left: 0, right: 0, top: 0, height: _height, child: CustomPaint(
                      painter: _Bars(widget.values, top, _axis, dark ? const Color(0xFF7C93F8) : p.cobalt, p.line, _at, [for (final t in [1.0, .5, 0.0]) widget.format(top * t)], small, Directionality.of(context)))),
                    for (final i in [0, n ~/ 2, n - 1])
                      Positioned(
                        top: _height + 7, width: 60, left: i == n - 1 ? c.maxWidth - 60 : i == 0 ? _axis : _axis + band * (i + .5) - 30,
                        child: Text(short.format(widget.days[i]), style: small, textAlign: i == 0 ? TextAlign.left : i == n - 1 ? TextAlign.right : TextAlign.center)),
                    if (_at != null)
                      Positioned(
                        top: -10, left: (_axis + band * (_at! + .5) - 60).clamp(0, c.maxWidth - 120), width: 120,
                        child: IgnorePointer(child: Center(child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(10)),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(widget.format(widget.values[_at!]), style: context.type.labelLarge!.copyWith(color: p.ground)),
                            Text(short.format(widget.days[_at!]), style: small.copyWith(color: p.ground)),
                          ]))))),
                  ])),
                ),
              ),
            );
          })),
        ),
      ]),
    );
  }
}

class _Bars extends CustomPainter {
  _Bars(this.values, this.max, this.axis, this.color, this.line, this.at, this.ticks, this.style, this.direction);
  final List<int> values;
  final double max, axis;
  final Color color, line;
  final int? at;
  final List<String> ticks;
  final TextStyle style;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = line..strokeWidth = 1;
    for (final (i, t) in ticks.indexed) {
      final y = (size.height - .5) * i / 2 + .5;
      canvas.drawLine(Offset(axis, y), Offset(size.width, y), grid);
      final text = TextPainter(text: TextSpan(text: t, style: style), textDirection: direction)..layout(maxWidth: axis);
      text.paint(canvas, Offset(axis - 8 - text.width, y - text.height / 2));
    }
    final band = (size.width - axis) / values.length;
    final w = (band - 2).clamp(2.0, 18.0);
    for (final (i, v) in values.indexed) {
      if (v <= 0) continue;
      final h = (size.height * v / max).clamp(2.0, size.height), x = axis + band * i + (band - w) / 2;
      final r = Radius.circular(h < 4 || w < 8 ? 2 : 4);
      canvas.drawRRect(RRect.fromLTRBAndCorners(x, size.height - h, x + w, size.height, topLeft: r, topRight: r),
          Paint()..color = at == null || at == i ? color : color.withValues(alpha: .38));
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.values != values || old.at != at || old.color != color;
}
