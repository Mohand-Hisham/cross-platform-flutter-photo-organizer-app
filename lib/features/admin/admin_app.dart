import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/theme.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/firebase/firebase_providers.dart';
import '../../core/util/failure.dart';
import 'admin_models.dart';
import 'admin_providers.dart';
import 'admin_shell.dart';

final _light = buildTheme(Brightness.light), _dark = buildTheme(Brightness.dark);

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;
  void set(ThemeMode m) => state = m;
}

class AdminApp extends ConsumerWidget {
  const AdminApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'Tessera Console', debugShowCheckedModeBanner: false, theme: _light, darkTheme: _dark, themeMode: ref.watch(themeModeProvider),
    home: const AdminGate(),
    builder: (context, child) {
      if (!hasRail(context)) return child!;
      final theme = Theme.of(context);
      return Theme(data: theme.copyWith(snackBarTheme: theme.snackBarTheme.copyWith(width: 440)), child: child!);
    },
  );
}

/// Shows the console to staff and nothing to anyone else.
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(cloudEnabledProvider)) return const Scaffold(body: _NotConfigured());
    return switch (ref.watch(staffProvider)) {
      AsyncData(value: Staff()) => const AdminShell(),
      AsyncData(value: NotStaff(:final email)) => Scaffold(body: EmptyState(
        icon: Icons.lock_outline_rounded, title: "You don't have access",
        body: '${email ?? 'This account'} isn’t a staff account. Ask an admin to give you a role, then sign in again.',
        action: BusyButton(label: 'Sign out', expand: false, onPressed: () => signOutStaff(ref)))),
      AsyncData() => const Scaffold(body: SignInView()),
      AsyncError(:final error) => Scaffold(body: ErrorState(error: error, onRetry: () => ref.invalidate(staffProvider))),
      _ => const Scaffold(body: Loading()),
    };
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();
  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: Icons.settings_ethernet_rounded, title: 'No Firebase project connected',
    body: 'This build of the console has no Firebase settings. Follow docs/SETUP.md to connect your project, then build and deploy it again.');
}

class SignInView extends ConsumerStatefulWidget {
  const SignInView({super.key});
  @override
  ConsumerState<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends ConsumerState<SignInView> {
  final _email = TextEditingController(), _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      // Closing the Google window isn't a failure.
      final closed = '$e'.contains('popup-closed-by-user') || '$e'.contains('cancelled-popup-request');
      if (mounted && !closed) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    TextInput.finishAutofillContext();
    _run(() => ref.read(authProvider).signInWithEmailAndPassword(email: _email.text.trim(), password: _password.text));
  }

  @override
  Widget build(BuildContext context) => Center(child: SingleChildScrollView(
    padding: const EdgeInsets.all(Space.xl),
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Align(alignment: Alignment.centerLeft, child: TesseraMark(size: 48)),
      const SizedBox(height: Space.xl),
      Semantics(header: true, child: Text('Tessera Console', style: context.type.headlineLarge)),
      const SizedBox(height: Space.xs),
      Text('For staff only. Everything you change here is recorded.', style: context.type.bodyMedium!.copyWith(color: context.palette.muted)),
      const SizedBox(height: Space.xl),
      TextField(controller: _email, autofocus: true, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Email')),
      const SizedBox(height: Space.m),
      TextField(controller: _password, obscureText: true, autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => _submit(), decoration: const InputDecoration(labelText: 'Password')),
      if (_error != null) Padding(
        padding: const EdgeInsets.only(top: Space.m),
        child: Semantics(liveRegion: true, child: Text(_error!, style: context.type.bodyMedium!.copyWith(color: context.palette.danger)))),
      const SizedBox(height: Space.l),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Signing in…' : 'Sign in')),
      const SizedBox(height: Space.m),
      OutlinedButton(onPressed: _busy ? null : () => _run(() => signInWithGoogle(ref)), child: const Text('Continue with Google')),
    ]))),
  ));
}
