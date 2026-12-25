import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import 'admin_models.dart';
import 'admin_providers.dart';
import 'admin_shell.dart';

/// "@name", falling back to something honest when the account is gone.
class PersonName extends ConsumerWidget {
  const PersonName(this.uid, {super.key, this.style});
  final String uid;
  final TextStyle? style;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (uid == 'grant-admin-script') return Text('Setup script', style: style);
    return Text(switch (ref.watch(personProvider(uid))) {
      AsyncData(value: final p?) => '${p.displayName} (@${p.username})',
      AsyncData() => 'Deleted account',
      AsyncError() => 'Unknown account',
      _ => '…',
    }, style: style, overflow: TextOverflow.ellipsis);
  }
}

class AuditLogPage extends ConsumerWidget {
  const AuditLogPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, 0),
    child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: Column(children: [
      PageHeading('Audit log', subtitle: 'Every staff action, newest first. Entries can’t be edited.', actions: [
        IconButton(tooltip: 'Refresh', onPressed: () => ref.invalidate(auditProvider), icon: const Icon(Icons.refresh_rounded)),
      ]),
      Expanded(child: switch (ref.watch(auditProvider)) {
        AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(auditProvider)),
        AsyncData(:final value) when value.entries.isEmpty => const EmptyState(icon: Icons.receipt_long_rounded, title: 'Nothing yet', body: 'Staff actions will be listed here.'),
        AsyncData(:final value) => ListView.separated(
          padding: const EdgeInsets.only(bottom: Space.xl), itemCount: value.entries.length + (value.last == null ? 0 : 1), separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (_, i) => i == value.entries.length
              ? Padding(padding: const EdgeInsets.only(top: Space.m), child: BusyButton(label: 'Show older', tonal: true, onPressed: ref.read(auditProvider.notifier).loadMore))
              : _Entry(value.entries[i])),
        _ => const Loading(),
      }),
    ]))),
  );
}

class _Entry extends StatelessWidget {
  const _Entry(this.e);
  final AuditEntry e;
  @override
  Widget build(BuildContext context) {
    final note = e.detail['note'] as String?, muted = context.type.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.label, style: context.type.titleMedium),
          if (e.subjectUid != null) PersonName(e.subjectUid!, style: context.type.bodyMedium),
          if (note != null && note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('“$note”', style: context.type.bodyMedium!.copyWith(color: context.palette.muted))),
        ])),
        const SizedBox(width: Space.l),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(e.at == null ? '' : DateFormat('d MMM y, HH:mm').format(e.at!), style: muted), PersonName(e.actorId, style: muted),
        ])),
      ]),
    );
  }
}
