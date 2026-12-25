import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import '../../auth/domain/session.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/require_account.dart';
import 'backup_actions.dart';
import 'backup_controller.dart';
import 'backup_status.dart';
import 'cloud_library_screen.dart';

class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Backup')),
    body: const AccountGate(icon: Icons.cloud_outlined, title: 'Keep a private copy', body: 'Sign in to back up photos in original quality and reach them from any device.', child: _Settings()));
}

class _Settings extends ConsumerWidget {
  const _Settings();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(signedInProvider)?.account;
    if (a == null) return const Loading();
    final b = a.backup, state = ref.watch(backupControllerProvider), d = describeBackup(state), auth = ref.read(authRepositoryProvider);
    void save(BackupSettings s) => guarded(context, () => auth.setBackup(s));
    return ListView(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xl), children: [
      Panel(footnote: b.enabled ? 'Uploads run while Tessera is open. If they’re interrupted, they continue next time.' : null, children: [
        SwitchListTile(value: b.enabled, title: const Text('Back up to the cloud'), subtitle: const Text('Original quality, private to you'), onChanged: (on) async {
          if (!on) return save(b.copyWith(enabled: false));
          final scope = await showBackupConsent(context);
          if (scope != null && context.mounted) await guarded(context, () => auth.setBackup(b.copyWith(enabled: true, scope: scope), consented: true));
        }),
        if (b.enabled) Padding(padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m), child: Row(children: [
          Icon(d.icon, color: context.palette.muted), const SizedBox(width: Space.l),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.title, style: context.type.titleSmall),
            if (d.body != null) Text(d.body!, style: context.type.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (state.phase == BackupPhase.uploading) Padding(padding: const EdgeInsets.only(top: 8, right: 12), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: state.progress.overall, minHeight: 6))),
          ])),
          if (state.running) TextButton(onPressed: ref.read(backupControllerProvider.notifier).pause, child: const Text('Pause'))
          else if (state.phase == BackupPhase.failed || state.phase == BackupPhase.idle) TextButton(onPressed: ref.read(backupControllerProvider.notifier).retry, child: Text(state.phase == BackupPhase.failed ? 'Try again' : 'Check now')),
        ])),
      ]),
      if (b.enabled) Panel(title: 'What to back up', children: [
        RadioGroup<BackupScope>(groupValue: b.scope, onChanged: (v) => save(b.copyWith(scope: v)), child: const Column(children: [
          RadioListTile(value: BackupScope.selected, title: Text('Only what I choose'), subtitle: Text('Select photos and tap Back up now')),
          RadioListTile(value: BackupScope.all, title: Text('My whole library'), subtitle: Text('Everything Tessera can see, and new photos too')),
        ])),
        if (b.scope == BackupScope.all) SwitchListTile(value: b.videos, title: const Text('Include videos'), onChanged: (v) => save(b.copyWith(videos: v))),
        SwitchListTile(value: b.wifiOnly, title: const Text('Wi‑Fi only'), onChanged: (v) => save(b.copyWith(wifiOnly: v))),
      ]),
      StorageMeter(a),
      Panel(footnote: 'Turning backup off keeps what’s already uploaded. Delete it from here if you don’t want it.', children: [NavRow(icon: Icons.cloud_outlined, title: 'Backed-up photos', subtitle: 'View, download or delete cloud copies', onTap: () => pushScreen<void>(context, const CloudLibraryScreen()))]),
    ]);
  }
}

class StorageMeter extends StatelessWidget {
  const StorageMeter(this.account, {super.key});
  final Account account;
  @override
  Widget build(BuildContext context) {
    final f = account.quotaBytes == 0 ? 0.0 : (account.usedBytes / account.quotaBytes).clamp(0.0, 1.0);
    return Panel(children: [Padding(padding: const EdgeInsets.all(Space.l), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text('Cloud storage', style: context.type.titleMedium)), Text('${formatBytes(account.usedBytes)} of ${formatBytes(account.quotaBytes)}', style: context.type.bodySmall)]),
      const SizedBox(height: Space.m),
      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: f, minHeight: 8, color: f > .9 ? context.palette.danger : null, semanticsLabel: 'Storage used')),
      const SizedBox(height: Space.s), Text('${plural(account.mediaCount, 'item')} backed up', style: context.type.bodySmall),
    ]))]);
  }
}
