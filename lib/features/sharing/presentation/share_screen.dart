import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/firebase/private_files.dart';
import '../../../core/util/failure.dart';
import '../../../core/util/format.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_pager.dart';
import '../../gallery/presentation/video_view.dart';
import '../../gallery/presentation/zoomable.dart';
import '../domain/sharing.dart';
import 'report_sheet.dart';
import 'send_screen.dart';
import 'share_card.dart';
import 'sharing_providers.dart';

/// Copies received items into the device library, optionally as an album. Returns how many were saved.
Future<int> saveToDevice(WidgetRef ref, List<SharedItem> items, {String? album}) async {
  final files = ref.read(privateFilesProvider), gallery = ref.read(galleryRepositoryProvider);
  final ids = <String>[];
  for (final m in items) {
    final f = await files.file(m.originalPath);
    ids.add((await gallery.saveFile(f.path, kind: m.kind, name: m.name, takenAt: m.takenAt)).id);
  }
  if (album != null) await ref.read(libraryStoreProvider).createAlbum(album, assetIds: ids.reversed);
  return ids.length;
}

class ShareScreen extends ConsumerWidget {
  const ShareScreen({super.key, required this.shareId});
  final String shareId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final share = ref.watch(shareProvider(shareId));
    final items = ref.watch(shareItemsProvider(shareId));
    final s = share.value;
    if (s == null) return Scaffold(appBar: AppBar(), body: share.isLoading ? const Loading() : const EmptyState(icon: Icons.hide_image_outlined, title: 'No longer available', body: 'The sender may have taken these photos back.'));
    final mine = s.ownerId == ref.watch(uidProvider);
    final person = ref.watch(profileProvider(mine ? s.recipientId : s.ownerId)).value;
    final repo = ref.read(sharingProvider);
    final list = items.value ?? const <SharedItem>[];

    Future<void> menu(String v) async {
      if (v == 'report') return showReport(context, type: 'share', id: s.id, name: person?.displayName ?? 'this person');
      final ok = await confirm(context, danger: true, title: mine ? 'Take these back?' : 'Remove these photos?', action: mine ? 'Take back' : 'Remove',
          body: mine ? '${person?.displayName ?? 'The other person'} won’t be able to open them any more. Copies they’ve already saved stay on their device.' : 'They’ll be deleted from Tessera. Anything you saved to your device stays.');
      if (!ok || !context.mounted) return;
      await guarded(context, () async {
        await (mine ? repo.revoke(s.id) : repo.respond(s.id, accept: false));
        for (final i in list) {
          await ref.read(privateFilesProvider).evict(i.thumbPath);
          await ref.read(privateFilesProvider).evict(i.originalPath);
        }
        if (context.mounted) Navigator.pop(context);
      });
    }

    return Scaffold(
      appBar: AppBar(title: Text(s.albumTitle ?? (mine ? 'Sent to ${person?.displayName ?? '…'}' : 'From ${person?.displayName ?? '…'}'), overflow: TextOverflow.ellipsis), actions: [
        PopupMenuButton<String>(tooltip: 'More actions', onSelected: menu, itemBuilder: (_) => [
          PopupMenuItem(value: 'remove', child: Text(mine ? 'Take back' : 'Remove')), if (!mine) const PopupMenuItem(value: 'report', child: Text('Report'))])]),
      body: switch (items) {
        AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(shareItemsProvider(shareId))),
        AsyncValue(value: final l?) when l.isNotEmpty => CustomScrollView(slivers: [
          SliverPadding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.l), sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (s.isAlbum) PersonTitle(person),
            const SizedBox(height: Space.xs),
            Text([plural(s.itemCount, 'item'), if (s.bytes > 0) formatBytes(s.bytes), formatDay(s.createdAt ?? DateTime.now())].join('  ·  '), style: context.type.bodySmall),
            if (s.note != null) Padding(padding: const EdgeInsets.only(top: Space.m), child: Text(s.note!, style: context.type.bodyLarge)),
          ]))),
          SliverGrid.builder(gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 160, mainAxisSpacing: grout, crossAxisSpacing: grout), itemCount: l.length,
            itemBuilder: (_, i) => GestureDetector(onTap: () => pushFade<void>(context, SharedViewer(items: l, index: i)), child: ClipRRect(borderRadius: BorderRadius.circular(Radii.tile), child: SharedThumb(l[i])))),
        ]),
        AsyncValue(isLoading: true) => const Loading(),
        _ => const EmptyState(icon: Icons.hide_image_outlined, title: 'Nothing to show', body: 'These photos aren’t available any more.'),
      },
      bottomNavigationBar: mine || list.isEmpty ? null : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m), child: BusyButton(
        label: 'Save all to my library', icon: Icons.download_rounded, onPressed: () async {
          final n = await saveToDevice(ref, list, album: s.albumTitle);
          if (context.mounted) showNotice(context, 'Saved ${plural(n, 'item')} to your library.');
        }))),
    );
  }
}

/// Full-screen view of received or sent items.
class SharedViewer extends ConsumerWidget {
  const SharedViewer({super.key, required this.items, required this.index});
  final List<SharedItem> items;
  final int index;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(privateFilesProvider);
    return MediaPager(
      count: items.length, initial: index,
      page: (context, i, current, onZoomed, onTap) {
        final m = items[i];
        final poster = Stack(fit: StackFit.expand, children: [
          Image(image: PrivateImage(files, m.thumbPath), fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          if (!m.isVideo) Image(image: PrivateImage(files, m.originalPath), fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: 'Shared photo',
              errorBuilder: (c, e, _) => Center(child: Padding(padding: const EdgeInsets.all(Space.xxl), child: Text(describeError(e), textAlign: TextAlign.center)))),
        ]);
        return m.isVideo ? VideoView(key: ValueKey(m.id), poster: poster, current: current, onTap: onTap, source: () async => FileSource((await files.file(m.originalPath)).path))
            : Zoomable(key: ValueKey(m.id), onZoomed: onZoomed, onTap: onTap, child: poster);
      },
      top: (context, i) => Row(children: [
        IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
        Expanded(child: Text(items[i].name, style: context.type.titleSmall!.copyWith(color: Colors.white), overflow: TextOverflow.ellipsis)),
        Padding(padding: const EdgeInsets.only(right: Space.l), child: Text('${i + 1} of ${items.length}', style: context.type.labelSmall!.copyWith(color: Colors.white70))),
      ]),
      bottom: (context, i) => Row(children: [
        PagerAction(icon: Icons.download_rounded, label: 'Save to library', onTap: () => guarded(context, () => saveToDevice(ref, [items[i]]), done: 'Saved to your library.')),
      ]),
    );
  }
}
