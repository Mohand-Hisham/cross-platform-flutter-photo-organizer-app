import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../auth/domain/session.dart';
import '../domain/sharing.dart';
import 'avatar.dart';
import 'sharing_providers.dart';

final _searchProvider = FutureProvider.autoDispose.family<List<Profile>, String>((ref, q) async {
  // Waits for a pause in typing; a newer query disposes this one before it reaches the network.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  if (!ref.mounted) return const [];
  return ref.watch(sharingProvider).search(q);
});

/// Finds people by username, and lists recent ones first.
class PeoplePicker extends ConsumerStatefulWidget {
  const PeoplePicker({super.key, required this.onPick, this.autofocus = false});
  final void Function(Profile) onPick;
  final bool autofocus;
  @override
  ConsumerState<PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends ConsumerState<PeoplePicker> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _text.text.trim();
    final blocked = ref.watch(blockedProvider).value ?? const {};
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.s), child: TextField(
        controller: _text, autofocus: widget.autofocus, autocorrect: false, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: 'Find someone by username', prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: q.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded), onPressed: () => setState(_text.clear))))),
      Expanded(child: q.isEmpty ? _recent(blocked) : switch (ref.watch(_searchProvider(q))) {
        AsyncValue(value: final r?, isLoading: false) => _list([for (final p in r) if (!blocked.contains(p.uid)) p], 'No one found', 'Check the spelling. Usernames start with the letters you type, and some people choose not to appear in search.'),
        AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(_searchProvider(q))),
        _ => const Loading(),
      }),
    ]);
  }

  Widget _recent(Set<String> blocked) {
    final convos = ref.watch(conversationsProvider).value ?? const <Conversation>[];
    final people = [for (final c in convos) if (!blocked.contains(c.otherId)) ?ref.watch(profileProvider(c.otherId)).value];
    return _list(people, 'Find people on Tessera', 'Type the username of someone you know to send them photos.');
  }

  Widget _list(List<Profile> people, String title, String body) => people.isEmpty ? EmptyState(icon: Icons.person_search_rounded, title: title, body: body)
      : ListView.builder(itemCount: people.length, itemBuilder: (_, i) => PersonRow(people[i], onTap: () => widget.onPick(people[i])));
}

class PersonRow extends StatelessWidget {
  const PersonRow(this.profile, {super.key, this.onTap, this.trailing});
  final Profile profile;
  final VoidCallback? onTap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: Space.page, vertical: 4), leading: Avatar(profile), title: Text(profile.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text('@${profile.username}'), trailing: trailing, onTap: onTap);
}
