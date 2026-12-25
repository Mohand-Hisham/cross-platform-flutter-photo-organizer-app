import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/widgets.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/util/failure.dart';
import '../domain/session.dart';
import 'auth_providers.dart';
import 'auth_screens.dart';

/// Makes sure someone is signed in with a finished profile, asking only when it's needed.
Future<bool> requireAccount(BuildContext context, WidgetRef ref, {required String reason}) async {
  if (!ref.read(cloudEnabledProvider)) throw const AppFailure('This version of Tessera isn’t connected to its cloud yet, so sending and backup are off.');
  if (ref.read(signedInProvider) != null) return true;
  return await pushScreen<bool>(context, AuthFlow(reason: reason), modal: true) ?? false;
}

/// Shows [child] when signed in, and an invitation to sign in otherwise.
class AccountGate extends ConsumerWidget {
  const AccountGate({super.key, required this.child, required this.icon, required this.title, required this.body});
  final Widget child;
  final IconData icon;
  final String title, body;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(cloudEnabledProvider)) return EmptyState(icon: icon, title: title, body: 'This version of Tessera isn’t connected to its cloud yet. Everything on your device still works.');
    return switch (ref.watch(sessionProvider)) {
      AsyncValue(value: SignedIn()) => child,
      AsyncValue(value: SignedOut() || NeedsProfile()) => EmptyState(icon: icon, title: title, body: body,
          action: BusyButton(label: 'Sign in or create account', expand: false, onPressed: () => requireAccount(context, ref, reason: body))),
      AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(sessionProvider)),
      _ => const Loading(),
    };
  }
}
