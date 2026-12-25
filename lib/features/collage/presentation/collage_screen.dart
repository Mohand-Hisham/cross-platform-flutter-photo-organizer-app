import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/failure.dart';
import '../../create/saved_sheet.dart';
import '../../editor/data/image_codec.dart';
import '../../editor/presentation/editor_screen.dart' show ToolTabs;
import '../../editor/presentation/value_slider.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_picker.dart';
import '../data/collage_exporter.dart';
import '../domain/collage.dart';
import 'collage_painter.dart';

const _solids = [
  ('White', Color(0xFFFFFFFF)), ('Porcelain', Color(0xFFF1EEE6)), ('Ink', Color(0xFF121722)), ('Cobalt', Color(0xFF2342D0)), ('Saffron', Color(0xFFF2B636)),
  ('Terracotta', Color(0xFFC4593B)), ('Celadon', Color(0xFFA9C8B4)), ('Rose', Color(0xFFE9BDBE)),
];
const _gradients = [
  ('Dawn', Color(0xFFF7C46C), Color(0xFFD96A5B)), ('Lagoon', Color(0xFF2342D0), Color(0xFF52B7C4)),
  ('Olive grove', Color(0xFFDDE3B0), Color(0xFF5E7F56)), ('Night', Color(0xFF1B2460), Color(0xFF0C0F15)),
];

/// Arranges two to nine photos. Pops with the newly saved item.
class CollageScreen extends ConsumerStatefulWidget {
  const CollageScreen({super.key, required this.items});
  final List<MediaItem> items;
  @override
  ConsumerState<CollageScreen> createState() => _CollageScreenState();
}

class _CollageScreenState extends ConsumerState<CollageScreen> {
  late var _items = {for (final m in widget.items) m.id: m};
  late var _collage = Collage.of([for (final m in widget.items) m.id]);
  late final _original = _collage;
  final _images = <String, ui.Image>{};
  final _loading = <String>{};
  int _version = 0, _tab = 0;
  int? _selected, _over;
  bool _swapping = false, _saving = false;
  CellContent? _gesture;

  @override
  void initState() {
    super.initState();
    _loadImages();
  }

  @override
  void dispose() {
    for (final i in _images.values) {
      i.dispose();
    }
    super.dispose();
  }

  void _loadImages() {
    final used = {for (final c in _collage.cells) c.mediaId};
    for (final id in _images.keys.where((k) => !used.contains(k)).toList()) {
      final old = _images.remove(id)!;
      // The painter may still be using it for the current frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    for (final id in used) {
      if (!_images.containsKey(id) && _loading.add(id)) unawaited(_loadOne(_items[id]!));
    }
  }

  Future<void> _loadOne(MediaItem m) async {
    try {
      final image = await decodeImage(await ref.read(galleryRepositoryProvider).jpeg(m, maxSide: 1280, quality: 90));
      if (!mounted || !_collage.cells.any((c) => c.mediaId == m.id)) return image.dispose();
      setState(() {
        _images[m.id] = image;
        _version++;
      });
    } catch (e) {
      if (mounted) showNotice(context, describeError(e));
    } finally {
      _loading.remove(m.id);
    }
  }

  void _set(Collage c) => setState(() => _collage = c);

  Future<void> _changePhotos() async {
    final picked = await pickMedia(context, title: 'Collage photos', min: CollageLayout.minPhotos, max: CollageLayout.maxPhotos, photosOnly: true,
        initial: [for (final c in _collage.cells) _items[c.mediaId]!]);
    if (picked == null || !mounted) return;
    setState(() {
      _items = {for (final m in picked) m.id: m};
      _collage = _collage.withPhotos([for (final m in picked) m.id]);
      _selected = null;
    });
    _loadImages();
  }

  Future<void> _replace(int i) async {
    final picked = await pickMedia(context, title: 'Replace photo', photosOnly: true, max: 1, action: 'Use photo');
    if (picked == null || picked.isEmpty || !mounted) return;
    final m = picked.first;
    final already = _collage.cells.indexWhere((c) => c.mediaId == m.id);
    setState(() {
      _items = {..._items, m.id: m};
      // Choosing one that's already here trades places instead of showing it twice.
      _collage = already >= 0 ? _collage.swap(i, already) : _collage.withCell(i, CellContent(m.id));
    });
    _loadImages();
  }

  void _remove(int i) {
    setState(() {
      _collage = _collage.withPhotos([for (final (k, c) in _collage.cells.indexed) if (k != i) c.mediaId]);
      _selected = null;
    });
    _loadImages();
  }

