import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../auth/presentation/auth_providers.dart';
import '../auth/presentation/auth_screens.dart';
import '../gallery/presentation/gallery_providers.dart';
import '../gallery/presentation/media_picker.dart';
import '../notifications/push_service.dart';
import '../sharing/presentation/avatar.dart';
import '../sharing/presentation/people.dart';
import '../sharing/presentation/sharing_providers.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: ref.read(signedInProvider)?.profile.displayName);
  late final _username = TextEditingController(text: ref.read(signedInProvider)?.profile.username);
  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _picture() async {
    final items = await pickMedia(context, title: 'Profile picture', max: 1, photosOnly: true);
    if (items == null || !mounted) return;
    await guarded(context, () async {
      final jpeg = await ref.read(galleryRepositoryProvider).jpeg(items.first, maxSide: 640, quality: 85);
      await ref.read(authRepositoryProvider).setAvatar(jpeg, ref.read(signedInProvider)!.profile.avatarVersion);
    }, done: 'Picture updated.');
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final auth = ref.read(authRepositoryProvider), p = ref.read(signedInProvider)!.profile;
    if (_username.text != p.username) await auth.changeUsername(_username.text);
    if (_name.text.trim() != p.displayName) await auth.setDisplayName(_name.text);
    if (mounted) {
      showNotice(context, 'Profile saved.');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(signedInProvider);
    if (me == null) return const Scaffold(body: Loading());
    return Scaffold(appBar: AppBar(title: const Text('Edit profile')), body: Form(key: _form, child: ListView(padding: const EdgeInsets.all(Space.page), children: [
      Center(child: Avatar(me.profile, size: 104)), const SizedBox(height: Space.s),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: _picture, child: Text(me.profile.avatarVersion == 0 ? 'Add a picture' : 'Change picture')),
        if (me.profile.avatarVersion > 0) TextButton(onPressed: () => guarded(context, ref.read(authRepositoryProvider).removeAvatar), child: const Text('Remove'))]),
      const SizedBox(height: Space.l),
      TextFormField(controller: _name, maxLength: 40, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name', counterText: ''), validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null),
      const SizedBox(height: Space.m), UsernameField(controller: _username, current: me.profile.username), const SizedBox(height: Space.l),
      Panel(footnote: 'When off, only people you already have a conversation with can send you photos.', children: [SwitchListTile(value: me.profile.searchable, title: const Text('Let people find me by username'), onChanged: (v) => guarded(context, () => ref.read(authRepositoryProvider).setSearchable(v)))]),
      BusyButton(label: 'Save', onPressed: _save),
    ])));
  }
}

class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(signedInProvider)?.account, push = ref.watch(pushServiceProvider), status = ref.watch(pushStatusProvider).value;
    if (a == null) return const Scaffold(body: Loading());
    void save({bool? shares, bool? messages}) => guarded(context, () => ref.read(authRepositoryProvider).setNotifications(shares: shares ?? a.notifyShares, messages: messages ?? a.notifyMessages));
    return Scaffold(appBar: AppBar(title: const Text('Notifications')), body: ListView(padding: const EdgeInsets.all(Space.page), children: [
      if (push != null && status != null && !PushService.allowed(status)) Panel(children: [NavRow(icon: Icons.notifications_off_outlined, title: 'Notifications are off for Tessera', subtitle: 'Tap to allow them', onTap: () => guarded(context, () async {
        if (!await push.ask()) await ref.read(galleryRepositoryProvider).openSettings();
        ref.invalidate(pushStatusProvider);
      }))]),
      Panel(title: 'Tell me when someone', children: [
        SwitchListTile(value: a.notifyShares, title: const Text('Sends me photos or an album'), onChanged: (v) => save(shares: v)),
        SwitchListTile(value: a.notifyMessages, title: const Text('Writes me a note'), onChanged: (v) => save(messages: v))]),
    ]));
  }
}

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(signedInProvider), auth = ref.read(authRepositoryProvider);
    if (me == null) return const Scaffold(body: Loading());
    return Scaffold(appBar: AppBar(title: const Text('Account and security')), body: ListView(padding: const EdgeInsets.all(Space.page), children: [
      Panel(children: [
        NavRow(icon: Icons.mail_outline_rounded, title: me.email ?? 'No email', subtitle: me.emailVerified ? 'Confirmed' : 'Not confirmed yet. Tap to send the link again.',
            onTap: me.emailVerified || me.email == null ? null : () => guarded(context, () async { await auth.reload(); if (!(ref.read(signedInProvider)?.emailVerified ?? true)) await auth.sendVerification(); }, done: 'Check your email for the link.')),
        NavRow(icon: Icons.login_rounded, title: 'Sign-in methods', subtitle: me.providers.map((p) => switch (p) { 'google.com' => 'Google', 'apple.com' => 'Apple', _ => 'Email and password' }).join(', ')),
        if (me.hasPassword) NavRow(icon: Icons.password_rounded, title: 'Change password', onTap: () => showSheet<void>(context, (_) => const _PasswordSheet())),
      ]),
      Panel(footnote: 'Erases your profile, backup, shares and conversations.', children: [NavRow(icon: Icons.delete_forever_outlined, danger: true, title: 'Delete account', onTap: () => pushScreen<void>(context, const DeleteAccountScreen()))]),
    ]));
  }
}

