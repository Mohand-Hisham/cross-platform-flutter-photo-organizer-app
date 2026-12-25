import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../create/saved_sheet.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_pager.dart';
import '../data/edit_exporter.dart';
import '../data/image_codec.dart';
import '../domain/color_matrix.dart';
import '../domain/edit_recipe.dart';
import 'crop_math.dart';
import 'crop_view.dart';
import 'edit_painter.dart';
import 'value_slider.dart';

enum _Tool {
  crop('Crop', Icons.crop_rotate_rounded), adjust('Adjust', Icons.tune_rounded),
  filters('Filters', Icons.auto_awesome_mosaic_outlined), blur('Blur', Icons.blur_on_rounded);

  const _Tool(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Crop shapes. Tapping a chosen one again turns it on its side.
enum _Shape {
  free('Free', null), original('Original', 0), square('1:1', 1), four5('4:5', 4 / 5), two3('2:3', 2 / 3), nine16('9:16', 9 / 16);

  const _Shape(this.label, this.ratio);
  final String label;

  /// Null leaves the shape free; 0 stands for the photo's own.
  final double? ratio;
  bool get turns => this != free && this != square && this != original;
}

const _adjustIcons = {
  Adjustment.brightness: Icons.light_mode_outlined, Adjustment.contrast: Icons.contrast_rounded, Adjustment.exposure: Icons.exposure_rounded,
  Adjustment.saturation: Icons.water_drop_outlined, Adjustment.temperature: Icons.thermostat_rounded, Adjustment.tint: Icons.colorize_rounded,
  Adjustment.fade: Icons.gradient_rounded, Adjustment.vignette: Icons.vignette_outlined,
};

/// Edits a photo without touching the original. Pops with the newly saved item.
class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key, required this.item});
  final MediaItem item;
  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  ui.Image? _image, _thumb;
  Object? _error;
  var _recipe = const EditRecipe();
  final _history = <EditRecipe>[const EditRecipe()];
  int _at = 0;
  var _tool = _Tool.crop;
  var _adjustment = Adjustment.brightness;
  var _shape = _Shape.free;
  bool _shapeTurned = false, _comparing = false, _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _image?.dispose();
    _thumb?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final gallery = ref.read(galleryRepositoryProvider);
    try {
      final image = await decodeImage(await gallery.jpeg(widget.item, maxSide: 1600, quality: 92));
      final ui.Image thumb;
      try {
        thumb = await decodeImage(await gallery.jpeg(widget.item, maxSide: 220));
      } catch (_) {
        image.dispose();
        rethrow;
      }
      if (!mounted) {
        image.dispose();
        thumb.dispose();
        return;
      }
      setState(() {
        _image = image;
        _thumb = thumb;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _live(EditRecipe r) => setState(() => _recipe = r);

  /// Ends a gesture: whatever changed since the last one becomes a single undo step.
  void _commit() {
    if (_history[_at] == _recipe) return;
    setState(() {
      _history
        ..removeRange(_at + 1, _history.length)
        ..add(_recipe);
      _at++;
    });
  }

  void _apply(EditRecipe r) {
    _live(r);
    _commit();
  }

  void _step(int by) => setState(() {
    _at += by;
    _recipe = _history[_at];
    // The restored crop may not have the locked shape.
    _shape = _Shape.free;
    _shapeTurned = false;
  });

  Size get _frame => _recipe.frame(_image!.width.toDouble(), _image!.height.toDouble());

  double? get _ratio {
    final r = _shape.ratio;
    if (r == null) return null;
    if (r == 0) return _frame.width / _frame.height;
    return _shapeTurned ? 1 / r : r;
  }

  void _pickShape(_Shape s) {
    setState(() {
      _shapeTurned = s == _shape && s.turns && !_shapeTurned;
      _shape = s;
    });
    final ratio = _ratio;
    if (ratio != null) _apply(_recipe.copyWith(crop: CropMath.fit(_recipe.crop, ratio * _frame.height / _frame.width)));
  }

  void _turn() {
    if (_shape.turns) _shapeTurned = !_shapeTurned;
    _apply(_recipe.turn());
  }

  Future<void> _leave() async {
    if (_recipe.isIdentity || await confirm(context, title: 'Discard your changes?', body: "This edit hasn't been saved.", action: 'Discard', danger: true)) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final exporter = EditExporter(ref.read(galleryRepositoryProvider), ref.read(libraryStoreProvider));
      final saved = await exporter.save(widget.item, _recipe);
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      await showSavedSheet(context, saved, title: 'Saved as a new photo');
      if (mounted) Navigator.of(context).pop(saved);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => DarkRoom(child: Builder(builder: (context) => PopScope(
    canPop: _recipe.isIdentity && !_saving,
    onPopInvokedWithResult: (popped, _) => popped || _saving ? null : unawaited(_leave()),
    child: Scaffold(
      body: SafeArea(bottom: false, child: AbsorbPointer(absorbing: _saving, child: Column(children: [
        _bar(context),
        Expanded(child: _error != null
            ? ErrorState(error: _error!, onRetry: _load)
            : _image == null ? const Loading() : _canvas(context)),
        if (_image != null) ...[
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .42),
            child: SingleChildScrollView(child: AnimatedSize(duration: Motion.quick, alignment: Alignment.topCenter, child: SizedBox(width: double.infinity, child: _panel(context)))),
          ),
          ToolTabs(
            items: [for (final t in _Tool.values) (t.icon, t.label)], selected: _tool.index,
            onSelected: (i) => setState(() => _tool = _Tool.values[i])),
        ],
      ]))),
    ),
  )));

  Widget _bar(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, Space.m, 4),
    child: Row(children: [
      IconButton(tooltip: 'Close editor', onPressed: _leave, icon: const Icon(Icons.close_rounded)),
      const Spacer(),
      IconButton(tooltip: 'Undo', onPressed: _at > 0 ? () => _step(-1) : null, icon: const Icon(Icons.undo_rounded)),
      IconButton(tooltip: 'Redo', onPressed: _at < _history.length - 1 ? () => _step(1) : null, icon: const Icon(Icons.redo_rounded)),
      const SizedBox(width: Space.s),
      BusyButton(label: 'Save', expand: false, onPressed: _image == null || _recipe.isIdentity ? null : _save),
    ]),
  );

  Widget _canvas(BuildContext context) {
    final image = _image!;
    if (_tool == _Tool.crop) {
      return CropView(image: image, recipe: _recipe, ratio: _ratio, onChanged: (c) => _live(_recipe.copyWith(crop: c)), onDone: _commit);
    }
    // Comparing keeps the crop, so the two versions line up and only the look changes.
    final shown = _comparing
        ? EditRecipe(quarterTurns: _recipe.quarterTurns, flipped: _recipe.flipped, straighten: _recipe.straighten, crop: _recipe.crop)
        : _recipe;
    final size = outputSize(image, _recipe);
    final focusing = _tool == _Tool.blur && _recipe.blurMode == BlurMode.focus;
    return Padding(
      padding: const EdgeInsets.all(Space.l),
      child: Center(child: AspectRatio(
        aspectRatio: size.width / size.height,
        child: LayoutBuilder(builder: (context, c) {
          Offset place(Offset at) => Offset((at.dx / c.maxWidth).clamp(0, 1), (at.dy / c.maxHeight).clamp(0, 1));
          return Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: Semantics(
              image: true, label: _comparing ? 'Original photo' : 'Edited photo',
              child: GestureDetector(
                excludeFromSemantics: true,
                onTapUp: focusing ? (d) => _apply(_recipe.copyWith(focus: place(d.localPosition))) : null,
                onPanUpdate: focusing ? (d) => _live(_recipe.copyWith(focus: place(d.localPosition))) : null,
                onPanEnd: focusing ? (_) => _commit() : null,
                child: RepaintBoundary(child: CustomPaint(
                  size: c.biggest, painter: EditPainter(image, shown), foregroundPainter: focusing && !_comparing ? _FocusRing(_recipe.focus) : null)),
              ),
            )),
            Positioned(right: 10, bottom: 10, child: _compareButton(context)),
          ]);
        }),
      )),
    );
  }

  Widget _compareButton(BuildContext context) {
    final can = _recipe.matrix.toString() != const EditRecipe().matrix.toString() || _recipe.blur > 0 || _recipe.value(Adjustment.vignette) > 0;
    void show(bool on) => setState(() => _comparing = on && can);
    return AnimatedOpacity(
      opacity: can ? 1 : 0, duration: Motion.quick,
      child: IgnorePointer(
        ignoring: !can,
        child: Semantics(
          button: true, label: _comparing ? 'Show edited photo' : 'Show original photo', onTap: () => show(!_comparing), excludeSemantics: true,
          child: Tooltip(
            message: 'Hold to see the original', triggerMode: TooltipTriggerMode.manual,
            child: Listener(
              onPointerDown: (_) => show(true), onPointerUp: (_) => show(false), onPointerCancel: (_) => show(false),
              child: Container(
                key: const ValueKey('compare'), height: 48, padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: _comparing ? context.palette.glaze : context.palette.surface.withValues(alpha: .92), borderRadius: BorderRadius.circular(Radii.control)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.compare_rounded, size: 20), const SizedBox(width: 8),
                  Text(_comparing ? 'Original' : 'Hold to compare', style: context.type.labelMedium),
                ])),
            )),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) => switch (_tool) {
    _Tool.crop => _cropPanel(context),
    _Tool.adjust => _adjustPanel(context),
    _Tool.filters => _filterPanel(context),
    _Tool.blur => _blurPanel(context),
  };

  Widget _cropPanel(BuildContext context) => Column(children: [
    ValueSlider(label: 'Straighten', min: -45, max: 45, value: _recipe.straighten, format: (v) => '${v.toStringAsFixed(1)}°',
        onChanged: (v) => _live(_recipe.copyWith(straighten: v)), onDone: _commit),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
      child: Row(spacing: Space.s, children: [
        IconButton.filledTonal(tooltip: 'Turn a quarter clockwise', onPressed: _turn, icon: const Icon(Icons.rotate_90_degrees_cw_outlined)),
        IconButton.filledTonal(tooltip: 'Mirror', onPressed: () => _apply(_recipe.flip()), icon: const Icon(Icons.flip_rounded)),
        for (final s in _Shape.values)
          ChoiceChip(
            label: Text(s == _shape && _shapeTurned ? s.label.split(':').reversed.join(':') : s.label), selected: s == _shape, onSelected: (_) => _pickShape(s),
            tooltip: s == _shape && s.turns ? 'Tap to turn this shape on its side' : null),
      ]),
    ),
  ]);

  Widget _adjustPanel(BuildContext context) => Column(children: [
    ValueSlider(
      key: ValueKey(_adjustment), label: _adjustment.label, min: _adjustment.signed ? -1 : 0, value: _recipe.value(_adjustment),
      onChanged: (v) => _live(_recipe.adjust(_adjustment, v)), onDone: _commit),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(Space.m, 0, Space.m, Space.s),
      child: Row(children: [
        for (final a in Adjustment.values)
          _Choice(label: a.label, selected: a == _adjustment, changed: _recipe.value(a) != 0, onTap: () => setState(() => _adjustment = a),
              child: Icon(_adjustIcons[a], size: 24)),
      ]),
    ),
  ]);

  Widget _filterPanel(BuildContext context) {
    final t = _thumb!;
    final f = _recipe.frame(t.width.toDouble(), t.height.toDouble());
    final side = math.min(f.width, f.height);
    final square = Rect.fromCenter(center: const Offset(.5, .5), width: side / f.width, height: side / f.height);
    return Column(children: [
      if (_recipe.filter != PhotoFilter.none)
        ValueSlider(label: '${_recipe.filter.label} strength', value: _recipe.filterStrength, reset: 1,
            onChanged: (v) => _live(_recipe.copyWith(filterStrength: v)), onDone: _commit),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.m, Space.s),
        child: Row(children: [
          for (final x in PhotoFilter.values)
            _Choice(
              label: x.label, selected: x == _recipe.filter, width: 84, onTap: () => _apply(_recipe.copyWith(filter: x, filterStrength: 1)),
              child: ClipRRect(borderRadius: BorderRadius.circular(10), child: RepaintBoundary(child: CustomPaint(
                size: const Size.square(64), painter: EditPainter(t, _recipe.copyWith(filter: x, filterStrength: 1, blur: 0, straighten: 0, crop: square)))))),
        ]),
      ),
    ]);
  }

  Widget _blurPanel(BuildContext context) => Column(children: [
    ValueSlider(label: 'Blur', value: _recipe.blur, onChanged: (v) => _live(_recipe.copyWith(blur: v)), onDone: _commit),
    Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
      child: Align(alignment: Alignment.centerLeft, child: Wrap(spacing: Space.s, children: [
        ChoiceChip(label: const Text('Whole photo'), selected: _recipe.blurMode == BlurMode.whole, onSelected: (_) => _apply(_recipe.copyWith(blurMode: BlurMode.whole))),
        ChoiceChip(
          label: const Text('Keep a spot sharp'), selected: _recipe.blurMode == BlurMode.focus,
          // Choosing a spot with no blur would show nothing, so start with some.
          onSelected: (_) => _apply(_recipe.copyWith(blurMode: BlurMode.focus, blur: _recipe.blur == 0 ? .6 : null))),
      ])),
    ),
    if (_recipe.blurMode == BlurMode.focus)
      Padding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s), child: Text('Tap the photo to choose what stays sharp.', style: context.type.bodySmall)),
  ]);
}

