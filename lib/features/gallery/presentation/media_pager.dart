import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/theme.dart';
import '../../../core/design/tokens.dart';

final _dark = buildTheme(Brightness.dark);

/// Dark surroundings for looking at and editing photos, whatever the app theme.
class DarkRoom extends StatelessWidget {
  const DarkRoom({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(data: _dark, child: AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.light, child: child));
}

/// Full-screen, swipeable viewer. Shared by device, cloud and received media, which supply the pages and actions.
class MediaPager extends StatefulWidget {
  const MediaPager({super.key, required this.count, required this.initial, required this.page, required this.top, required this.bottom, this.onIndex});
  final int count, initial;
  final Widget Function(BuildContext context, int index, bool current, ValueChanged<bool> onZoomed, VoidCallback onTap) page;
  final Widget Function(BuildContext context, int index) top, bottom;
  final ValueChanged<int>? onIndex;
  @override
  State<MediaPager> createState() => _MediaPagerState();
}

class _MediaPagerState extends State<MediaPager> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _zoomed = false, _chrome = true;
  double _drag = 0;

  @override
  void didUpdateWidget(MediaPager old) {
    super.didUpdateWidget(old);
    if (_index >= widget.count && widget.count > 0) _index = widget.count - 1;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = (1 - (_drag.abs() / 320)).clamp(0.0, 1.0);
    Widget bar(Widget child, Alignment a) => Align(
      alignment: a,
      child: IgnorePointer(ignoring: !_chrome, child: AnimatedOpacity(opacity: _chrome ? fade : 0, duration: Motion.quick, child: DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(
          begin: a == Alignment.topCenter ? Alignment.topCenter : Alignment.bottomCenter, end: a == Alignment.topCenter ? Alignment.bottomCenter : Alignment.topCenter,
          colors: const [Color(0xB3000000), Color(0x00000000)])),
        child: SafeArea(top: a == Alignment.topCenter, bottom: a != Alignment.topCenter, child: child))),
      ));
    return DarkRoom(child: Scaffold(
      backgroundColor: Colors.black.withValues(alpha: fade),
      body: Stack(children: [
        GestureDetector(
          onVerticalDragUpdate: _zoomed ? null : (d) => setState(() => _drag += d.delta.dy),
          onVerticalDragEnd: _zoomed ? null : (d) {
            if (_drag.abs() > 120 || (d.primaryVelocity ?? 0).abs() > 900) {
              Navigator.of(context).pop();
            } else {
              setState(() => _drag = 0);
            }
          },
          child: Transform.translate(
            offset: Offset(0, _drag),
            child: PageView.builder(
              controller: _pages, itemCount: widget.count,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
              onPageChanged: (i) {
                setState(() => _index = i);
                widget.onIndex?.call(i);
              },
              itemBuilder: (c, i) => widget.page(c, i, i == _index, (z) => setState(() => _zoomed = z), () => setState(() => _chrome = !_chrome)),
            ),
          ),
        ),
        Builder(builder: (c) => bar(widget.top(c, _index), Alignment.topCenter)),
        Builder(builder: (c) => bar(widget.bottom(c, _index), Alignment.bottomCenter)),
      ]),
    ));
  }
}

class PagerAction extends StatelessWidget {
  const PagerAction({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) => Expanded(child: InkResponse(
    onTap: onTap, radius: 40,
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: color ?? Colors.white), const SizedBox(height: 4),
      Text(label, style: context.type.labelSmall!.copyWith(color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
    ])),
  ));
}
