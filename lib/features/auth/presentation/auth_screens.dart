import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/config.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../profile/legal_screens.dart';
import '../domain/session.dart';
import 'auth_providers.dart';

enum _Step { signIn, signUp, reset }

/// Sign in, create an account, recover a password, then choose a username. Closes itself when finished.
class AuthFlow extends ConsumerStatefulWidget {
  const AuthFlow({super.key, this.reason});
  final String? reason;
  @override
  ConsumerState<AuthFlow> createState() => _AuthFlowState();
}

class _AuthFlowState extends ConsumerState<AuthFlow> {
  var _step = _Step.signIn;
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController();
  bool _show = false, _sent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _go(_Step s) => setState(() {
    _step = s;
    _sent = false;
  });

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = ref.read(authRepositoryProvider);
    switch (_step) {
      case _Step.signIn:
        await auth.signIn(_email.text, _password.text);
        TextInput.finishAutofillContext();
      case _Step.signUp:
        await auth.signUp(_email.text, _password.text);
        TextInput.finishAutofillContext();
      case _Step.reset:
        await auth.resetPassword(_email.text);
        setState(() => _sent = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, (_, next) {
      if (next.value is SignedIn && context.mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context, true);
    });
    final session = ref.watch(sessionProvider).value;
    final needs = session is NeedsProfile ? session : null;
    return Scaffold(
      appBar: AppBar(leading: IconButton(tooltip: 'Close', icon: Icon(_step == _Step.reset ? Icons.arrow_back_rounded : Icons.close_rounded), onPressed: () async {
        if (_step == _Step.reset) return _go(_Step.signIn);
        // Leaving half-way would strand an account without a username.
        if (needs != null) await ref.read(authRepositoryProvider).signOut();
        if (context.mounted) Navigator.pop(context, false);
      })),
      body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl), child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AnimatedSwitcher(duration: Motion.normal, child: needs != null ? ProfileSetup(key: const ValueKey('setup'), suggested: needs.suggestedName) : _credentials()))))),
    );
  }

  Widget _credentials() {
    final auth = ref.read(authRepositoryProvider);
    final reset = _step == _Step.reset, up = _step == _Step.signUp;
    return Form(key: _form, child: AutofillGroup(child: Column(key: ValueKey(_step), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Align(alignment: Alignment.centerLeft, child: TesseraMark(size: 48)), const SizedBox(height: Space.xl),
      Text(reset ? 'Reset your password' : up ? 'Create your account' : 'Welcome back', style: context.type.displaySmall), const SizedBox(height: Space.s),
      Text(reset ? 'We’ll email you a link to choose a new one.' : widget.reason ?? 'Sign in to back up and share your photos.', style: context.type.bodyMedium!.copyWith(color: context.palette.muted)),
      const SizedBox(height: Space.xl),
      if (_sent) Panel(children: [ListTile(leading: Icon(Icons.mark_email_read_outlined, color: context.palette.positive), title: const Text('Check your email'), subtitle: Text('If ${_email.text.trim()} has an account, a reset link is on its way.'))])
      else ...[
        TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], autocorrect: false, textInputAction: reset ? TextInputAction.done : TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Email'), validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(v?.trim() ?? '') ? null : 'Enter your email address'),
        if (!reset) ...[
          const SizedBox(height: Space.m),
          TextFormField(controller: _password, obscureText: !_show, autofillHints: [up ? AutofillHints.newPassword : AutofillHints.password], textInputAction: TextInputAction.done,
              decoration: InputDecoration(labelText: 'Password', helperText: up ? 'At least 8 characters' : null, suffixIcon: IconButton(tooltip: _show ? 'Hide password' : 'Show password', icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => _show = !_show))),
              validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : up && v!.length < 8 ? 'Use at least 8 characters' : null),
          if (!up) Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _go(_Step.reset), child: const Text('Forgot password?'))),
        ],
        SizedBox(height: up || reset ? Space.l : 0),
        BusyButton(label: reset ? 'Send link' : up ? 'Create account' : 'Sign in', onPressed: _submit),
        if (!reset) ...[
          Padding(padding: const EdgeInsets.symmetric(vertical: Space.l), child: Row(children: [const Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: Space.m), child: Text('or', style: context.type.bodySmall)), const Expanded(child: Divider())])),
          // Apple first on Apple devices, as its guidelines ask.
          for (final apple in defaultTargetPlatform == TargetPlatform.iOS ? const [true, false] : const [false, true])
            if (!apple || !AppConfig.freeSigning) Padding(padding: const EdgeInsets.only(bottom: Space.s), child: _ProviderButton(apple: apple, onPressed: () => guarded(context, apple ? auth.signInWithApple : auth.signInWithGoogle))),
          TextButton(onPressed: () => _go(up ? _Step.signIn : _Step.signUp), child: Text(up ? 'I already have an account' : 'Create an account')),
        ],
      ],
    ])));
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({required this.apple, required this.onPressed});
  final bool apple;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed, style: OutlinedButton.styleFrom(backgroundColor: context.palette.surface),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      apple ? const Icon(Icons.apple, size: 24) : const _GoogleG(), const SizedBox(width: 10),
      Flexible(child: Text(apple ? 'Continue with Apple' : 'Continue with Google', overflow: TextOverflow.ellipsis))]));
}

