import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/util/format.dart';
import 'admin_models.dart';
import 'admin_providers.dart';
import 'admin_shell.dart';

String _date(DateTime? d) => d == null ? 'Never' : DateFormat('d MMM y').format(d);

class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});
  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  late final _search = TextEditingController(text: ref.read(userQueryProvider).text);
  Timer? _debounce;
  String? _selected;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _typed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => ref.read(userQueryProvider.notifier).search(v));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(userListProvider), query = ref.watch(userQueryProvider);
    final selected = list.value?.users.where((u) => u.uid == _selected).firstOrNull;
    return SplitView(
      onClose: () => setState(() => _selected = null),
      placeholder: const EmptyState(icon: Icons.person_search_rounded, title: 'Choose someone', body: 'Their account details appear here. Their photos, backups and conversations never do.'),
      detail: selected == null ? null : UserDetail(selected, key: ValueKey(selected.uid)),
      list: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageHeading('Users'),
          TextField(
            controller: _search, onChanged: _typed, textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Username, or a full email address', prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty ? null : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close_rounded), onPressed: () {
                _search.clear();
                _typed('');
              }))),
          const SizedBox(height: Space.m),
          Wrap(spacing: Space.s, children: [
            for (final (status, label) in const [(null, 'Everyone'), ('active', 'Active'), ('suspended', 'Suspended')])
              ChoiceChip(label: Text(label), selected: query.status == status, onSelected: (_) => ref.read(userQueryProvider.notifier).filter(status)),
          ]),
          const SizedBox(height: Space.m),
          Expanded(child: switch (list) {
            AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(userListProvider)),
            AsyncData(:final value) when value.users.isEmpty => EmptyState(
              icon: Icons.search_off_rounded, title: 'Nobody found',
              body: query.text.isEmpty ? 'No accounts match this filter.' : 'Try the start of a username, or the whole email address.'),
            AsyncData(:final value) => ListView(padding: const EdgeInsets.only(bottom: Space.xl), children: [
              for (final u in value.users) _UserRow(u, selected: u.uid == _selected, onTap: () => setState(() => _selected = u.uid)),
              if (value.cursor != null) Padding(padding: const EdgeInsets.only(top: Space.s), child: BusyButton(label: 'Show more', tonal: true, onPressed: ref.read(userListProvider.notifier).loadMore)),
            ]),
            _ => const Loading(),
          }),
        ]),
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow(this.user, {required this.selected, required this.onTap});
  final AdminUser user;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListCard(selected: selected, onTap: onTap, child: Row(children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(user.name, style: context.type.titleMedium, overflow: TextOverflow.ellipsis),
      Text([if (user.username != null) '@${user.username}', ?user.email].join('  ·  '), style: context.type.bodySmall, overflow: TextOverflow.ellipsis),
    ])),
    const SizedBox(width: Space.s),
    if (user.suspended) const Tag('Suspended', icon: Icons.block_rounded, danger: true)
    else if (user.role != null) Tag(user.role!.label, icon: Icons.shield_outlined)
    else Text(formatBytes(user.usedBytes), style: context.type.bodySmall),
  ]));
}

class UserDetail extends ConsumerWidget {
  const UserDetail(this.user, {super.key});
  final AdminUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    final users = ref.read(userListProvider.notifier);
    final self = me.uid == user.uid;
    // Mirrors the server's rule: moderators can't act on other staff.
    final canModerate = !self && (me.isAdmin || user.role == null);
    final share = user.quotaBytes == 0 ? 0.0 : (user.usedBytes / user.quotaBytes).clamp(0.0, 1.0);

    Future<void> status(bool suspend) async {
      final why = await askReason(context,
          title: suspend ? 'Suspend ${user.name}?' : 'Restore ${user.name}?',
          body: suspend ? 'They are signed out everywhere and can’t sign in, send photos or be found. Nothing is deleted.' : 'They can sign in, share and be found again.',
          action: suspend ? 'Suspend' : 'Restore', danger: suspend);
      if (why == null || !context.mounted) return;
      await guarded(context, () => users.setSuspended(user, suspend, why), done: suspend ? '${user.name} is suspended.' : '${user.name} is restored.');
    }

