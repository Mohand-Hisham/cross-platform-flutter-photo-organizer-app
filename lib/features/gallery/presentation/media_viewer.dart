import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../albums/presentation/album_picker.dart';
import '../../backup/presentation/backup_actions.dart';
import '../../create/saved_sheet.dart';
import '../../editor/presentation/editor_screen.dart';
import '../../sharing/presentation/send_screen.dart';
import '../domain/media.dart';
import 'gallery_providers.dart';
import 'media_actions.dart';
import 'media_pager.dart';
import 'media_tile.dart';
import 'video_view.dart';
import 'zoomable.dart';

/// Viewer for items on this device.
class MediaViewer extends ConsumerStatefulWidget {
  const MediaViewer({super.key, required this.items, required this.index, this.heroScope});
  final List<MediaItem> items;
  final int index;
  final String? heroScope;
  @override
  ConsumerState<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends ConsumerState<MediaViewer> {
  late final _items = [...widget.items];

  Future<void> _delete(MediaItem m) async {
    final n = await guarded(context, () => deleteFromDevice(context, ref, [m.id]));
    if (n == null || n == 0 || !mounted) return;
    if (_items.length == 1) return Navigator.pop(context);
    setState(() => _items.remove(m));
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(galleryRepositoryProvider);
    return MediaPager(
      count: _items.length, initial: widget.index,
      page: (context, i, current, onZoomed, onTap) {
        final m = _items[i];
        final poster = Hero(tag: '${widget.heroScope}/${m.id}', child: Stack(fit: StackFit.expand, children: [
          Image(image: repo.thumbnail(m, size: 512), fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          if (!m.isVideo)
            Image(image: repo.full(m), fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: 'Photo from ${DateFormat('d MMMM y').format(m.takenAt)}',
                errorBuilder: (c, _, _) => Center(child: Text('This photo can’t be shown at full size.', style: c.type.bodySmall))),
        ]));
        return m.isVideo ? VideoView(key: ValueKey(m.id), poster: poster, current: current, onTap: onTap, source: () => repo.original(m))
            : Zoomable(key: ValueKey(m.id), onZoomed: onZoomed, onTap: onTap, child: poster);
      },
      top: (context, i) {
        final m = _items[i];
        final favorite = ref.watch(isFavoriteProvider(m));
        return Row(children: [
          IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(DateFormat('d MMMM y').format(m.takenAt), style: context.type.titleSmall!.copyWith(color: Colors.white)),
            Text(DateFormat('EEEE HH:mm').format(m.takenAt), style: context.type.labelSmall!.copyWith(color: Colors.white70)),
          ])),
          IconButton(tooltip: favorite ? 'Remove from favourites' : 'Add to favourites', icon: Icon(favorite ? Icons.star_rounded : Icons.star_outline_rounded, color: favorite ? context.palette.saffron : Colors.white),
              onPressed: () => ref.read(libraryStoreProvider).setFavorite([m.id], !favorite)),
          IconButton(tooltip: 'Details', icon: const Icon(Icons.info_outline_rounded, color: Colors.white), onPressed: () => showDetails(context, m)),
          PopupMenuButton<String>(
            tooltip: 'More actions', iconColor: Colors.white,
            onSelected: (v) => guarded(context, () => switch (v) {
              'album' => addToAlbumFlow(context, ref, [m]),
              'share' => shareOutside(context, ref, [m]),
              _ => backUpSelected(context, ref, [m]),
            }),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'album', child: Text('Add to album')),
              const PopupMenuItem(value: 'share', child: Text('Share to another app')),
              if (ref.read(cloudEnabledProvider)) const PopupMenuItem(value: 'backup', child: Text('Back up now')),
            ]),
        ]);
      },
      bottom: (context, i) {
        final m = _items[i];
        return Row(children: [
          if (ref.watch(cloudEnabledProvider)) PagerAction(icon: Icons.send_rounded, label: 'Send', onTap: () => openSend(context, ref, [m]))
          else PagerAction(icon: Icons.ios_share_rounded, label: 'Share', onTap: () => guarded(context, () => shareOutside(context, ref, [m]))),
          if (!m.isVideo) PagerAction(icon: Icons.tune_rounded, label: 'Edit', onTap: () => pushScreen<MediaItem>(context, EditorScreen(item: m))),
          PagerAction(icon: Icons.delete_outline_rounded, label: 'Delete', onTap: () => _delete(m)),
        ]);
      },
    );
  }
}

/// Grid preview used where a hero isn't needed.
class MediaSquare extends StatelessWidget {
  const MediaSquare(this.item, {super.key});
  final MediaItem item;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(Radii.tile), child: MediaThumb(item));
}
