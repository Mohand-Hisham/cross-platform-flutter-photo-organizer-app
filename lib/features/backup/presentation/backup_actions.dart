import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../auth/domain/session.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/require_account.dart';
import '../../gallery/domain/media.dart';
import 'backup_controller.dart';

/// Backs up chosen items, asking for consent first if backup has never been turned on.
Future<bool> backUpSelected(BuildContext context, WidgetRef ref, List<MediaItem> items) async {
  if (!await requireAccount(context, ref, reason: 'Sign in to keep a private copy of your photos in the cloud.') || !context.mounted) return false;
  final account = ref.read(signedInProvider)!.account;
  if (!account.backup.enabled) {
    final scope = await showBackupConsent(context, only: BackupScope.selected);
    if (scope == null) return false;
    await ref.read(authRepositoryProvider).setBackup(account.backup.copyWith(enabled: true, scope: scope), consented: true);
    // The controller restarts when the setting arrives.
    for (var i = 0; i < 40 && ref.read(backupControllerProvider).phase == BackupPhase.off; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  ref.read(backupControllerProvider.notifier).enqueue(items);
  if (context.mounted) showNotice(context, 'Backing up. Keep Tessera open until it finishes.');
  return true;
}

/// Explicit consent. Nothing uploads for backup without passing through here.
Future<BackupScope?> showBackupConsent(BuildContext context, {BackupScope? only}) => showSheet<BackupScope>(context, (c) => _Consent(only));

class _Consent extends StatefulWidget {
  const _Consent(this.only);
  final BackupScope? only;
  @override
  State<_Consent> createState() => _ConsentState();
}

class _ConsentState extends State<_Consent> {
  late var _scope = widget.only ?? BackupScope.selected;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.l), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('Turn on cloud backup?', style: context.type.headlineSmall), const SizedBox(height: Space.s),
    Text('Tessera will upload the original files, including details such as where they were taken, to your private storage. Only your account can open them in Tessera; app administrators and moderators can’t. You can turn this off or delete the copies at any time.', style: context.type.bodyMedium), const SizedBox(height: Space.l),
    if (widget.only == null) Panel(children: [RadioGroup<BackupScope>(groupValue: _scope, onChanged: (v) => setState(() => _scope = v!), child: const Column(children: [
      RadioListTile(value: BackupScope.selected, title: Text('Only what I choose'), subtitle: Text('Select photos and tap Back up now')),
      RadioListTile(value: BackupScope.all, title: Text('My whole library'), subtitle: Text('Everything Tessera can see, and new photos too')),
    ]))]),
    BusyButton(label: 'Turn on backup', onPressed: () => Navigator.pop(context, _scope)),
    Center(child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now'))),
  ]));
}