    Future<void> role() async {
      final next = await showDialog<(StaffRole?,)>(context: context, builder: (c) => SimpleDialog(title: Text('Role for ${user.name}'), children: [
        for (final (r, body) in const [
          (null, 'No access to this console.'),
          (StaffRole.moderator, 'Reviews reports and suspends accounts.'),
          (StaffRole.admin, 'Everything, including roles, storage, deletion and the audit log.'),
        ])
          ListTile(
            leading: Icon(r == user.role ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: context.palette.cobalt),
            title: Text(r?.label ?? 'Not staff'), subtitle: Text(body), onTap: () => Navigator.pop(c, (r,))),
      ]));
      if (next == null || next.$1 == user.role || !context.mounted) return;
      await guarded(context, () => users.setRole(user, next.$1), done: 'Role changed. They need to sign in again.');
    }

    Future<void> quota() async {
      final text = await askText(context, title: 'Storage for ${user.name}, in GB', action: 'Save', initial: '${user.quotaBytes ~/ (1024 * 1024 * 1024)}', hint: 'For example, 10', max: 5);
      if (text == null || !context.mounted) return;
      final gb = int.tryParse(text);
      if (gb == null || gb < 0 || gb > 10000) return showNotice(context, 'Enter a whole number from 0 to 10,000.');
      await guarded(context, () => users.setQuota(user, gb), done: 'Storage set to $gb GB.');
    }

    Future<void> remove() async {
      final ok = await confirmTyped(context,
          title: 'Delete ${user.name} for good?',
          body: 'This erases their account, private backup, shares and conversations. It can’t be undone. Type ${user.username ?? 'DELETE'} to confirm.',
          action: 'Delete account', phrase: user.username ?? 'DELETE');
      if (!ok || !context.mounted) return;
      final m = ScaffoldMessenger.of(context);
      await guarded(context, () async {
        await users.delete(user);
        m.showSnackBar(SnackBar(content: Text('${user.name} was deleted.')));
      });
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(user.name, style: context.type.headlineMedium)),
        const SizedBox(height: Space.s),
        Wrap(spacing: Space.s, runSpacing: Space.s, children: [
          if (user.suspended) const Tag('Suspended', icon: Icons.block_rounded, danger: true) else const Tag('Active', icon: Icons.check_circle_outline_rounded, quiet: true),
          if (user.role != null) Tag(user.role!.label, icon: Icons.shield_outlined),
          if (self) const Tag('This is you', quiet: true),
        ]),
        const SizedBox(height: Space.xl),
        Panel(title: 'Account', children: [
          if (user.username != null) Fact('Username', '@${user.username}', copyable: true),
          Fact('Email', user.email ?? 'None', copyable: true),
          Fact('Joined', _date(user.createdAt)),
          Fact('Last active', _date(user.lastActiveAt)),
          Fact('User ID', user.uid, copyable: true),
        ]),
        Panel(
          title: 'Storage',
          footnote: 'You can see how much is stored, but never what. Photos, private backups and conversations can’t be opened from this console.',
          children: [Padding(padding: const EdgeInsets.all(Space.l), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${formatBytes(user.usedBytes)} of ${formatBytes(user.quotaBytes)}', style: context.type.titleMedium),
            const SizedBox(height: Space.s),
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: share, minHeight: 8)),
            const SizedBox(height: Space.s),
            Text(plural(user.mediaCount, 'item'), style: context.type.bodySmall),
          ]))]),
        if (self) Text('You can’t change your own account here.', style: context.type.bodySmall)
        else if (!canModerate) Text('Only an admin can change another staff member.', style: context.type.bodySmall)
        else Panel(title: 'Actions', children: [
          if (user.suspended) NavRow(icon: Icons.lock_open_rounded, title: 'Restore account', onTap: () => status(false))
          else NavRow(icon: Icons.block_rounded, title: 'Suspend account', subtitle: 'Reversible', onTap: () => status(true)),
          if (me.isAdmin) ...[
            NavRow(icon: Icons.shield_outlined, title: 'Change role', subtitle: user.role?.label ?? 'Not staff', onTap: role),
            NavRow(icon: Icons.sd_storage_outlined, title: 'Change storage limit', subtitle: formatBytes(user.quotaBytes), onTap: quota),
            NavRow(icon: Icons.delete_outline_rounded, title: 'Delete account', danger: true, onTap: remove),
          ],
        ]),
      ]),
    );
  }
}
