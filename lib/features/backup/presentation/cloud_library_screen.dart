import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/firebase/private_files.dart';
import '../../../core/util/format.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_pager.dart';
import '../../gallery/presentation/video_view.dart';
import '../../gallery/presentation/zoomable.dart';
import '../data/backup_data.dart';
import 'backup_controller.dart';

/// Everything backed up from any of the person's devices.
class CloudLibraryScreen extends ConsumerStatefulWidget {
  const CloudLibraryScreen({super.key});
  @override
  ConsumerState<CloudLibraryScreen> createState() => _CloudLibraryScreenState();
}

Future<void> downloadCloudItems(WidgetRef ref, List<CloudItem> items) async {
  final files = ref.read(privateFilesProvider), gallery = ref.read(galleryRepositoryProvider), uid = ref.read(uidProvider);
  for (final c in items) {
    final f = await files.file(c.originalPath);
    final saved = await gallery.saveFile(f.path, kind: c.kind, name: c.name, takenAt: c.takenAt);
    // Already in the cloud, so don't upload the copy that was just made.
    if (uid != null) await ref.read(backupLedgerProvider).record(uid, saved, c.hash);
    await files.evict(c.originalPath);
  }
}

class _CloudLibraryScreenState extends ConsumerState<CloudLibraryScreen> {
  final _chosen = <String>{};

  Future<void> _delete(List<CloudItem> items) async {
    if (!await confirm(context, title: 'Delete ${plural(items.length, 'cloud copy', 'cloud copies')}?', body: 'They’ll be removed from your backup on every device. Photos on this device aren’t affected.', action: 'Delete', danger: true) || !mounted) return;
    await guarded(context, () async {
      final uid = ref.read(uidProvider)!, hashes = [for (final c in items) c.hash];
      await ref.read(cloudBackupProvider)!.delete(hashes);
      await ref.read(backupLedgerProvider).removeHashes(uid, hashes);
      setState(_chosen.clear);
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(cloudItemsProvider), files = ref.watch(privateFilesProvider);
    final list = items.value ?? const <CloudItem>[];
    final chosen = [for (final c in list) if (_chosen.contains(c.hash)) c];
    return PopScope(canPop: chosen.isEmpty, onPopInvokedWithResult: (p, _) => p ? null : setState(_chosen.clear), child: Scaffold(
      appBar: chosen.isEmpty ? AppBar(title: const Text('Backed-up photos')) : AppBar(
        backgroundColor: context.palette.glaze, leading: IconButton(tooltip: 'Clear selection', icon: const Icon(Icons.close_rounded), onPressed: () => setState(_chosen.clear)), title: Text('${chosen.length}'),
        actions: [
          IconButton(tooltip: 'Download', icon: const Icon(Icons.download_rounded), onPressed: () => guarded(context, () async { await downloadCloudItems(ref, chosen); if (mounted) setState(_chosen.clear); }, done: 'Saved ${plural(chosen.length, 'item')} to your library.')),
          IconButton(tooltip: 'Delete cloud copies', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => _delete(chosen))]),
      body: switch (items) {
        AsyncValue(value: final l?) when l.isEmpty => const EmptyState(icon: Icons.cloud_outlined, title: 'Nothing backed up yet', body: 'Items appear here once they finish uploading, from any of your devices.'),
        AsyncValue(value: final l?) => NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 600 && l.length >= ref.read(cloudLimitProvider)) ref.read(cloudLimitProvider.notifier).more();
            return false;
          },
          child: GridView.builder(padding: const EdgeInsets.only(bottom: Space.xl), gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 140, mainAxisSpacing: grout, crossAxisSpacing: grout), itemCount: l.length, itemBuilder: (_, i) {
            final c = l[i], on = _chosen.contains(c.hash);
            void toggle() => setState(() => on ? _chosen.remove(c.hash) : _chosen.add(c.hash));
            return Semantics(button: true, selected: on, label: '${c.name}, ${DateFormat('d MMMM y').format(c.takenAt)}', child: GestureDetector(
              onLongPress: toggle, onTap: () => _chosen.isEmpty ? pushFade<void>(context, _CloudViewer(items: l, index: i, onDelete: _delete)) : toggle(),
              child: AnimatedPadding(duration: Motion.quick, padding: EdgeInsets.all(on ? 8 : 0), child: ClipRRect(borderRadius: BorderRadius.circular(Radii.tile), child: Stack(fit: StackFit.expand, children: [
                ColoredBox(color: context.palette.raised, child: Image(image: PrivateImage(files, c.thumbPath), fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (c, _, _) => Icon(Icons.image_not_supported_outlined, color: c.palette.muted))),
                if (c.kind == MediaKind.video) Positioned(right: 6, bottom: 5, child: Text(formatDuration(c.duration), style: context.type.labelSmall!.copyWith(color: Colors.white, shadows: const [Shadow(blurRadius: 4)]))),
                if (on) Align(alignment: Alignment.topLeft, child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.check_box_rounded, color: context.palette.cobalt))),
              ])))));
          })),
        AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(cloudItemsProvider)),
        _ => const Loading(),
      }));
  }
}

class _CloudViewer extends ConsumerWidget {
  const _CloudViewer({required this.items, required this.index, required this.onDelete});
  final List<CloudItem> items;
  final int index;
  final Future<void> Function(List<CloudItem>) onDelete;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(privateFilesProvider);
    return MediaPager(count: items.length, initial: index,
      page: (context, i, current, onZoomed, onTap) {
        final c = items[i];
        final poster = Stack(fit: StackFit.expand, children: [
          Image(image: PrivateImage(files, c.thumbPath), fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          if (c.kind == MediaKind.photo) Image(image: PrivateImage(files, c.originalPath), fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: c.name, errorBuilder: (_, _, _) => const SizedBox.shrink())]);
        return c.kind == MediaKind.video ? VideoView(key: ValueKey(c.hash), poster: poster, current: current, onTap: onTap, source: () async => FileSource((await files.file(c.originalPath)).path))
            : Zoomable(key: ValueKey(c.hash), onZoomed: onZoomed, onTap: onTap, child: poster);
      },
      top: (context, i) => Row(children: [
        IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DateFormat('d MMMM y').format(items[i].takenAt), style: context.type.titleSmall!.copyWith(color: Colors.white)),
          Text('${items[i].name}  ·  ${formatBytes(items[i].size)}', style: context.type.labelSmall!.copyWith(color: Colors.white70), overflow: TextOverflow.ellipsis)]))]),
      bottom: (context, i) => Row(children: [
        PagerAction(icon: Icons.download_rounded, label: 'Save to device', onTap: () => guarded(context, () => downloadCloudItems(ref, [items[i]]), done: 'Saved to your library.')),
        PagerAction(icon: Icons.delete_outline_rounded, label: 'Delete copy', onTap: () { Navigator.pop(context); onDelete([items[i]]); }),
      ]));
  }
}