class _PasswordSheet extends ConsumerStatefulWidget {
  const _PasswordSheet();
  @override
  ConsumerState<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends ConsumerState<_PasswordSheet> {
  final _form = GlobalKey<FormState>(), _old = TextEditingController(), _new = TextEditingController();
  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(key: _form, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.l), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('Change password', style: context.type.headlineSmall), const SizedBox(height: Space.l),
    TextFormField(controller: _old, obscureText: true, decoration: const InputDecoration(labelText: 'Current password'), validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null), const SizedBox(height: Space.m),
    TextFormField(controller: _new, obscureText: true, decoration: const InputDecoration(labelText: 'New password'), validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null), const SizedBox(height: Space.l),
    BusyButton(label: 'Change password', onPressed: () async {
      if (!_form.currentState!.validate()) return;
      await ref.read(authRepositoryProvider).changePassword(_old.text, _new.text);
      if (!context.mounted) return;
      showNotice(context, 'Password changed.');
      Navigator.pop(context);
    }),
  ])));
}

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  bool _sure = false;
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(signedInProvider);
    if (me == null) return const Scaffold(body: Loading());
    return Scaffold(appBar: AppBar(title: const Text('Delete account')), body: ListView(padding: const EdgeInsets.all(Space.page), children: [
      Text('This can’t be undone', style: context.type.headlineMedium), const SizedBox(height: Space.m),
      Text('We’ll permanently erase your profile and username, every backed-up photo, everything you’ve sent or received, and your conversations, for you and the people in them.\n\nPhotos on this device, including ones you’ve saved, stay where they are.', style: context.type.bodyLarge), const SizedBox(height: Space.l),
      if (me.account.mediaCount > 0) Panel(children: [NavRow(icon: Icons.cloud_download_outlined, title: 'You have ${me.account.mediaCount} backed-up items', subtitle: 'Download any you want to keep first')]),
      CheckboxListTile(value: _sure, onChanged: (v) => setState(() => _sure = v!), contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: const Text('I understand, delete everything')),
      if (me.hasPassword) Padding(padding: const EdgeInsets.symmetric(vertical: Space.m), child: TextField(controller: _password, obscureText: true, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Your password')))
      else Padding(padding: const EdgeInsets.symmetric(vertical: Space.m), child: Text('You’ll be asked to sign in once more to confirm it’s you.', style: context.type.bodySmall)),
      BusyButton(label: 'Delete my account', danger: true, onPressed: !_sure || (me.hasPassword && _password.text.isEmpty) ? null : () async {
        await ref.read(authRepositoryProvider).deleteAccount(password: me.hasPassword ? _password.text : null);
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      }),
    ]));
  }
}

class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = (ref.watch(blockedProvider).value ?? const <String>{}).toList();
    return Scaffold(appBar: AppBar(title: const Text('Blocked people')), body: ids.isEmpty
        ? const EmptyState(icon: Icons.block_rounded, title: 'No one is blocked', body: 'You can block someone from their profile.')
        : ListView(children: [for (final id in ids) if (ref.watch(profileProvider(id)).value case final p?) PersonRow(p, trailing: TextButton(onPressed: () => guarded(context, () => ref.read(sharingProvider).setBlocked(id, false)), child: const Text('Unblock')))]));
  }
}
