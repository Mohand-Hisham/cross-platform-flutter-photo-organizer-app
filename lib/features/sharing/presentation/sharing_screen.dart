import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import '../../auth/presentation/require_account.dart';
import '../../notifications/push_service.dart';
import '../domain/sharing.dart';
import 'avatar.dart';
import 'people.dart';
import 'person_screen.dart';
import 'share_card.dart';
import 'sharing_providers.dart';

enum _Tab { chats, received, sent }

class SharingScreen extends ConsumerStatefulWidget {
  const SharingScreen({super.key});
  @override
  ConsumerState<SharingScreen> createState() => _SharingScreenState();
}

class _SharingScreenState extends ConsumerState<SharingScreen> {
  var _tab = _Tab.chats;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(titleSpacing: Space.page, title: Text('Sharing', style: context.type.headlineMedium), actions: [
      if (ref.watch(sharingRepositoryProvider) != null) IconButton(tooltip: 'Find people', icon: const Icon(Icons.person_add_alt_rounded), onPressed: () => pushScreen<void>(context, const FindPeopleScreen())),
      const SizedBox(width: Space.s)]),
    body: AccountGate(
      icon: Icons.send_rounded, title: 'Send photos to people you know', body: 'Create an account to find friends by username and send photos and albums straight to them.',
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, Space.m), child: SizedBox(width: double.infinity, child: SegmentedButton<_Tab>(
          showSelectedIcon: false, style: SegmentedButton.styleFrom(side: BorderSide(color: context.palette.line), backgroundColor: context.palette.surface, selectedBackgroundColor: context.palette.glaze, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control))),
          segments: const [ButtonSegment(value: _Tab.chats, label: Text('Chats')), ButtonSegment(value: _Tab.received, label: Text('With me')), ButtonSegment(value: _Tab.sent, label: Text('Sent'))],
          selected: {_tab}, onSelectionChanged: (s) => setState(() => _tab = s.first)))),
        const PushPrompt(),
        Expanded(child: switch (_tab) { _Tab.chats => const _Chats(), _Tab.received => const _Received(), _Tab.sent => const _Sent() }),
      ])));
}

class FindPeopleScreen extends StatelessWidget {
  const FindPeopleScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Find people')), body: PeoplePicker(autofocus: true, onPick: (p) => context.push('/person/${p.uid}')));
}

class _Chats extends ConsumerWidget {
  const _Chats();
  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(conversationsProvider)) {
    AsyncValue(value: final l?) when l.isEmpty => EmptyState(icon: Icons.chat_bubble_outline_rounded, title: 'No conversations yet', body: 'Find someone by username and send them a photo.',
        action: BusyButton(label: 'Find people', expand: false, onPressed: () => pushScreen<void>(context, const FindPeopleScreen()))),
    AsyncValue(value: final l?) => ListView.builder(itemCount: l.length, itemBuilder: (_, i) => _ChatRow(l[i])),
    AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(conversationsProvider)),
    _ => const Loading(),
  };
}

class _ChatRow extends ConsumerWidget {
  const _ChatRow(this.c);
  final Conversation c;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(profileProvider(c.otherId)), last = c.last;
    final mine = last != null && last.senderId != c.otherId;
    final summary = last == null ? 'Say hello with a photo' : '${mine ? 'You: ' : ''}${last.isShare ? describeShare(last.count, last.albumTitle) : last.text}';
    final unread = c.unread > 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.page, vertical: 6), leading: Avatar(person.value, size: 52), onTap: () => context.push('/chat/${c.id}'),
      title: Text(person.value?.displayName ?? (person.isLoading ? '…' : 'Deleted account'), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.bodyMedium!.copyWith(color: unread ? context.palette.ink : context.palette.muted, fontWeight: unread ? FontWeight.w600 : null)),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [Text(formatWhen(last?.at), style: context.type.labelSmall), const SizedBox(height: 6), CountBadge(c.unread)]));
  }
}

class _Received extends ConsumerWidget {
  const _Received();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingSharesProvider), accepted = ref.watch(acceptedSharesProvider);
    if (accepted.hasError) return ErrorState(error: accepted.error!, onRetry: () => ref.invalidate(acceptedSharesProvider));
    final p = pending.value ?? const <Share>[], a = accepted.value;
    if (a == null) return const Loading();
    if (p.isEmpty && a.isEmpty) return const EmptyState(icon: Icons.inbox_outlined, title: 'Nothing shared with you yet', body: 'Photos and albums people send you appear here.');
    return ListView(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl), children: [
      if (p.isNotEmpty) ...[
        Text('Waiting for you', style: context.type.titleLarge), const SizedBox(height: Space.m),
        for (final s in p) Padding(padding: const EdgeInsets.only(bottom: Space.l), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 6), child: Text('From ${ref.watch(profileProvider(s.ownerId)).value?.displayName ?? '…'}', style: context.type.bodySmall)), ShareCard(shareId: s.id)])),
      ],
      if (a.isNotEmpty) ...[
        if (p.isNotEmpty) ...[Text('Accepted', style: context.type.titleLarge), const SizedBox(height: Space.m)],
        for (final s in a) Padding(padding: const EdgeInsets.only(bottom: Space.s), child: ShareRow(s, showPerson: true)),
      ],
    ]);
  }
}

class _Sent extends ConsumerWidget {
  const _Sent();
  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(sentSharesProvider)) {
    AsyncValue(value: final l?) when l.isEmpty => const EmptyState(icon: Icons.outbox_outlined, title: 'Nothing sent yet', body: 'Select photos and tap Send. You can take them back from here at any time.'),
    AsyncValue(value: final l?) => ListView.separated(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl), itemCount: l.length, separatorBuilder: (_, _) => const SizedBox(height: Space.s), itemBuilder: (_, i) => ShareRow(l[i], showPerson: true, sent: true)),
    AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(sentSharesProvider)),
    _ => const Loading(),
  };
}
