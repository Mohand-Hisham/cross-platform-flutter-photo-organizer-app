import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';

/// Pinch and double-tap zoom that hands horizontal swipes back to the pager when not zoomed in.
class Zoomable extends StatefulWidget {
  const Zoomable({super.key, required this.child, required this.onZoomed, this.onTap});
  final Widget child;
  final ValueChanged<bool> onZoomed;
  final VoidCallback? onTap;
  @override
  State<Zoomable> createState() => _ZoomableState();
}

class _ZoomableState extends State<Zoomable> with SingleTickerProviderStateMixin {
  final _t = TransformationController();
  late final _anim = AnimationController(vsync: this, duration: Motion.normal);
  Animation<Matrix4>? _tween;
  Offset _at = Offset.zero;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() => _t.value = _tween!.value);
    _t.addListener(() {
      final z = _t.value.getMaxScaleOnAxis() > 1.02;
      if (z != _zoomed) {
        setState(() => _zoomed = z);
        widget.onZoomed(z);
      }
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _t.dispose();
    super.dispose();
  }

  void _double() {
    const k = 2.5;
    final end = _zoomed ? Matrix4.identity() : (Matrix4.identity()..translateByDouble(-_at.dx * (k - 1), -_at.dy * (k - 1), 0, 1)..scaleByDouble(k, k, 1, 1));
    _tween = Matrix4Tween(begin: _t.value, end: end).animate(CurvedAnimation(parent: _anim, curve: Motion.curve));
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: widget.onTap, onDoubleTapDown: (d) => _at = d.localPosition, onDoubleTap: _double,
    child: InteractiveViewer(transformationController: _t, maxScale: 6, panEnabled: _zoomed, child: widget.child),
  );
}
