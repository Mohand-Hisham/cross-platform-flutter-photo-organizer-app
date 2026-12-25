import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/access_gate.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_picker.dart';
import '../domain/library_store.dart';
import 'album_cover.dart';
import 'album_screen.dart';

class AlbumsScreen extends ConsumerWidget {
  const AlbumsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await askText(context, title: 'New album', action: 'Next', hint: 'Album name');
    if (name == null || !context.mounted) return;
    final items = await pickMedia(context, title: name, min: 0, max: 500, action: 'Create');
    if (items == null || !context.mounted) return;
    final a = await ref.read(libraryStoreProvider).createAlbum(name, assetIds: items.reversed.map((m) => m.id));
    if (context.mounted) await pushScreen<void>(context, CustomAlbumScreen(id: a.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(customAlbumsProvider).value ?? const <CustomAlbum>[];
    final device = ref.watch(deviceAlbumsProvider);
    void open(String title, GalleryFilter f) => pushScreen<void>(context, FilteredAlbumScreen(title: title, filter: f));
    return Scaffold(
      appBar: AppBar(titleSpacing: Space.page, title: Text('Albums', style: context.type.headlineMedium), actions: [
        IconButton(tooltip: 'New album', icon: const Icon(Icons.add_rounded), onPressed: () => _create(context, ref)), const SizedBox(width: Space.s)]),
      body: AccessGate(child: CustomScrollView(slivers: [
        SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xl), sliver: SliverToBoxAdapter(child: Row(children: [
          _Shortcut(icon: Icons.star_rounded, label: 'Favourites', color: context.palette.saffron, onTap: () => open('Favourites', const GalleryFilter(favorites: true))),
          const SizedBox(width: Space.m),
          _Shortcut(icon: Icons.play_circle_outline_rounded, label: 'Videos', onTap: () => open('Videos', const GalleryFilter(kind: MediaKind.video))),
        ]))),
        _title(context, 'Made by you'),
        if (mine.isEmpty)
          SliverPadding(padding: const EdgeInsets.symmetric(horizontal: Space.page), sliver: SliverToBoxAdapter(child: Panel(children: [
            NavRow(icon: Icons.library_add_outlined, title: 'Create your first album', subtitle: 'Group photos without moving or copying them', onTap: () => _create(context, ref))])))
        else _grid([for (final a in mine) _AlbumCard(cover: AlbumCover(mediaId: a.coverId), name: a.name, count: a.count, onTap: () => pushScreen<void>(context, CustomAlbumScreen(id: a.id)))]),
        _title(context, 'On this device'),
        switch (device) {
          AsyncValue(value: final d?) => _grid([for (final a in d) _AlbumCard(cover: AlbumCover(item: a.cover), name: a.name, count: a.count, onTap: () => open(a.name, GalleryFilter(albumId: a.id)))]),
          AsyncError(:final error) => SliverToBoxAdapter(child: ErrorState(error: error, onRetry: () => ref.invalidate(deviceAlbumsProvider))),
          _ => const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.xxl), child: Loading())),
        },
        const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
      ])),
    );
  }

  Widget _title(BuildContext context, String s) => SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.m), sliver: SliverToBoxAdapter(child: Semantics(header: true, child: Text(s, style: context.type.titleLarge))));
  Widget _grid(List<Widget> cards) => SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl), sliver: SliverGrid(
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, mainAxisSpacing: Space.l, crossAxisSpacing: Space.m, childAspectRatio: .8),
    delegate: SliverChildBuilderDelegate((_, i) => cards[i], childCount: cards.length)));
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) => Expanded(child: Material(
    color: context.palette.surface, borderRadius: BorderRadius.circular(Radii.control),
    child: InkWell(borderRadius: BorderRadius.circular(Radii.control), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15), child: Row(children: [
      Icon(icon, color: color ?? context.palette.cobalt, size: 22), const SizedBox(width: 10),
      Expanded(child: Text(label, style: context.type.titleSmall, overflow: TextOverflow.ellipsis)),
    ])))));
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.cover, required this.name, required this.count, required this.onTap});
  final Widget cover;
  final String name;
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(button: true, label: '$name, ${plural(count, 'item')}', excludeSemantics: true, onTap: onTap, child: GestureDetector(
    onTap: onTap, behavior: HitTestBehavior.opaque,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: SizedBox(width: double.infinity, child: cover)), const SizedBox(height: Space.s),
      Text(name, style: context.type.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      Text(plural(count, 'item'), style: context.type.bodySmall, maxLines: 1),
    ])));
}
