import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../gallery/presentation/media_picker.dart';
import '../domain/sharing.dart';
import 'send_screen.dart';
import 'share_card.dart';
import 'sharing_providers.dart';

/// The conversation on screen, so its pushes don't also show a banner.
final openChatProvider = NotifierProvider<OpenChat, String?>(OpenChat.new);

class OpenChat extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late final OpenChat _open = ref.read(openChatProvider.notifier);
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(Future.microtask(() => _open.set(widget.id)));
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) {
        final n = ref.read(messagesProvider(widget.id)).value?.length ?? 0;
        if (n >= ref.read(messageLimitProvider(widget.id))) ref.read(messageLimitProvider(widget.id).notifier).more();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (_visible) _read(ref.read(conversationProvider(widget.id)).value);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(Future.microtask(() => _open.set(null)));
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _read(Conversation? c) {
    if (c != null && c.unread > 0 && _visible) unawaited(ref.read(sharingProvider).markRead(c.id).catchError((_) {}));
  }

  void _sendText() {
    final s = _text.text.trim();
    if (s.isEmpty) return;
    _text.clear();
    setState(() {});
    unawaited(guarded(context, () => ref.read(sharingProvider).sendText(widget.id, s)));
  }

  Future<void> _sendPhotos(Conversation c) async {
    final person = ref.read(profileProvider(c.otherId)).value;
    if (person == null) return;
    final items = await pickMedia(context, title: 'Send to ${person.displayName}', action: 'Next');
    if (items == null || !mounted) return;
    await openSend(context, ref, items, to: person);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(conversationProvider(widget.id), (_, n) => _read(n.value), onError: (_, _) {});
    final convo = ref.watch(conversationProvider(widget.id));
    final messages = ref.watch(messagesProvider(widget.id));
    final jobs = [for (final j in ref.watch(outboxProvider)) if (j.conversationId == widget.id) j].reversed.toList();
    final c = convo.value;
    if (c == null) return Scaffold(appBar: AppBar(), body: convo.isLoading ? const Loading() : convo.hasError ? ErrorState(error: convo.error!, onRetry: () => ref.invalidate(conversationProvider(widget.id))) : const EmptyState(icon: Icons.chat_bubble_outline_rounded, title: 'Conversation not found', body: 'The other person may have deleted their account.'));
    final person = ref.watch(profileProvider(c.otherId)).value;
    final list = messages.value ?? const <Message>[];
    final me = ref.watch(uidProvider);
    final lastMine = list.where((m) => m.senderId == me).firstOrNull;

    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: InkWell(onTap: person == null ? null : () => context.push('/person/${c.otherId}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: PersonTitle(person))), actions: [
        IconButton(tooltip: 'Shared media', icon: const Icon(Icons.photo_library_outlined), onPressed: () => pushScreen<void>(context, SharedMediaScreen(id: widget.id)))]),
      body: Column(children: [
        Expanded(child: messages.hasError && list.isEmpty ? ErrorState(error: messages.error!, onRetry: () => ref.invalidate(messagesProvider(widget.id)))
          : messages.isLoading && list.isEmpty ? const Loading()
          : list.isEmpty && jobs.isEmpty ? EmptyState(icon: Icons.photo_outlined, title: 'Send the first photo', body: 'Photos you share with ${person?.displayName ?? 'this person'} appear here.')
          : ListView.builder(
              controller: _scroll, reverse: true, padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m), itemCount: jobs.length + list.length,
              itemBuilder: (context, i) {
                if (i < jobs.length) return _bubble(true, _JobCard(jobs[i]));
                final k = i - jobs.length, m = list[k];
                final older = k + 1 < list.length ? list[k + 1] : null;
                final at = m.createdAt ?? DateTime.now();
                final newDay = older == null || dayOf(older.createdAt ?? at) != dayOf(at);
                return Column(children: [
                  if (newDay) Padding(padding: const EdgeInsets.symmetric(vertical: Space.l), child: Text(formatDay(at), style: context.type.labelSmall)),
                  _message(context, m, m.senderId == me, status: m.id == lastMine?.id ? m.delivery(c) : null),
                ]);
              })),
        if (c.blocked) Container(width: double.infinity, color: context.palette.surface, child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(Space.l), child: Text('You can’t send anything in this conversation.', textAlign: TextAlign.center, style: context.type.bodySmall))))
        else _composer(c),
      ]),
    );
  }

  Widget _bubble(bool mine, Widget child) => Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 3), child: ConstrainedBox(constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width * .78).clamp(0, 420)), child: child)));

  Widget _message(BuildContext context, Message m, bool mine, {DeliveryState? status}) {
    final p = context.palette;
    final text = m.text == null || m.text!.isEmpty ? null : GestureDetector(
      onLongPress: () => _options(m, mine),
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: mine ? p.cobalt : p.surface, borderRadius: BorderRadius.circular(18)),
          child: Text(m.text!, style: context.type.bodyMedium!.copyWith(color: mine ? p.onCobalt : p.ink))));
    final time = '${m.createdAt == null ? '' : formatWhen(m.createdAt, now: m.createdAt)}${status == null ? '' : '  ·  ${switch (status) { DeliveryState.sending => 'Sending', DeliveryState.sent => 'Sent', DeliveryState.delivered => 'Delivered', DeliveryState.read => 'Seen' }}'}';
    return _bubble(mine, Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
      if (m.isShare) ShareCard(shareId: m.shareId!, count: m.count, albumTitle: m.albumTitle),
      if (m.isShare && text != null) const SizedBox(height: 4),
      ?text,
      Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 2), child: Text(time, style: context.type.labelSmall)),
    ]));
  }

  Future<void> _options(Message m, bool mine) => showSheet<void>(context, (c) => Column(mainAxisSize: MainAxisSize.min, children: [
    ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Copy'), onTap: () {
      unawaited(Clipboard.setData(ClipboardData(text: m.text!)));
      Navigator.pop(c);
    }),
    if (mine && !m.isShare) ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Delete for both of you'), onTap: () {
      Navigator.pop(c);
      unawaited(guarded(context, () => ref.read(sharingProvider).deleteText(widget.id, m.id)));
    }),
  ]));

  Widget _composer(Conversation c) => ColoredBox(color: context.palette.surface, child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(Space.s, Space.s, Space.s, Space.s), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
    IconButton.filled(tooltip: 'Send photos', iconSize: 24, style: IconButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control))), icon: const Icon(Icons.add_photo_alternate_outlined), onPressed: () => _sendPhotos(c)),
    const SizedBox(width: Space.s),
    Expanded(child: TextField(controller: _text, minLines: 1, maxLines: 5, maxLength: 1000, textCapitalization: TextCapitalization.sentences, onChanged: (_) => setState(() {}), decoration: InputDecoration(hintText: 'Write a note', counterText: '', fillColor: context.palette.ground, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13)))),
    IconButton(tooltip: 'Send', iconSize: 24, constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: Icon(Icons.arrow_upward_rounded, color: _text.text.trim().isEmpty ? context.palette.muted : context.palette.cobalt), onPressed: _text.text.trim().isEmpty ? null : _sendText),
  ]))));
}

