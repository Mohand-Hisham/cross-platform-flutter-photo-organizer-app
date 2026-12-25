import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/util/format.dart';
import '../domain/media.dart';
import '../domain/timeline_layout.dart';
import 'media_tile.dart';
import 'selection.dart';

/// Dated grid used by the timeline, albums, search and the picker.
/// Long-press then drag selects a run; pinch changes density; the edge handle scrubs through dates.
class TimelineGrid extends StatefulWidget {
  const TimelineGrid({super.key, required this.items, required this.selection, required this.onOpen, this.density = TimelineDensity.mosaic,
      this.onDensity, this.onNearEnd, this.leading = const [], this.alwaysSelecting = false, this.heroScope, this.bottomInset = 24, this.controller});
  final List<MediaItem> items;
  final Selection selection;
  final void Function(int index) onOpen;
  final TimelineDensity density;
  final void Function(int step)? onDensity;
  final VoidCallback? onNearEnd;
  final List<Widget> leading;

  /// Picker mode: a tap selects even when nothing is selected yet.
  final bool alwaysSelecting;
  final String? heroScope;
  final double bottomInset;
  final ScrollController? controller;
  @override
  State<TimelineGrid> createState() => _TimelineGridState();
}

class _TimelineGridState extends State<TimelineGrid> {
  late final _scroll = widget.controller ?? ScrollController();
  final _gridKey = GlobalKey();
  final _pointers = <int, Offset>{};
  TimelineLayout? _layout;
  List<MediaItem>? _forItems;
  double? _pinchStart;
  int? _anchor;
  bool _anchorOn = true;
  Set<int> _swept = {};
  Timer? _hide, _edge;
  bool _scrubbing = false, _showHandle = false;

