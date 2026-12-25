import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/widgets.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/util/failure.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/access_gate.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_actions.dart';
import '../../gallery/presentation/media_picker.dart';
import '../../gallery/presentation/media_viewer.dart';
import '../../gallery/presentation/selection.dart';
import '../../gallery/presentation/timeline_grid.dart';
import '../../sharing/presentation/send_screen.dart';

const _maxShare = 100;

/// Shares an album as a named collection. Large albums are refused up front rather than cut short.
Future<void> shareAlbum(BuildContext context, WidgetRef ref, String title, List<MediaItem> items) async {
  if (items.isEmpty) throw const AppFailure('Add some photos to this album first.');
  if (items.length > _maxShare) throw const AppFailure('Albums of up to $_maxShare items can be shared. Select the ones you want to send instead.');
  await openSend(context, ref, items, albumTitle: title);
}

/// An album defined by a filter: a device folder, favourites or videos.
class FilteredAlbumScreen extends ConsumerStatefulWidget {
  const FilteredAlbumScreen({super.key, required this.title, required this.filter});
  final String title;
  final GalleryFilter filter;
  @override
  ConsumerState<FilteredAlbumScreen> createState() => _FilteredAlbumScreenState();
}

class _FilteredAlbumScreenState extends ConsumerState<FilteredAlbumScreen> {
  final _selection = Selection();
  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(mediaListProvider(widget.filter));
    final scope = 'album-${widget.title}';
    return ListenableBuilder(listenable: _selection, builder: (context, _) => PopScope(
      canPop: !_selection.active, onPopInvokedWithResult: (popped, _) => popped ? null : _selection.clear(),
      child: Scaffold(
        appBar: _selection.active ? SelectionBar(selection: _selection) : AppBar(title: Text(widget.title), actions: [
          if (ref.watch(cloudEnabledProvider) && (page.value?.items.isNotEmpty ?? false))
            IconButton(tooltip: 'Share album', icon: const Icon(Icons.send_rounded), onPressed: () => guarded(context, () async {
              final p = page.value!;
              if (!p.complete) throw const AppFailure('Albums of up to $_maxShare items can be shared. Select the ones you want to send instead.');
              await shareAlbum(context, ref, widget.title, p.items);
            })),
        ]),
        body: AccessGate(child: switch (page) {
          AsyncValue(value: final p?) when p.items.isEmpty && p.complete => widget.filter.favorites
              ? const EmptyState(icon: Icons.star_outline_rounded, title: 'No favourites yet', body: 'Tap the star on a photo to keep it here.')
              : const EmptyState(icon: Icons.photo_outlined, title: 'Nothing here yet', body: 'New items in this album will appear here.'),
          AsyncValue(value: final p?) => TimelineGrid(
            items: p.items, selection: _selection, heroScope: scope, onNearEnd: ref.read(mediaListProvider(widget.filter).notifier).loadMore,
            onOpen: (i) => pushFade<void>(context, MediaViewer(items: p.items, index: i, heroScope: scope))),
          AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(mediaListProvider(widget.filter))),
          _ => const Loading(),
        }),
      ),
    ));
  }
}

/// An album made in Tessera.
class CustomAlbumScreen extends ConsumerStatefulWidget {
  const CustomAlbumScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<CustomAlbumScreen> createState() => _CustomAlbumScreenState();
}

class _CustomAlbumScreenState extends ConsumerState<CustomAlbumScreen> {
  final _selection = Selection();
  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final items = await pickMedia(context, title: 'Add to album', max: 500, action: 'Add');
    if (items != null) await ref.read(libraryStoreProvider).addToAlbum(widget.id, items.reversed.map((m) => m.id));
  }

  Future<void> _menu(String v, String name) async {
    final store = ref.read(libraryStoreProvider);
    if (v == 'rename') {
      final n = await askText(context, title: 'Rename album', action: 'Rename', initial: name);
      if (n != null) await store.renameAlbum(widget.id, n);
    } else if (await confirm(context, title: 'Delete “$name”?', body: 'Only the album goes. The photos in it stay in your library.', action: 'Delete album', danger: true)) {
      await store.deleteAlbum(widget.id);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final album = ref.watch(customAlbumsProvider).value?.where((a) => a.id == widget.id).firstOrNull;
    final name = album?.name ?? '';
    final items = ref.watch(customAlbumItemsProvider(widget.id));
    final scope = 'custom-${widget.id}';
    return ListenableBuilder(listenable: _selection, builder: (context, _) => PopScope(
      canPop: !_selection.active, onPopInvokedWithResult: (popped, _) => popped ? null : _selection.clear(),
      child: Scaffold(
        appBar: _selection.active ? SelectionBar(selection: _selection, albumId: widget.id) : AppBar(title: Text(name), actions: [
          if (ref.watch(cloudEnabledProvider)) IconButton(tooltip: 'Share album', icon: const Icon(Icons.send_rounded), onPressed: () => guarded(context, () => shareAlbum(context, ref, name, items.value ?? const []))),
          IconButton(tooltip: 'Add photos', icon: const Icon(Icons.add_photo_alternate_outlined), onPressed: _add),
          PopupMenuButton<String>(tooltip: 'Album options', onSelected: (v) => _menu(v, name), itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Rename')), PopupMenuItem(value: 'delete', child: Text('Delete album'))]),
        ]),
        body: AccessGate(child: switch (items) {
          AsyncValue(value: final list?) when list.isEmpty => EmptyState(icon: Icons.add_photo_alternate_outlined, title: 'This album is empty', body: 'Add photos and videos from your library. They stay where they are.', action: BusyButton(label: 'Add photos', onPressed: _add, expand: false)),
          AsyncValue(value: final list?) => TimelineGrid(items: [...list]..sort((a, b) => b.takenAt.compareTo(a.takenAt)), selection: _selection, heroScope: scope, onOpen: (i) {
            final sorted = [...list]..sort((a, b) => b.takenAt.compareTo(a.takenAt));
            pushFade<void>(context, MediaViewer(items: sorted, index: i, heroScope: scope));
          }),
          AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(customAlbumItemsProvider(widget.id))),
          _ => const Loading(),
        }),
      ),
    ));
  }
}
