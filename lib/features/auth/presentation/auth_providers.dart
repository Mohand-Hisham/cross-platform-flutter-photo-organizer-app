import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/firebase/private_files.dart';
import '../data/auth_repository.dart';
import '../domain/session.dart';

final authRepositoryProvider = Provider((ref) =>
    AuthRepository(ref.watch(authProvider), ref.watch(firestoreProvider), ref.watch(storageProvider), ref.watch(callProvider)));

final sessionProvider = StreamProvider<Session>((ref) =>
    ref.watch(cloudEnabledProvider) ? ref.watch(authRepositoryProvider).session() : Stream.value(const SignedOut()));

final signedInProvider = Provider<SignedIn?>((ref) => switch (ref.watch(sessionProvider).value) { final SignedIn s => s, _ => null });
final uidProvider = Provider<String?>((ref) => ref.watch(signedInProvider.select((s) => s?.uid)));

/// Work that must run while still signed in, such as removing this device's push token.
final beforeSignOutProvider = Provider((_) => <Future<void> Function()>[]);

Future<void> signOutEverywhere(WidgetRef ref) async {
  for (final f in ref.read(beforeSignOutProvider)) {
    await f().timeout(const Duration(seconds: 4)).catchError((_) {});
  }
  final files = ref.read(privateFilesProvider);
  await ref.read(authRepositoryProvider).signOut();
  await files.clear();
}