  bool get _selecting => widget.alwaysSelecting || widget.selection.active;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _hide?.cancel();
    _edge?.cancel();
    if (widget.controller == null) {
      _scroll.dispose();
    } else {
      _scroll.removeListener(_onScroll);
    }
    super.dispose();
  }

  void _onScroll() {
    final pos = _scroll.position;
    if (pos.extentAfter < pos.viewportDimension * 3) widget.onNearEnd?.call();
    if (pos.maxScrollExtent < pos.viewportDimension * 3) return;
    if (!_showHandle) setState(() => _showHandle = true);
    _hide?.cancel();
    if (!_scrubbing) _hide = Timer(const Duration(milliseconds: 1400), () => mounted ? setState(() => _showHandle = false) : null);
  }

  TimelineLayout _layoutFor(double width) {
    final l = _layout;
    if (l != null && l.width == width && identical(_forItems, widget.items) && _density == widget.density) return l;
    _forItems = widget.items;
    _density = widget.density;
    return _layout = TimelineLayout.build(items: widget.items, width: width, density: widget.density, gap: grout);
  }

  TimelineDensity? _density;

  int? _itemAt(Offset global) {
    // The render object is the sliver itself, so convert through its first box ancestor and the scroll offset.
    final box = context.findRenderObject()! as RenderBox;
    final sliver = _gridKey.currentContext?.findRenderObject();
    if (sliver is! RenderSliver || sliver.geometry == null) return null;
    final local = box.globalToLocal(global);
    final top = MatrixUtils.transformPoint(sliver.getTransformTo(box), Offset.zero).dy;
    return _layout?.itemAt(local.dx, local.dy - top + _hiddenAbove(sliver));
  }

  /// How much of the grid has scrolled past the top of the viewport.
  double _hiddenAbove(RenderSliver sliver) {
    final viewport = RenderAbstractViewport.of(sliver);
    return (_scroll.offset - viewport.getOffsetToReveal(sliver, 0).offset).clamp(0, double.infinity);
  }

  void _longPressStart(LongPressStartDetails d) {
    final i = _itemAt(d.globalPosition);
    if (i == null) return;
    unawaited(HapticFeedback.selectionClick());
    _anchor = i;
    _anchorOn = !widget.selection.contains(widget.items[i].id);
    _swept = {i};
    widget.selection.setAll([widget.items[i]], _anchorOn);
  }

  void _longPressMove(LongPressMoveUpdateDetails d) {
    _sweepTo(d.globalPosition);
    // Keep scrolling while the finger rests near the top or bottom edge.
    final box = context.findRenderObject()! as RenderBox;
    final y = box.globalToLocal(d.globalPosition).dy;
    final speed = y < 90 ? -(90 - y) / 6 : y > box.size.height - 110 ? (y - box.size.height + 110) / 6 : 0.0;
    _edge?.cancel();
    if (speed != 0) {
      _edge = Timer.periodic(const Duration(milliseconds: 16), (_) {
        if (!_scroll.hasClients) return;
        _scroll.jumpTo((_scroll.offset + speed).clamp(0, _scroll.position.maxScrollExtent));
        _sweepTo(d.globalPosition);
      });
    }
  }

  void _sweepTo(Offset global) {
    final a = _anchor, i = _itemAt(global);
    if (a == null || i == null) return;
    final now = {for (var k = a < i ? a : i; k <= (a < i ? i : a); k++) k};
    if (now.length == _swept.length && now.containsAll(_swept)) return;
    widget.selection.setAll(_swept.difference(now).map((k) => widget.items[k]), !_anchorOn);
    widget.selection.setAll(now.difference(_swept).map((k) => widget.items[k]), _anchorOn);
    _swept = now;
  }

  void _longPressEnd() {
    _edge?.cancel();
    _anchor = null;
  }

  void _pinch(PointerEvent e) {
    if (widget.onDensity == null || !_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    if (_pointers.length != 2) return;
    final d = (_pointers.values.first - _pointers.values.last).distance;
    final start = _pinchStart ??= d;
    if (d / start > 1.35 || d / start < .72) {
      widget.onDensity!(d > start ? -1 : 1);
      unawaited(HapticFeedback.selectionClick());
      _pinchStart = d;
    }
  }

  void _lift(PointerEvent e) {
    _pointers.remove(e.pointer);
    _pinchStart = null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final layout = _layoutFor(box.maxWidth);
    return Stack(children: [
      Listener(
        onPointerDown: (e) => _pointers[e.pointer] = e.position,
        onPointerMove: _pinch, onPointerUp: _lift, onPointerCancel: _lift,
        child: GestureDetector(
          onLongPressStart: _longPressStart, onLongPressMoveUpdate: _longPressMove,
          onLongPressEnd: (_) => _longPressEnd(), onLongPressCancel: _longPressEnd,
          child: ListenableBuilder(
            listenable: widget.selection,
            builder: (context, _) => CustomScrollView(
              controller: _scroll, physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                ...widget.leading,
                SliverVariedExtentList(
                  key: _gridKey,
                  itemExtentBuilder: (i, _) => i < layout.rows.length ? layout.rows[i].extent : null,
                  delegate: SliverChildBuilderDelegate((c, i) => _row(c, layout, layout.rows[i]), childCount: layout.rows.length, addAutomaticKeepAlives: false),
                ),
                SliverToBoxAdapter(child: SizedBox(height: widget.bottomInset)),
              ],
            ),
          ),
        ),
      ),
      _scrubber(layout),
    ]);
  });

  Widget _row(BuildContext context, TimelineLayout layout, TimelineRow r) {
    if (r.kind == RowKind.header) {
      final run = widget.items.sublist(r.first, r.first + r.count);
      final all = _selecting && run.every((m) => widget.selection.contains(m.id));
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, 14, Space.s, 6),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(
              widget.density == TimelineDensity.months ? formatMonth(r.date) : formatDay(r.date),
              style: context.type.titleLarge!.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis))),
          if (_selecting && widget.selection.max == null)
            IconButton(
              tooltip: all ? 'Deselect this day' : 'Select this day', visualDensity: VisualDensity.compact, padding: EdgeInsets.zero,
              onPressed: () => widget.selection.setAll(run, !all),
              icon: Icon(all ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: all ? context.palette.cobalt : context.palette.muted)),
        ]),
      );
    }
    return Stack(children: [
      for (final f in layout.frames(r))
        Positioned(left: f.left, top: f.top, width: f.width, height: f.height, child: _tile(context, f)),
    ]);
  }

  Widget _tile(BuildContext context, TileFrame f) {
    final m = widget.items[f.index];
    return MediaTile(
      key: ValueKey(m.id), item: m, large: f.width > 180, selecting: _selecting, selectionIndex: _selecting ? widget.selection.positionOf(m.id) : null,
      heroTag: widget.heroScope == null ? null : '${widget.heroScope}/${m.id}',
      onTap: () {
        if (!_selecting) return widget.onOpen(f.index);
        if (!widget.selection.toggle(m)) unawaited(HapticFeedback.heavyImpact());
      },
    );
  }

  Widget _scrubber(TimelineLayout layout) => Positioned(
    right: 0, top: 8, bottom: widget.bottomInset + 8, width: 180,
    child: IgnorePointer(
      ignoring: !_showHandle,
      child: AnimatedOpacity(
        opacity: _showHandle ? 1 : 0, duration: Motion.normal,
        child: LayoutBuilder(builder: (context, c) => AnimatedBuilder(animation: _scroll, builder: (context, _) {
          if (!_scroll.hasClients || !_scroll.position.hasContentDimensions) return const SizedBox.shrink();
          const h = 48.0;
          final pos = _scroll.position, track = c.maxHeight - h;
          final t = pos.maxScrollExtent <= 0 ? 0.0 : (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
          final date = layout.dateAt(pos.pixels);
          final p = context.palette;
          return Stack(children: [
            Positioned(
              right: 0, top: track * t, height: h,
              child: Row(children: [
                if (_scrubbing && date != null)
                  Container(
                    margin: const EdgeInsets.only(right: 10), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(12)),
                    child: Text(formatMonth(date), style: context.type.labelLarge!.copyWith(color: p.ground))),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) {
                    _hide?.cancel();
                    widget.onNearEnd?.call();
                    setState(() => _scrubbing = true);
                  },
                  onVerticalDragUpdate: (d) => track <= 0 ? null : _scroll.jumpTo((pos.pixels + d.delta.dy / track * pos.maxScrollExtent).clamp(0, pos.maxScrollExtent)),
                  onVerticalDragEnd: (_) {
                    setState(() => _scrubbing = false);
                    _onScroll();
                  },
                  child: Container(
                    width: 28, height: h, margin: const EdgeInsets.only(left: 14),
                    decoration: BoxDecoration(color: p.surface, borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)), border: Border.all(color: p.line)),
                    child: Icon(Icons.unfold_more_rounded, size: 18, color: p.muted)),
                ),
              ]),
            ),
          ]);
        })),
      ),
    ),
  );
}
