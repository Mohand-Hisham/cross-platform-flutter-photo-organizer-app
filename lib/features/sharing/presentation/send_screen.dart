import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/failure.dart';
import '../../../core/util/format.dart';
import '../../auth/domain/session.dart';
import '../../auth/presentation/require_account.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/media_actions.dart';
import '../domain/sharing.dart';
import 'avatar.dart';
import 'people.dart';
import 'sharing_providers.dart';

/// Opens the send flow, signing in first if needed. True once something was sent.
Future<bool> openSend(BuildContext context, WidgetRef ref, List<MediaItem> items, {String? albumTitle, Profile? to}) async {
  if (items.length > 100) throw const AppFailure('You can send up to 100 items at a time.');
  if (!await requireAccount(context, ref, reason: 'Sign in to send photos to other people on Tessera.') || !context.mounted) return false;
  return await pushScreen<bool>(context, SendScreen(items: items, albumTitle: albumTitle, to: to), modal: true) ?? false;
}

class SendScreen extends ConsumerStatefulWidget {
  const SendScreen({super.key, required this.items, this.albumTitle, this.to});
  final List<MediaItem> items;
  final String? albumTitle;
  final Profile? to;
  @override
  ConsumerState<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends ConsumerState<SendScreen> {
  late Profile? _to = widget.to;
  final _note = TextEditingController();
  var _quality = SendQuality.optimised;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final cid = await ref.read(outboxProvider.notifier).send(recipientId: _to!.uid, items: widget.items, quality: _quality, albumTitle: widget.albumTitle,
        note: _note.text.trim().isEmpty ? null : _note.text.trim());
    if (!mounted) return;
    final router = GoRouter.of(context);
    Navigator.pop(context, true);
    // Leaves the viewer or album underneath, and lands in the conversation where progress shows.
    router.go('/sharing');
    await router.push('/chat/$cid');
  }

  @override
  Widget build(BuildContext context) {
    final to = _to, n = widget.items.length;
    final photos = widget.items.where((m) => !m.isVideo).length;
    final what = widget.albumTitle != null ? '“${widget.albumTitle}”' : n == photos ? plural(n, 'photo') : photos == 0 ? plural(n, 'video') : plural(n, 'item');
    return Scaffold(
      appBar: AppBar(leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context, false)), title: Text(to == null ? 'Send $what to' : 'Send $what')),
      body: to == null ? Column(children: [
        MediaStrip(widget.items), const SizedBox(height: Space.s),
        Expanded(child: PeoplePicker(onPick: (p) => setState(() => _to = p))),
      ]) : ListView(children: [
        MediaStrip(widget.items, height: 150),
        PersonRow(to, trailing: widget.to != null ? null : TextButton(onPressed: () => setState(() => _to = null), child: const Text('Change'))),
        Padding(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: _note, maxLength: 500, minLines: 1, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Add a note', counterText: '')),
          const SizedBox(height: Space.l),
          if (photos > 0) Panel(children: [
            RadioGroup<SendQuality>(groupValue: _quality, onChanged: (v) => setState(() => _quality = v!), child: const Column(children: [
              RadioListTile(value: SendQuality.optimised, title: Text('Optimised'), subtitle: Text('Quick to send. Location and camera details are removed.')),
              RadioListTile(value: SendQuality.original, title: Text('Original'), subtitle: Text('The exact file, including where it was taken.')),
            ])),
          ]),
          Text('${to.displayName} can see these after accepting. The copies stay in Tessera’s cloud until one of you removes them.', style: context.type.bodySmall),
          const SizedBox(height: Space.xl),
        ])),
      ]),
      bottomNavigationBar: to == null ? null : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m), child: BusyButton(label: 'Send to ${to.displayName}', icon: Icons.send_rounded, onPressed: _send))),
    );
  }
}

/// The small header used for a person in chats.
class PersonTitle extends StatelessWidget {
  const PersonTitle(this.profile, {super.key});
  final Profile? profile;
  @override
  Widget build(BuildContext context) => Row(children: [
    Avatar(profile, size: 36), const SizedBox(width: 10),
    Expanded(child: Text(profile?.displayName ?? 'Deleted account', style: context.type.titleMedium, overflow: TextOverflow.ellipsis)),
  ]);
}