class _GoogleG extends StatelessWidget {
  const _GoogleG();
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size.square(18), painter: _GPainter());
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .2, r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - w / 2);
    Paint pen(int c) => Paint()..color = Color(c)..style = PaintingStyle.stroke..strokeWidth = w;
    canvas
      ..drawArc(r, -.12, .95, false, pen(0xFF4285F4))
      ..drawArc(r, .8, 1.5, false, pen(0xFF34A853))
      ..drawArc(r, 2.28, 1.2, false, pen(0xFFFBBC05))
      ..drawArc(r, 3.45, 2.1, false, pen(0xFFEA4335))
      ..drawRect(Rect.fromLTWH(size.width / 2, size.height / 2 - w / 2, size.width / 2, w), Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(_GPainter old) => false;
}

final usernamePattern = RegExp(r'^[a-z][a-z0-9_]{2,19}$');

/// Username field that checks availability while typing.
class UsernameField extends ConsumerStatefulWidget {
  const UsernameField({super.key, required this.controller, this.current});
  final TextEditingController controller;
  final String? current;
  @override
  ConsumerState<UsernameField> createState() => _UsernameFieldState();
}

class _UsernameFieldState extends ConsumerState<UsernameField> {
  Timer? _wait;
  bool? _free;
  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _check(String v) {
    _wait?.cancel();
    setState(() => _free = null);
    if (!usernamePattern.hasMatch(v) || v == widget.current) return;
    _wait = Timer(const Duration(milliseconds: 350), () async {
      final free = await ref.read(authRepositoryProvider).usernameAvailable(v).then<bool?>((x) => x).onError((_, _) => null);
      if (mounted && widget.controller.text == v) setState(() => _free = free);
    });
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller, autocorrect: false, enableSuggestions: false, onChanged: _check, maxLength: 20, autovalidateMode: AutovalidateMode.onUserInteraction,
    inputFormatters: [TextInputFormatter.withFunction((_, n) => n.copyWith(text: n.text.toLowerCase())), FilteringTextInputFormatter.allow(RegExp('[a-z0-9_]'))],
    decoration: InputDecoration(labelText: 'Username', prefixText: '@', counterText: '', helperText: _free == true ? 'Available' : 'Friends find you by this',
        helperStyle: _free == true ? context.type.bodySmall!.copyWith(color: context.palette.positive) : null,
        suffixIcon: _free == null ? null : Icon(_free! ? Icons.check_circle_rounded : Icons.cancel_rounded, color: _free! ? context.palette.positive : context.palette.danger)),
    validator: (v) => !usernamePattern.hasMatch(v ?? '') ? 'Use 3–20 letters, numbers or underscores, starting with a letter' : _free == false ? 'That username is taken' : null);
}

class ProfileSetup extends ConsumerStatefulWidget {
  const ProfileSetup({super.key, this.suggested});
  final String? suggested;
  @override
  ConsumerState<ProfileSetup> createState() => _ProfileSetupState();
}

class _ProfileSetupState extends ConsumerState<ProfileSetup> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.suggested);
  final _username = TextEditingController();
  bool _agreed = false;
  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text('Choose how people see you', style: context.type.displaySmall), const SizedBox(height: Space.s),
    Text('Your name and username are visible to other people on Tessera. Your email isn’t.', style: context.type.bodyMedium!.copyWith(color: context.palette.muted)), const SizedBox(height: Space.xl),
    TextFormField(controller: _name, maxLength: 40, textCapitalization: TextCapitalization.words, autofillHints: const [AutofillHints.name], decoration: const InputDecoration(labelText: 'Name', counterText: ''), validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null),
    const SizedBox(height: Space.m), UsernameField(controller: _username), const SizedBox(height: Space.s),
    CheckboxListTile(value: _agreed, onChanged: (v) => setState(() => _agreed = v!), contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
        title: Text('I agree to the terms and community rules, including no abusive or illegal content.', style: context.type.bodyMedium)),
    Row(children: [TextButton(onPressed: () => pushScreen<void>(context, const TermsScreen()), child: const Text('Read the terms')), TextButton(onPressed: () => pushScreen<void>(context, const PrivacyScreen()), child: const Text('Privacy'))]),
    const SizedBox(height: Space.m),
    BusyButton(label: 'Finish', onPressed: !_agreed ? null : () async {
      if (_form.currentState!.validate()) await ref.read(authRepositoryProvider).completeProfile(username: _username.text, displayName: _name.text.trim());
    }),
  ]));
}
