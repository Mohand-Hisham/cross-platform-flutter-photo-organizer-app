import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/firebase/private_files.dart';
import '../../../core/util/format.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/sharing.dart';
import 'share_screen.dart';
import 'sharing_providers.dart';

String describeShare(int count, String? album) => album != null ? 'Album “$album”, ${plural(count, 'item')}' : plural(count, 'photo');

/// Private preview of a shared item.
class SharedThumb extends ConsumerWidget {
  const SharedThumb(this.item, {super.key});
  final SharedItem item;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Stack(fit: StackFit.expand, children: [
    ColoredBox(color: context.palette.raised, child: Image(image: PrivateImage(ref.watch(privateFilesProvider), item.thumbPath), fit: BoxFit.cover, gaplessPlayback: true,
      semanticLabel: item.isVideo ? 'Shared video' : 'Shared photo', errorBuilder: (c, _, _) => Icon(Icons.image_not_supported_outlined, color: c.palette.muted))),
    if (item.isVideo) const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 30)),
  ]);
}

Future<void> respondToShare(BuildContext context, WidgetRef ref, Share share, {required bool accept, bool autoAccept = false}) async {
  if (!accept && !await confirm(context, title: 'Decline these photos?', body: 'They’ll be removed and can’t be opened later.', action: 'Decline', danger: true)) return;
  await ref.read(sharingProvider).respond(share.id, accept: accept, autoAccept: autoAccept);
}

/// A share as it appears in a conversation and in the sharing lists: a mosaic once open, an invitation before that.
class ShareCard extends ConsumerWidget {
  const ShareCard({super.key, required this.shareId, this.count = 0, this.albumTitle});
  final String shareId;
  final int count;
  final String? albumTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final share = ref.watch(shareProvider(shareId));
    final s = share.value;
    if (s == null) return _box(context, share.isLoading ? const SizedBox(height: 96, child: Loading()) : _note(context, Icons.hide_image_outlined, 'No longer available'));
    final mine = s.ownerId == ref.watch(uidProvider);
    final open = s.status == ShareStatus.accepted || (mine && s.status == ShareStatus.pending);
    if (open) {
      final items = ref.watch(shareItemsProvider(shareId)).value ?? const [];
      return _box(context, Semantics(button: true, label: 'Open ${describeShare(s.itemCount, s.albumTitle)}', child: InkWell(onTap: () => pushScreen<void>(context, ShareScreen(shareId: shareId)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(aspectRatio: s.itemCount == 1 ? (items.firstOrNull?.aspectRatio ?? 1).clamp(.8, 1.5) : 1.35, child: ShareMosaic(items: items, total: s.itemCount)),
        Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 12), child: Row(children: [
          Expanded(child: Text(describeShare(s.itemCount, s.albumTitle), style: context.type.titleSmall, maxLines: 2)),
          if (mine && s.status == ShareStatus.pending) Text('Not opened yet', style: context.type.labelSmall),
        ])),
        if (s.note != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Text(s.note!, style: context.type.bodyMedium, maxLines: 6, overflow: TextOverflow.ellipsis)),
      ]))));
    }
    if (!mine && s.status == ShareStatus.pending) return _box(context, _Invitation(s));
    return _box(context, _note(context, Icons.hide_image_outlined, switch (s.status) {
      ShareStatus.declined => mine ? 'Declined' : 'You declined ${describeShare(s.itemCount, s.albumTitle).toLowerCase()}',
      ShareStatus.revoked => mine ? 'You took this back' : 'The sender took this back',
      ShareStatus.removed => 'Removed by moderators',
      _ => 'Still sending',
    }), color: p.raised);
  }

  Widget _box(BuildContext context, Widget child, {Color? color}) => Material(color: color ?? context.palette.surface, borderRadius: BorderRadius.circular(18), clipBehavior: Clip.antiAlias, child: child);
  Widget _note(BuildContext context, IconData icon, String s) => Padding(padding: const EdgeInsets.all(14), child: Row(children: [Icon(icon, size: 20, color: context.palette.muted), const SizedBox(width: 10), Expanded(child: Text(s, style: context.type.bodySmall))]));
}

class _Invitation extends ConsumerStatefulWidget {
  const _Invitation(this.share);
  final Share share;
  @override
  ConsumerState<_Invitation> createState() => _InvitationState();
}

class _InvitationState extends ConsumerState<_Invitation> {
  bool _always = false;
  @override
  Widget build(BuildContext context) {
    final s = widget.share, name = ref.watch(profileProvider(s.ownerId)).value?.displayName ?? 'this person';
    return Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: context.palette.glaze, borderRadius: BorderRadius.circular(13)), child: Icon(s.isAlbum ? Icons.photo_album_outlined : Icons.photo_outlined, color: context.palette.onGlaze)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(describeShare(s.itemCount, s.albumTitle), style: context.type.titleMedium),
          Text([if (s.bytes > 0) formatBytes(s.bytes), 'Accept to open'].join('  ·  '), style: context.type.bodySmall),
        ])),
      ]),
      if (s.note != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.note!, style: context.type.bodyMedium)),
      const SizedBox(height: 6),
      CheckboxListTile(value: _always, onChanged: (v) => setState(() => _always = v!), dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, visualDensity: VisualDensity.compact,
          title: Text('Always accept from $name', style: context.type.bodyMedium)),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => guarded(context, () => respondToShare(context, ref, s, accept: false)), child: const Text('Decline'))),
        const SizedBox(width: 10),
        Expanded(child: BusyButton(label: 'Accept', onPressed: () => respondToShare(context, ref, s, accept: true, autoAccept: _always))),
      ]),
    ]));
  }
}

/// Up to four previews, with a count over the last when there are more.
class ShareMosaic extends StatelessWidget {
  const ShareMosaic({super.key, required this.items, required this.total});
  final List<SharedItem> items;
  final int total;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return ColoredBox(color: context.palette.raised);
    Widget cell(int i) => i >= items.length ? const SizedBox.shrink() : Stack(fit: StackFit.expand, children: [
      SharedThumb(items[i]),
      if (i == 3 && total > 4) ColoredBox(color: Colors.black54, child: Center(child: Text('+${total - 4}', style: context.type.headlineSmall!.copyWith(color: Colors.white)))),
    ]);
    const gap = SizedBox.square(dimension: grout);
    return switch (items.length) {
      1 => cell(0),
      2 => Row(children: [Expanded(child: cell(0)), gap, Expanded(child: cell(1))]),
      3 => Row(children: [Expanded(flex: 2, child: cell(0)), gap, Expanded(child: Column(children: [Expanded(child: cell(1)), gap, Expanded(child: cell(2))]))]),
      _ => Row(children: [Expanded(flex: 2, child: cell(0)), gap, Expanded(child: Column(children: [Expanded(child: cell(1)), gap, Expanded(child: cell(2)), gap, Expanded(child: cell(3))]))]),
    };
  }
}
