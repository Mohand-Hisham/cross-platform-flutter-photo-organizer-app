import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../gallery/presentation/media_picker.dart';
import '../domain/sharing.dart';
import 'avatar.dart';
import 'report_sheet.dart';
import 'send_screen.dart';
import 'share_card.dart';
import 'share_screen.dart';
import 'sharing_providers.dart';

/// Another person's profile: send photos, see what has been shared, and safety controls.
class PersonScreen extends ConsumerWidget {
  const PersonScreen({super.key, required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(profileProvider(uid));
    final p = person.value;
    if (p == null) return Scaffold(appBar: AppBar(), body: person.isLoading ? const Loading() : const EmptyState(icon: Icons.person_off_outlined, title: 'Account not found', body: 'This person may have deleted their account.'));
    final blocked = ref.watch(blockedProvider).value?.contains(uid) ?? false;
    final trusted = ref.watch(trustedProvider).value?.contains(uid) ?? false;
    final repo = ref.read(sharingProvider);
    final shares = [for (final s in ref.watch(acceptedSharesProvider).value ?? const <Share>[]) if (s.ownerId == uid) s];

    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl), children: [
        Center(child: Avatar(p, size: 96)), const SizedBox(height: Space.m),
        Text(p.displayName, style: context.type.headlineMedium, textAlign: TextAlign.center),
        Text('@${p.username}', style: context.type.bodyMedium!.copyWith(color: context.palette.muted), textAlign: TextAlign.center),
        const SizedBox(height: Space.xl),
        if (!blocked) Row(children: [
          Expanded(child: BusyButton(label: 'Send photos', icon: Icons.send_rounded, onPressed: () async {
            final items = await pickMedia(context, title: 'Send to ${p.displayName}', action: 'Next');
            if (items != null && context.mounted) await openSend(context, ref, items, to: p);
          })),
          const SizedBox(width: Space.m),
          Expanded(child: BusyButton(label: 'Message', icon: Icons.chat_bubble_outline_rounded, tonal: true, onPressed: () async {
            final cid = await repo.openConversation(uid);
            if (context.mounted) await context.push('/chat/$cid');
          })),
        ]),
        const SizedBox(height: Space.xl),
        if (shares.isNotEmpty) ...[
          Text('Shared with you', style: context.type.titleLarge), const SizedBox(height: Space.m),
          for (final s in shares) Padding(padding: const EdgeInsets.only(bottom: Space.s), child: ShareRow(s)),
          const SizedBox(height: Space.l),
        ],
        Panel(children: [
          if (trusted) NavRow(icon: Icons.done_all_rounded, title: 'Photos are accepted automatically', subtitle: 'Tap to ask every time instead', onTap: () => guarded(context, () => repo.stopTrusting(uid))),
          NavRow(icon: Icons.block_rounded, danger: !blocked, title: blocked ? 'Unblock' : 'Block', subtitle: blocked ? 'They can’t message or send you photos' : null, onTap: () async {
            if (blocked) return guarded(context, () => repo.setBlocked(uid, false));
            if (await confirm(context, title: 'Block ${p.displayName}?', body: 'They won’t be able to message you or send you photos. We won’t tell them.', action: 'Block', danger: true) && context.mounted) {
              await guarded(context, () => repo.setBlocked(uid, true));
            }
          }),
          NavRow(icon: Icons.flag_outlined, danger: true, title: 'Report', onTap: () => showReport(context, type: 'user', id: uid, name: p.displayName)),
        ]),
      ]),
    );
  }
}

/// One share in a list.
class ShareRow extends ConsumerWidget {
  const ShareRow(this.share, {super.key, this.showPerson = false, this.sent = false});
  final Share share;
  final bool showPerson, sent;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = share.status == ShareStatus.accepted || (sent && share.status == ShareStatus.pending);
    final first = open ? ref.watch(shareItemsProvider(share.id)).value?.firstOrNull : null;
    final person = showPerson ? ref.watch(profileProvider(sent ? share.recipientId : share.ownerId)).value?.displayName : null;
    final status = !sent ? null : switch (share.status) { ShareStatus.pending => 'Waiting', ShareStatus.accepted => 'Accepted', ShareStatus.declined => 'Declined', ShareStatus.revoked => 'Taken back', _ => 'Removed' };
    return Material(color: context.palette.surface, borderRadius: BorderRadius.circular(Radii.control), clipBehavior: Clip.antiAlias, child: InkWell(
      onTap: open ? () => pushScreen<void>(context, ShareScreen(shareId: share.id)) : null,
      child: Row(children: [
        SizedBox.square(dimension: 76, child: first == null ? ColoredBox(color: context.palette.raised, child: Icon(share.isAlbum ? Icons.photo_album_outlined : Icons.photo_outlined, color: context.palette.muted)) : SharedThumb(first)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(share.albumTitle ?? describeShare(share.itemCount, null), style: context.type.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text([if (person != null) sent ? 'To $person' : 'From $person', ?status].join('  ·  '), style: context.type.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ])),
        const SizedBox(width: 12),
      ])));
  }
}
