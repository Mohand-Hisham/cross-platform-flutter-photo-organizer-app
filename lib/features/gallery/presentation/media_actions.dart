import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/failure.dart';
import '../../../core/util/format.dart';
import '../../albums/presentation/album_picker.dart';
import '../../backup/presentation/backup_actions.dart';
import '../../create/saved_sheet.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../sharing/presentation/send_screen.dart';
import '../domain/media.dart';
import 'gallery_providers.dart';
import 'media_tile.dart';
import 'selection.dart';

/// Replaces the app bar while items are selected.
class SelectionBar extends ConsumerWidget implements PreferredSizeWidget {
  const SelectionBar({super.key, required this.selection, this.albumId});
  final Selection selection;

  /// When inside a custom album, adds "Remove from album".
  final String? albumId;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = selection.items;
    final allFavorite = items.isNotEmpty && items.every((m) => ref.watch(isFavoriteProvider(m)));
    final cloud = ref.watch(cloudEnabledProvider);
    Future<void> run(Future<bool> Function() action) async {
      if (await guarded(context, action) ?? false) selection.clear();
    }

    return AppBar(
      backgroundColor: context.palette.glaze, foregroundColor: context.palette.onGlaze,
      leading: IconButton(tooltip: 'Clear selection', icon: const Icon(Icons.close_rounded), onPressed: selection.clear),
      title: Text('${items.length}', style: context.type.titleLarge!.copyWith(color: context.palette.onGlaze)),
      actions: [
        if (cloud) IconButton(tooltip: 'Send', icon: const Icon(Icons.send_rounded), onPressed: () => run(() async => await openSend(context, ref, items))),
        IconButton(tooltip: 'Add to album', icon: const Icon(Icons.library_add_outlined), onPressed: () => run(() => addToAlbumFlow(context, ref, items))),
        IconButton(
          tooltip: allFavorite ? 'Remove from favourites' : 'Add to favourites', icon: Icon(allFavorite ? Icons.star_rounded : Icons.star_outline_rounded),
          onPressed: () => run(() async {
            await ref.read(libraryStoreProvider).setFavorite(items.map((m) => m.id), !allFavorite);
            return true;
          })),
        PopupMenuButton<String>(
          tooltip: 'More actions',
          onSelected: (v) => run(() async {
            switch (v) {
              case 'share':
                await shareOutside(context, ref, items);
              case 'backup':
                return backUpSelected(context, ref, items);
              case 'remove':
                await ref.read(libraryStoreProvider).removeFromAlbum(albumId!, items.map((m) => m.id));
              case 'delete':
                return await deleteFromDevice(context, ref, items.map((m) => m.id)) > 0;
            }
            return true;
          }),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'share', child: Text('Share to another app')),
            if (cloud) const PopupMenuItem(value: 'backup', child: Text('Back up now')),
            if (albumId != null) const PopupMenuItem(value: 'remove', child: Text('Remove from album')),
            const PopupMenuItem(value: 'delete', child: Text('Delete from device')),
          ],
        ),
      ],
    );
  }
}

final _detailsProvider = FutureProvider.autoDispose.family<MediaDetails, MediaItem>((ref, m) => ref.watch(galleryRepositoryProvider).details(m));

Future<void> showDetails(BuildContext context, MediaItem item) => showSheet<void>(context, (c) => Consumer(builder: (c, ref, _) {
  final d = ref.watch(_detailsProvider(item));
  final v = d.value;
  final mp = item.width * item.height / 1e6;
  Widget row(IconData icon, String title, String? sub) => ListTile(leading: Icon(icon), title: Text(title), subtitle: sub == null || sub.isEmpty ? null : Text(sub));
  return SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
    row(Icons.calendar_today_outlined, DateFormat('EEEE, d MMMM y').format(item.takenAt), DateFormat('HH:mm').format(item.takenAt)),
    row(item.isVideo ? Icons.videocam_outlined : Icons.image_outlined, v?.fileName ?? item.title ?? 'Loading…', [
      if (item.width > 0) '${item.width} × ${item.height}',
      if (!item.isVideo && mp >= .1) '${mp.toStringAsFixed(1)} MP',
      if (item.isVideo) formatDuration(item.duration),
      if (v?.bytes != null) formatBytes(v!.bytes!),
      ?v?.mimeType,
    ].join('  ·  ')),
    if (v?.folder?.isNotEmpty ?? false) row(Icons.folder_outlined, v!.folder!, 'On this device'),
    if (v?.latitude != null) row(Icons.place_outlined, '${v!.latitude!.toStringAsFixed(5)}, ${v.longitude!.toStringAsFixed(5)}', 'Where it was taken. Removed when you send an optimised copy.'),
    if (d.hasError) row(Icons.error_outline_rounded, 'Some details are missing', describeError(d.error!)),
    const SizedBox(height: Space.l),
  ]));
}));

/// Small strip of chosen items, used at the top of send and backup screens.
class MediaStrip extends StatelessWidget {
  const MediaStrip(this.items, {super.key, this.height = 92});
  final List<MediaItem> items;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(height: height, child: ListView.separated(
    scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: Space.page), itemCount: items.length,
    separatorBuilder: (_, _) => const SizedBox(width: grout * 2),
    itemBuilder: (_, i) => ClipRRect(borderRadius: BorderRadius.circular(10), child: AspectRatio(aspectRatio: items[i].aspectRatio.clamp(.6, 1.7), child: MediaThumb(items[i])))));
}