  void _swap(int a, int b) {
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _collage = _collage.swap(a, b);
      _swapping = false;
      _over = null;
      if (_selected != null) _selected = b;
    });
  }

  void _tapCell(int i) {
    final s = _selected;
    if (_swapping && s != null && s != i) return _swap(s, i);
    setState(() {
      _selected = s == i ? null : i;
      _swapping = false;
    });
  }

  Future<void> _leave() async {
    if (_collage == _original || await confirm(context, title: 'Discard this collage?', body: "It hasn't been saved.", action: 'Discard', danger: true)) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _selected = null;
    });
    try {
      final saved = await CollageExporter(ref.read(galleryRepositoryProvider), ref.read(libraryStoreProvider)).save(_collage, _items);
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      await showSavedSheet(context, saved, title: 'Collage saved');
      if (mounted) Navigator.of(context).pop(saved);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _collage == _original && !_saving,
    onPopInvokedWithResult: (popped, _) => popped || _saving ? null : unawaited(_leave()),
    child: Scaffold(body: SafeArea(bottom: false, child: AbsorbPointer(absorbing: _saving, child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, Space.m, 4),
        child: Row(children: [
          IconButton(tooltip: 'Close collage', onPressed: _leave, icon: const Icon(Icons.close_rounded)),
          const Spacer(),
          IconButton(tooltip: 'Add or change photos', onPressed: _changePhotos, icon: const Icon(Icons.add_photo_alternate_outlined)),
          const SizedBox(width: Space.s),
          BusyButton(label: 'Save', expand: false, onPressed: _save),
        ]),
      ),
      Expanded(child: GestureDetector(
        behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: () => setState(() => _selected = null),
        child: Padding(padding: const EdgeInsets.all(Space.l), child: Center(child: AnimatedSwitcher(
          duration: Motion.quick,
          child: AspectRatio(key: ValueKey(_collage.aspect), aspectRatio: _collage.aspect.ratio, child: _canvas(context))))),
      )),
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .42),
        child: SingleChildScrollView(child: AnimatedSize(duration: Motion.quick, alignment: Alignment.topCenter,
            child: SizedBox(width: double.infinity, child: _selected == null ? _panel(context) : _cellPanel(context, _selected!)))),
      ),
      ToolTabs(
        items: const [(Icons.auto_awesome_mosaic_outlined, 'Layout'), (Icons.aspect_ratio_rounded, 'Shape'), (Icons.space_dashboard_outlined, 'Spacing'), (Icons.format_color_fill_rounded, 'Background')],
        selected: _selected == null ? _tab : -1,
        onSelected: (i) => setState(() {
          _tab = i;
          _selected = null;
        })),
    ])))),
  );

  Widget _canvas(BuildContext context) => LayoutBuilder(builder: (context, c) {
    final size = c.biggest, frames = _collage.frames(size), p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .14), blurRadius: 24, offset: const Offset(0, 8))]),
      child: Stack(children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: CollagePainter(_collage, _images, _version)))),
        for (final (i, f) in frames.indexed) Positioned.fromRect(rect: f, child: _cell(context, i, f)),
        for (final (i, f) in frames.indexed)
          if (i == _selected || i == _over || (_swapping && i != _selected))
            Positioned.fromRect(rect: f, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
              color: i == _over ? p.cobalt.withValues(alpha: .3) : null,
              border: Border.all(width: i == _selected || i == _over ? 3 : 1.5, color: i == _selected || i == _over ? p.cobalt : Colors.white),
              borderRadius: BorderRadius.circular(math.max(2, _collage.cornerRadius(size))))))),
      ]),
    );
  });

  Widget _cell(BuildContext context, int i, Rect frame) {
    final image = _images[_collage.cells[i].mediaId];
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) {
        if (d.data == i) return false;
        setState(() => _over = i);
        return true;
      },
      onLeave: (_) => setState(() => _over = null),
      onAcceptWithDetails: (d) => _swap(d.data, i),
      builder: (context, _, _) => LongPressDraggable<int>(
        data: i, hapticFeedbackOnStart: true, dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () => setState(() => _selected = null),
        onDragEnd: (_) => setState(() => _over = null),
        feedback: Transform.translate(offset: const Offset(-44, -44), child: Opacity(opacity: .92, child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.control),
          child: SizedBox.square(dimension: 88, child: image == null ? null : RawImage(image: image, fit: BoxFit.cover))))),
        child: Semantics(
          button: true, selected: i == _selected, label: 'Photo ${i + 1} of ${_collage.cells.length}',
          hint: _swapping ? 'Swap with this photo' : 'Adjust this photo', onTap: () => _tapCell(i), excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: () => _tapCell(i),
            onScaleStart: (_) => _gesture = _collage.cells[i],
            onScaleUpdate: (d) {
              final start = _gesture;
              if (start == null || image == null) return;
              final zoomed = _collage.cells[i].copyWith(zoom: (start.zoom * d.scale).clamp(1.0, 5.0));
              _set(_collage.withCell(i, zoomed.drag(d.focalPointDelta, Size(image.width.toDouble(), image.height.toDouble()), frame.size)));
            },
            onScaleEnd: (_) => _gesture = null,
          ),
        ),
      ),
    );
  }

  Widget _cellPanel(BuildContext context, int i) {
    final cell = _collage.cells[i];
    Widget action(IconData icon, String label, VoidCallback? onTap, {bool on = false}) => Expanded(child: TextButton(
      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), backgroundColor: on ? context.palette.glaze : null, foregroundColor: context.palette.ink),
      onPressed: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 22), const SizedBox(height: 4),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.labelSmall!.copyWith(color: onTap == null ? context.palette.muted : context.palette.ink)),
      ])));
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s),
      child: Column(children: [
        ValueSlider(label: 'Zoom', min: 1, max: 5, reset: 1, value: cell.zoom, format: (v) => '${v.toStringAsFixed(1)}×', onChanged: (v) => _set(_collage.withCell(i, cell.copyWith(zoom: v)))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: Space.s), child: Row(children: [
          action(Icons.photo_library_outlined, 'Replace', () => _replace(i)),
          action(Icons.swap_horiz_rounded, 'Swap', () => setState(() => _swapping = !_swapping), on: _swapping),
          action(Icons.center_focus_strong_outlined, 'Reset', cell.zoom == 1 && cell.pan == Offset.zero ? null : () => _set(_collage.withCell(i, CellContent(cell.mediaId)))),
          action(Icons.remove_circle_outline_rounded, 'Remove', _collage.cells.length > CollageLayout.minPhotos ? () => _remove(i) : null),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(Space.page, 4, Space.page, 4), child: Text(
            _swapping ? 'Tap the photo to swap with.' : 'Drag or pinch the photo to frame it.', style: context.type.bodySmall)),
      ]),
    );
  }

  Widget _strip(List<Widget> children) => SingleChildScrollView(
      scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.l), child: Row(spacing: Space.s, children: children));

  Widget _panel(BuildContext context) {
    final p = context.palette;
    switch (_tab) {
      case 0:
        return _strip([
          for (final (n, l) in CollageLayout.forCount(_collage.cells.length).indexed)
            _Swatch(
              label: 'Layout ${n + 1}', selected: l.id == _collage.layout.id, onTap: () => _set(_collage.copyWith(layout: l)),
              child: Padding(padding: const EdgeInsets.all(8), child: Center(child: AspectRatio(aspectRatio: _collage.aspect.ratio,
                  child: CustomPaint(painter: LayoutThumbPainter(l, l.id == _collage.layout.id ? p.cobalt : p.muted)))))),
        ]);
      case 1:
        return _strip([
          for (final a in CollageAspect.values)
            ChoiceChip(
              selected: a == _collage.aspect, onSelected: (_) => _set(_collage.copyWith(aspect: a)), label: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: a.ratio >= 1 ? 18 : 18 * a.ratio, height: a.ratio >= 1 ? 18 / a.ratio : 18,
                    decoration: BoxDecoration(border: Border.all(width: 1.6, color: a == _collage.aspect ? p.onGlaze : p.muted), borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 8), Text(a.label),
              ])),
        ]);
      case 2:
        return Padding(padding: const EdgeInsets.only(top: Space.xs), child: Column(children: [
          ValueSlider(label: 'Between photos', value: _collage.spacing, reset: _original.spacing, onChanged: (v) => _set(_collage.copyWith(spacing: v))),
          ValueSlider(label: 'Border', value: _collage.border, reset: _original.border, onChanged: (v) => _set(_collage.copyWith(border: v))),
          ValueSlider(label: 'Rounded corners', value: _collage.corners, reset: _original.corners, onChanged: (v) => _set(_collage.copyWith(corners: v))),
        ]));
      default:
        Widget swatch(String label, CollageBackground b, Widget child) =>
            _Swatch(label: '$label background', size: 52, selected: _collage.background == b, onTap: () => _set(_collage.copyWith(background: b)), child: child);
        final first = _images[_collage.cells.first.mediaId];
        return _strip([
          swatch('Blurred photo', const PhotoBackground(), first == null ? const Icon(Icons.blur_on_rounded) : ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3), child: RawImage(image: first, fit: BoxFit.cover, width: 52, height: 52))),
          for (final (n, c) in _solids) swatch(n, SolidBackground(c), ColoredBox(color: c)),
          for (final (n, a, b) in _gradients)
            swatch(n, GradientBackground(a, b), DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b])))),
        ]);
    }
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.label, required this.selected, required this.onTap, required this.child, this.size = 64});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true, selected: selected, label: label, onTap: onTap, excludeSemantics: true,
    child: Tooltip(message: label, child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.quick, width: size, height: size, padding: EdgeInsets.all(selected ? 3 : 1), clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: context.palette.surface, borderRadius: BorderRadius.circular(Radii.control),
            border: Border.all(width: selected ? 2.5 : 1, color: selected ? context.palette.cobalt : context.palette.line)),
        child: ClipRRect(borderRadius: BorderRadius.circular(selected ? 8 : 12), child: SizedBox.expand(child: child)),
      ),
    )),
  );
}