class _JobCard extends ConsumerWidget {
  const _JobCard(this.job);
  final SendJob job;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outbox = ref.read(outboxProvider.notifier);
    return Material(color: context.palette.surface, borderRadius: BorderRadius.circular(18), child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 8, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(job.error == null ? 'Sending ${plural(job.items.length, 'item')}' : 'Not sent', style: context.type.titleSmall!.copyWith(color: job.error == null ? null : context.palette.danger)),
      const SizedBox(height: 8),
      if (job.error == null) Padding(padding: const EdgeInsets.only(right: 8), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: job.fraction == 0 ? null : job.fraction, minHeight: 6, semanticsLabel: 'Upload progress')))
      else Text(job.error!, style: context.type.bodySmall),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(onPressed: () => guarded(context, () => outbox.discard(job)), child: Text(job.error == null ? 'Cancel' : 'Discard')),
        if (job.error != null) TextButton(onPressed: () => outbox.retry(job), child: const Text('Try again')),
      ]),
    ])));
  }
}

/// Everything two people have sent each other.
class SharedMediaScreen extends ConsumerWidget {
  const SharedMediaScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(messagesProvider(id)).value ?? const <Message>[];
    final shares = [for (final m in messages) if (m.isShare) m.shareId!];
    return Scaffold(appBar: AppBar(title: const Text('Shared media')), body: shares.isEmpty
        ? const EmptyState(icon: Icons.photo_library_outlined, title: 'No photos yet', body: 'Photos sent in this conversation collect here.')
        : ListView.separated(padding: const EdgeInsets.all(Space.page), itemCount: shares.length, separatorBuilder: (_, _) => const SizedBox(height: Space.m), itemBuilder: (_, i) => ShareCard(shareId: shares[i])));
  }
}
