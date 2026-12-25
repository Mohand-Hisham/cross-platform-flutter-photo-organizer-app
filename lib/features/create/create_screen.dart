import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../collage/domain/collage.dart';
import '../collage/presentation/collage_screen.dart';
import '../editor/presentation/editor_screen.dart';
import '../gallery/presentation/access_gate.dart';
import '../gallery/presentation/gallery_providers.dart';
import '../gallery/presentation/media_picker.dart';
import '../gallery/presentation/media_tile.dart';
import '../gallery/presentation/media_viewer.dart';

Future<void> startCollage(BuildContext context) async {
  final items = await pickMedia(context, title: 'New collage', min: CollageLayout.minPhotos, max: CollageLayout.maxPhotos, photosOnly: true, action: 'Create');
  if (items != null && context.mounted) await pushScreen<Object>(context, CollageScreen(items: items));
}

Future<void> startEdit(BuildContext context) async {
  final items = await pickMedia(context, title: 'Edit a photo', max: 1, photosOnly: true);
  if (items != null && context.mounted) await pushScreen<Object>(context, EditorScreen(item: items.first));
}

class CreateScreen extends ConsumerWidget {
  const CreateScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final made = ref.watch(creationsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(titleSpacing: Space.page, title: Text('Create', style: context.type.headlineMedium)),
      body: AccessGate(child: CustomScrollView(slivers: [
        SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xl), sliver: SliverToBoxAdapter(child: Column(children: [
          _Entry(title: 'Collage', body: 'Arrange 2 to 9 photos into one', color: p.cobalt, on: p.onCobalt, onTap: () => startCollage(context),
              art: _LayoutArt(CollageLayout.forCount(5)[1].cells, p.onCobalt)),
          const SizedBox(height: Space.m),
          _Entry(title: 'Edit a photo', body: 'Crop, light, colour, filters and blur', color: p.surface, on: p.ink, onTap: () => startEdit(context),
              art: _SliderArt(p.ink, p.cobalt)),
        ]))),
        if (made.isNotEmpty) ...[
          SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.m), sliver: SliverToBoxAdapter(child: Text('Made here', style: context.type.titleLarge))),
          SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl), sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 140, mainAxisSpacing: grout, crossAxisSpacing: grout), itemCount: made.length,
            itemBuilder: (_, i) => MediaTile(item: made[i], heroTag: 'made/${made[i].id}', onTap: () => pushFade<void>(context, MediaViewer(items: made, index: i, heroScope: 'made'))))),
        ],
      ])),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({required this.title, required this.body, required this.color, required this.on, required this.onTap, required this.art});
  final String title, body;
  final Color color, on;
  final VoidCallback onTap;
  final Widget art;
  @override
  Widget build(BuildContext context) => Material(
    color: color, borderRadius: BorderRadius.circular(Radii.card), clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(Space.xl), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: context.type.headlineMedium!.copyWith(color: on)), const SizedBox(height: Space.xs),
        Text(body, style: context.type.bodyMedium!.copyWith(color: on.withValues(alpha: .78))),
      ])),
      const SizedBox(width: Space.l), SizedBox.square(dimension: 84, child: art),
    ]))));
}

/// Draws a real template, so the card shows what it makes.
class _LayoutArt extends StatelessWidget {
  const _LayoutArt(this.cells, this.color);
  final List<Rect> cells;
  final Color color;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) => Stack(children: [
    for (final (i, r) in cells.indexed)
      Positioned(left: r.left * c.maxWidth, top: r.top * c.maxHeight, width: r.width * c.maxWidth, height: r.height * c.maxHeight, child: Container(
        margin: const EdgeInsets.all(2), decoration: BoxDecoration(color: i == 3 ? context.palette.saffron : color.withValues(alpha: i == 0 ? .95 : .55), borderRadius: BorderRadius.circular(5)))),
  ]));
}

class _SliderArt extends StatelessWidget {
  const _SliderArt(this.ink, this.accent);
  final Color ink, accent;
  @override
  Widget build(BuildContext context) => Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
    for (final (i, v) in const [.7, .35, .55].indexed)
      LayoutBuilder(builder: (_, c) => SizedBox(height: 16, child: Stack(alignment: Alignment.centerLeft, children: [
        Container(height: 4, decoration: BoxDecoration(color: context.palette.raised, borderRadius: BorderRadius.circular(2))),
        Container(height: 4, width: c.maxWidth * v, decoration: BoxDecoration(color: i == 1 ? context.palette.saffron : accent, borderRadius: BorderRadius.circular(2))),
        Positioned(left: c.maxWidth * v - 8, child: Container(width: 16, height: 16, decoration: BoxDecoration(color: i == 1 ? context.palette.saffron : accent, borderRadius: BorderRadius.circular(5)))),
      ]))),
  ]);
}
