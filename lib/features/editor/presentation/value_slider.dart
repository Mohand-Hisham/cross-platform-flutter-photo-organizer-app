import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';

/// A labelled slider with its value and a reset. When [signed], the track fills from the middle.
class ValueSlider extends StatelessWidget {
  const ValueSlider({super.key, required this.label, required this.value, required this.onChanged, this.onDone, this.min = 0, this.max = 1, this.reset = 0, this.format});
  final String label;
  final double value, min, max, reset;
  final ValueChanged<double> onChanged;
  final VoidCallback? onDone;
  final String Function(double)? format;

  String _text(double v) {
    if (format != null) return format!(v);
    final n = (v * 100).round();
    return min < 0 && n > 0 ? '+$n' : '$n';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final changed = (value - reset).abs() > 1e-6;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.only(left: Space.page, right: Space.s),
        child: Row(children: [
          Expanded(child: Text(label, style: context.type.titleSmall)),
          ExcludeSemantics(child: Text(_text(value), style: context.type.titleSmall!.copyWith(color: changed ? p.cobalt : p.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
          IconButton(
            tooltip: 'Reset ${label.toLowerCase()}', iconSize: 20,
            onPressed: changed ? () { onChanged(reset); onDone?.call(); } : null,
            icon: const Icon(Icons.restart_alt_rounded)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s),
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(trackShape: min < 0 ? const _FromMiddle() : null),
          child: MergeSemantics(child: Semantics(label: label, child: Slider(
            value: value.clamp(min, max), min: min, max: max, semanticFormatterCallback: _text,
            // Settles on zero, which is otherwise hard to find by hand.
            onChanged: (v) => onChanged(min < 0 && v.abs() < (max - min) * .012 ? 0 : v),
            onChangeEnd: (_) => onDone?.call()))),
        ),
      ),
    ]);
  }
}

class _FromMiddle extends SliderTrackShape with BaseSliderTrackShape {
  const _FromMiddle();
  @override
  void paint(PaintingContext context, Offset offset, {required RenderBox parentBox, required SliderThemeData sliderTheme, required Animation<double> enableAnimation,
      required Offset thumbCenter, Offset? secondaryOffset, bool isEnabled = false, bool isDiscrete = false, required TextDirection textDirection}) {
    final t = getPreferredRect(parentBox: parentBox, offset: offset, sliderTheme: sliderTheme, isEnabled: isEnabled, isDiscrete: isDiscrete);
    final canvas = context.canvas;
    canvas.drawRRect(RRect.fromRectAndRadius(t, Radius.circular(t.height / 2)), Paint()..color = sliderTheme.inactiveTrackColor!);
    final active = Paint()..color = sliderTheme.activeTrackColor!;
    canvas.drawRect(Rect.fromPoints(Offset(t.center.dx, t.top), Offset(thumbCenter.dx, t.bottom)), active);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: t.center, width: 3, height: 12), const Radius.circular(2)), active);
  }
}
