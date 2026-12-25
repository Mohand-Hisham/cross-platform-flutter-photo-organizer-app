import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../backup/presentation/backup_status.dart';
import '../domain/timeline_layout.dart';
import 'access_gate.dart';
import 'gallery_providers.dart';
import 'media_actions.dart';
import 'media_viewer.dart';
import 'search_screen.dart';
import 'selection.dart';
import 'timeline_grid.dart';

class PhotosScreen extends ConsumerStatefulWidget {
  const PhotosScreen({super.key});
  @override
  ConsumerState<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends ConsumerState<PhotosScreen> {
  final _selection = Selection();
  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _selection, builder: (context, _) => PopScope(
    canPop: !_selection.active,
    onPopInvokedWithResult: (popped, _) => popped ? null : _selection.clear(),
    child: Scaffold(
      appBar: _selection.active ? SelectionBar(selection: _selection) : AppBar(
        titleSpacing: Space.l,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          const TesseraMark(size: 26), const SizedBox(width: 10),
          Text('Tessera', style: context.type.headlineMedium),
        ]),
        actions: [
          const BackupIndicator(),
          IconButton(tooltip: 'Search', icon: const Icon(Icons.search_rounded), onPressed: () => pushScreen<void>(context, const SearchScreen())),
          PopupMenuButton<TimelineDensity>(
            tooltip: 'Grid size', icon: const Icon(Icons.grid_view_rounded), initialValue: ref.watch(densityProvider),
            onSelected: ref.read(densityProvider.notifier).set,
            itemBuilder: (_) => const [
              PopupMenuItem(value: TimelineDensity.mosaic, child: Text('Mosaic')),
              PopupMenuItem(value: TimelineDensity.compact, child: Text('Compact')),
              PopupMenuItem(value: TimelineDensity.months, child: Text('Months')),
            ]),
          const SizedBox(width: Space.s),
        ],
      ),
      body: AccessGate(child: _timeline()),
    ),
  ));

  Widget _timeline() {
    final page = ref.watch(mediaListProvider(timelineFilter));
    final list = ref.read(mediaListProvider(timelineFilter).notifier);
    return switch (page) {
      AsyncValue(value: final p?) when p.items.isEmpty && p.complete => Column(children: [
        const LimitedBanner(),
        const Expanded(child: EmptyState(icon: Icons.photo_camera_outlined, title: 'No photos yet', body: 'Photos and videos on this device appear here, newest first.')),
      ]),
      AsyncValue(value: final p?) => RefreshIndicator(onRefresh: list.refresh, child: TimelineGrid(
        items: p.items, selection: _selection, density: ref.watch(densityProvider), onDensity: ref.read(densityProvider.notifier).step,
        onNearEnd: list.loadMore, heroScope: 'timeline', leading: const [SliverToBoxAdapter(child: LimitedBanner())],
        onOpen: (i) => pushFade<void>(context, MediaViewer(items: p.items, index: i, heroScope: 'timeline')))),
      AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(mediaListProvider(timelineFilter))),
      _ => const Loading(),
    };
  }
}
