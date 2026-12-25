import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme_mode.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/firebase/firebase_providers.dart';
import '../../core/util/format.dart';
import '../auth/presentation/auth_providers.dart';
import '../auth/presentation/require_account.dart';
import '../backup/presentation/backup_controller.dart';
import '../backup/presentation/backup_screen.dart';
import '../backup/presentation/backup_status.dart';
import '../gallery/domain/media.dart';
import '../gallery/presentation/gallery_providers.dart';
import '../sharing/presentation/avatar.dart';
import 'account_screens.dart';
import 'legal_screens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(signedInProvider), cloud = ref.watch(cloudEnabledProvider);
    final access = ref.watch(galleryAccessProvider).value;
    final backup = describeBackup(ref.watch(backupControllerProvider));
    void open(Widget w) => pushScreen<void>(context, w);
    return Scaffold(
      appBar: AppBar(titleSpacing: Space.page, title: Text('Profile', style: context.type.headlineMedium)),
      body: ListView(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xl), children: [
        if (me != null) ...[
          Material(color: context.palette.surface, borderRadius: BorderRadius.circular(Radii.card), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => open(const EditProfileScreen()), child: Padding(padding: const EdgeInsets.all(Space.l), child: Row(children: [
            Avatar(me.profile, size: 64), const SizedBox(width: Space.l),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me.profile.displayName, style: context.type.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis), Text('@${me.profile.username}', style: context.type.bodyMedium!.copyWith(color: context.palette.muted))])),
            Icon(Icons.edit_outlined, color: context.palette.muted)])))),
          const SizedBox(height: Space.xl),
        ] else Panel(children: [Padding(padding: const EdgeInsets.all(Space.xl), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(cloud ? 'You’re using Tessera without an account' : 'Tessera is running on this device only', style: context.type.titleLarge), const SizedBox(height: Space.xs),
          Text(cloud ? 'Create one to back up and share. Everything else works without it.' : 'Backup and sharing appear once this build is connected to a Firebase project.', style: context.type.bodyMedium!.copyWith(color: context.palette.muted)),
          if (cloud) ...[const SizedBox(height: Space.l), BusyButton(label: 'Sign in or create account', onPressed: () => requireAccount(context, ref, reason: 'Back up your photos and send them to people you know.'))],
        ]))]),
        if (cloud) Panel(title: 'Cloud', children: [
          NavRow(icon: backup.icon, title: 'Backup', subtitle: backup.title, onTap: () => open(const BackupScreen())),
          if (me != null) NavRow(icon: Icons.storage_rounded, title: 'Storage', subtitle: '${formatBytes(me.account.usedBytes)} of ${formatBytes(me.account.quotaBytes)} used', onTap: () => open(const BackupScreen())),
        ]),
        Panel(title: 'App', children: [
          NavRow(icon: Icons.photo_library_outlined, title: 'Photo access', subtitle: switch (access) { GalleryAccess.full => 'All photos and videos', GalleryAccess.limited => 'Only the ones you selected', null => null, _ => 'Off' },
              onTap: () => showSheet<void>(context, (c) => _AccessSheet(access))),
          NavRow(icon: Icons.contrast_rounded, title: 'Appearance', subtitle: switch (ref.watch(themeModeProvider)) { ThemeMode.system => 'Same as device', ThemeMode.light => 'Light', ThemeMode.dark => 'Dark' }, onTap: () => showSheet<void>(context, (c) => const _ThemeSheet())),
          if (me != null) NavRow(icon: Icons.notifications_none_rounded, title: 'Notifications', onTap: () => open(const NotificationSettingsScreen())),
        ]),
        if (me != null) Panel(title: 'Account', children: [
          NavRow(icon: Icons.manage_accounts_outlined, title: 'Account and security', subtitle: me.email, onTap: () => open(const AccountScreen())),
          NavRow(icon: Icons.block_rounded, title: 'Blocked people', onTap: () => open(const BlockedScreen())),
        ]),
        Panel(title: 'About', children: [
          NavRow(icon: Icons.shield_outlined, title: 'Your privacy', onTap: () => open(const PrivacyScreen())),
          NavRow(icon: Icons.gavel_rounded, title: 'Terms and community rules', onTap: () => open(const TermsScreen())),
          NavRow(icon: Icons.info_outline_rounded, title: 'Open-source licences', onTap: () => showLicensePage(context: context, applicationName: 'Tessera')),
        ]),
        if (me != null) Center(child: TextButton(onPressed: () async {
          if (await confirm(context, title: 'Sign out?', body: 'Your library on this device stays as it is.', action: 'Sign out') && context.mounted) await guarded(context, () => signOutEverywhere(ref));
        }, child: const Text('Sign out'))),
      ]),
    );
  }
}

class _AccessSheet extends ConsumerWidget {
  const _AccessSheet(this.access);
  final GalleryAccess? access;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(galleryAccessProvider.notifier);
    return Padding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.l), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Photo access', style: context.type.headlineSmall), const SizedBox(height: Space.s),
      Text('Your device controls what Tessera can see. You can allow everything, only selected photos, or nothing.', style: context.type.bodyMedium), const SizedBox(height: Space.xl),
      if (access == GalleryAccess.limited) ...[BusyButton(label: 'Choose more photos', onPressed: () async { Navigator.pop(context); await c.manageLimited(); }), const SizedBox(height: Space.s)],
      BusyButton(label: 'Open system settings', tonal: true, onPressed: c.openSettings),
    ]));
  }
}

class _ThemeSheet extends ConsumerWidget {
  const _ThemeSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) => RadioGroup<ThemeMode>(groupValue: ref.watch(themeModeProvider), onChanged: (m) { ref.read(themeModeProvider.notifier).set(m!); Navigator.pop(context); }, child: const Column(mainAxisSize: MainAxisSize.min, children: [
    RadioListTile(value: ThemeMode.system, title: Text('Same as device')), RadioListTile(value: ThemeMode.light, title: Text('Light')), RadioListTile(value: ThemeMode.dark, title: Text('Dark')), SizedBox(height: Space.l)]));
}