class _FocusRing extends CustomPainter {
  const _FocusRing(this.focus);
  final Offset focus;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(focus.dx * size.width, focus.dy * size.height), r = EditRecipe.focusInner * size.shortestSide;
    canvas.clipRect(Offset.zero & size);
    canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0x40000000));
    canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0xCCFFFFFF));
    canvas.drawCircle(c, 3, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_FocusRing old) => old.focus != focus;
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap, required this.child, this.changed = false, this.width = 92});
  final String label;
  final bool selected, changed;
  final VoidCallback onTap;
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true, selected: selected, label: changed ? '$label, changed' : label, excludeSemantics: true, onTap: onTap,
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(Radii.control),
        child: SizedBox(width: width, child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(width: 2, color: selected ? p.cobalt : Colors.transparent)),
                child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 40, minHeight: 36), child: Center(widthFactor: 1, heightFactor: 1,
                    child: IconTheme.merge(data: IconThemeData(color: selected ? p.cobalt : p.ink), child: child)))),
              if (changed) Positioned(right: 2, top: 2, child: Container(width: 7, height: 7, decoration: BoxDecoration(color: p.saffron, borderRadius: BorderRadius.circular(2)))),
            ]),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.labelSmall!.copyWith(color: selected ? p.cobalt : p.muted)),
          ]),
        )),
      ),
    );
  }
}

/// The bottom row that switches tools, shared by the photo editor and the collage maker.
class ToolTabs extends StatelessWidget {
  const ToolTabs({super.key, required this.items, required this.selected, required this.onSelected});
  final List<(IconData, String)> items;
  final int selected;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.line))),
      child: SafeArea(top: false, child: Material(type: MaterialType.transparency, child: Row(children: [
        for (final (i, (icon, label)) in items.indexed)
          Expanded(child: Semantics(
            button: true, selected: i == selected, label: label, excludeSemantics: true, onTap: () => onSelected(i),
            child: InkWell(onTap: () => onSelected(i), child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 22, color: i == selected ? p.cobalt : p.muted), const SizedBox(height: 4),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.labelSmall!.copyWith(color: i == selected ? p.cobalt : p.muted, fontWeight: i == selected ? FontWeight.w600 : null)),
              ]))),
          )),
      ]))),
    );
  }
}
