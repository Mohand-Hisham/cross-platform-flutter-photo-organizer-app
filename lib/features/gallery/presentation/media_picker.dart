import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../domain/media.dart';
import 'access_gate.dart';
import 'gallery_providers.dart';
import 'selection.dart';
import 'timeline_grid.dart';

/// Full-screen picker. Returns the chosen items in the order they were tapped, or null when dismissed.
Future<List<MediaItem>?> pickMedia(BuildContext context, {required String title, int min = 1, int max = 100, bool photosOnly = false,
        List<MediaItem> initial = const [], String action = 'Done'}) =>
    pushScreen<List<MediaItem>>(context, _PickerScreen(title: title, min: min, max: max, photosOnly: photosOnly, initial: initial, action: action), modal: true);

class _PickerScreen extends ConsumerStatefulWidget {
  const _PickerScreen({required this.title, required this.min, required this.max, required this.photosOnly, required this.initial, required this.action});
  final String title, action;
  final int min, max;
  final bool photosOnly;
  final List<MediaItem> initial;
  @override
  ConsumerState<_PickerScreen> createState() => _PickerScreenState();
}

class _PickerScreenState extends ConsumerState<_PickerScreen> {
  late final _selection = Selection(max: widget.max, initial: widget.initial);
  late var _filter = GalleryFilter(kind: widget.photosOnly ? MediaKind.photo : null);
  String _source = 'All photos';

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  GalleryFilter _with({String? album, bool favorites = false}) =>
      GalleryFilter(kind: widget.photosOnly ? MediaKind.photo : null, albumId: album, favorites: favorites);

  Future<void> _chooseSource() => showSheet<void>(context, (c) => Consumer(builder: (c, ref, _) {
    final albums = ref.watch(deviceAlbumsProvider).value ?? const [];
    void use(String name, GalleryFilter f) {
      setState(() {
        _source = name;
        _filter = f;
      });
      Navigator.pop(c);
    }

    return ListView(shrinkWrap: true, children: [
      ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('All photos'), onTap: () => use('All photos', _with())),
      ListTile(leading: const Icon(Icons.star_outline_rounded), title: const Text('Favourites'), onTap: () => use('Favourites', _with(favorites: true))),
      for (final a in albums)
        ListTile(leading: const Icon(Icons.folder_outlined), title: Text(a.name), trailing: Text('${a.count}', style: c.type.bodySmall), onTap: () => use(a.name, _with(album: a.id))),
    ]);
  }));

  void _tap(MediaItem m) {
    if (widget.max == 1) return Navigator.pop(context, [m]);
    if (!_selection.toggle(m)) showNotice(context, 'You can choose up to ${widget.max}.');
  }

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(mediaListProvider(_filter));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
        title: Text(widget.title),
        actions: [
          TextButton.icon(onPressed: _chooseSource, iconAlignment: IconAlignment.end, icon: const Icon(Icons.expand_more_rounded, size: 20),
              label: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: Text(_source, overflow: TextOverflow.ellipsis))),
          const SizedBox(width: Space.s),
        ],
      ),
      body: AccessGate(child: Column(children: [
        const LimitedBanner(),
        Expanded(child: switch (page) {
          AsyncValue(value: final p?) when p.items.isEmpty && p.complete => const EmptyState(icon: Icons.photo_outlined, title: 'Nothing here', body: 'Try a different album.'),
          AsyncValue(value: final p?) => TimelineGrid(
              items: p.items, selection: _selection, alwaysSelecting: widget.max > 1, onOpen: (i) => _tap(p.items[i]),
              onNearEnd: ref.read(mediaListProvider(_filter).notifier).loadMore),
          AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(mediaListProvider(_filter))),
          _ => const Loading(),
        }),
      ])),
      bottomNavigationBar: widget.max == 1 ? null : ListenableBuilder(listenable: _selection, builder: (context, _) {
        final n = _selection.length, short = n < widget.min;
        return Container(
          color: context.palette.surface,
          child: SafeArea(top: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, Space.m),
            child: Row(children: [
              Expanded(child: Text(
                  n == 0 ? (widget.min > 1 ? 'Choose ${widget.min}–${widget.max}' : 'Choose up to ${widget.max}') : short ? '$n chosen, ${widget.min - n} more needed' : '$n chosen',
                  style: context.type.titleSmall)),
              BusyButton(label: widget.action, expand: false, onPressed: short ? null : () => Navigator.pop(context, _selection.items)),
            ]),
          )),
        );
      }),
    );
  }
}
