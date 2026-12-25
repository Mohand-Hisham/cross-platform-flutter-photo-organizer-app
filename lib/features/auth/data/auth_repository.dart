import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../app/config.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/util/failure.dart';
import '../domain/session.dart';

/// Accounts, over Firebase Authentication and the account functions.
class AuthRepository {
  AuthRepository(this._auth, this._db, this._storage, this._call);
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final CallFunction _call;
  Future<void>? _googleReady;

  /// The current session, kept live. Combines sign-in state with the profile and account records.
  Stream<Session> session() {
    late final StreamController<Session> out;
    StreamSubscription<User?>? authSub;
    final docs = <StreamSubscription<Object?>>[];
    User? user;
    DocumentSnapshot<Map<String, dynamic>>? profile, account;

    void clear() {
      for (final s in docs) {
        unawaited(s.cancel());
      }
      docs.clear();
      profile = account = null;
    }

    void emit() {
      final u = user, p = profile, a = account;
      if (u == null) return out.add(const SignedOut());
      if (p == null || a == null) return;
      if (!p.exists || !a.exists) {
        // An empty cache looks the same as a missing profile until the server answers.
        if (p.metadata.isFromCache || a.metadata.isFromCache) return;
        return out.add(NeedsProfile(u.uid, suggestedName: u.displayName));
      }
      out.add(SignedIn(
        profile: profileFrom(p), account: _account(a.data()!), email: u.email, emailVerified: u.emailVerified,
        providers: [for (final i in u.providerData) i.providerId]));
    }

    out = StreamController<Session>(
      onListen: () => authSub = _auth.userChanges().listen((u) {
        final changed = u?.uid != user?.uid;
        user = u;
        if (changed || (u != null && docs.isEmpty)) {
          clear();
          if (u != null) {
            void failed(Object e) {
              // Rules cut access the moment an account is deleted or suspended elsewhere.
              if (e is FirebaseException && e.code == 'permission-denied') return;
              out.addError(e);
            }

            docs
              ..add(_db.doc('users/${u.uid}').snapshots(includeMetadataChanges: true).listen((d) { profile = d; emit(); }, onError: failed))
              ..add(_db.doc('accounts/${u.uid}').snapshots(includeMetadataChanges: true).listen((d) { account = d; emit(); }, onError: failed));
          }
        }
        emit();
      }, onError: out.addError),
      onCancel: () async {
        clear();
        await authSub?.cancel();
      });
    return out.stream.distinct(_same);
  }

  /// Metadata-only changes shouldn't rebuild the whole app.
  static bool _same(Session a, Session b) => switch ((a, b)) {
    (SignedOut(), SignedOut()) => true,
    (NeedsProfile(userId: final x), NeedsProfile(userId: final y)) => x == y,
    (SignedIn(), SignedIn()) => _key(a as SignedIn) == _key(b as SignedIn),
    _ => false,
  };
  static Object _key(SignedIn s) => (s.profile, s.account.status, s.account.usedBytes, s.account.quotaBytes, s.account.mediaCount, s.account.backup,
      s.account.notifyShares, s.account.notifyMessages, s.email, s.emailVerified, s.providers.join(','));

  static Profile profileFrom(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Profile(uid: d.id, username: m['username'] as String? ?? '', displayName: m['displayName'] as String? ?? 'Someone',
        avatarVersion: (m['avatarVersion'] as num?)?.toInt() ?? 0, searchable: m['searchable'] as bool? ?? true);
  }

  static Account _account(Map<String, dynamic> m) {
    final b = m['backup'] as Map<String, dynamic>? ?? const {}, n = m['notifications'] as Map<String, dynamic>? ?? const {};
    return Account(
      status: m['status'] as String? ?? 'active', usedBytes: (m['usedBytes'] as num?)?.toInt() ?? 0, quotaBytes: (m['quotaBytes'] as num?)?.toInt() ?? 0,
      mediaCount: (m['mediaCount'] as num?)?.toInt() ?? 0, notifyShares: n['shares'] as bool? ?? true, notifyMessages: n['messages'] as bool? ?? true,
      backup: BackupSettings(enabled: b['enabled'] as bool? ?? false, videos: b['videos'] as bool? ?? true, wifiOnly: b['wifiOnly'] as bool? ?? true,
          scope: b['scope'] == 'all' ? BackupScope.all : BackupScope.selected));
  }

  Future<void> signUp(String email, String password) async {
    final c = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    // Not worth failing the sign-up over; it can be sent again from the account screen.
    unawaited(c.user?.sendEmailVerification().catchError((_) {}));
  }

  Future<void> signIn(String email, String password) => _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      // Saying "no such user" would let anyone test which emails have accounts.
      if (e.code != 'user-not-found') rethrow;
    }
  }

  Future<void> sendVerification() async => _auth.currentUser?.sendEmailVerification();
  Future<void> reload() async => _auth.currentUser?.reload();

  Future<OAuthCredential> _google() async {
    await (_googleReady ??= GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS ? AppConfig.firebaseOptions?.iosClientId : null,
        serverClientId: AppConfig.googleServerClientId.isEmpty ? null : AppConfig.googleServerClientId));
    try {
      final a = await GoogleSignIn.instance.authenticate();
      return GoogleAuthProvider.credential(idToken: a.authentication.idToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const Cancelled();
      throw const AppFailure("Google Sign-In didn't finish. Check that Google Play services is up to date, then try again.");
    }
  }

  AppleAuthProvider get _apple => AppleAuthProvider()..addScope('email')..addScope('name');

  Future<void> signInWithGoogle() async => _auth.signInWithCredential(await _google());
  Future<void> signInWithApple() => _quietCancel(() => _auth.signInWithProvider(_apple));

  Future<T> _quietCancel<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on FirebaseAuthException catch (e) {
      if (const {'canceled', 'web-context-canceled', 'user-cancelled', 'popup-closed-by-user'}.contains(e.code)) throw const Cancelled();
      rethrow;
    }
  }

  Future<void> completeProfile({required String username, required String displayName}) =>
      _call('completeProfile', {'username': username, 'displayName': displayName, 'acceptedTerms': true});
  Future<bool> usernameAvailable(String name) async => !(await _db.doc('usernames/$name').get()).exists;
  Future<void> changeUsername(String name) => _call('changeUsername', {'username': name});

  DocumentReference<Map<String, dynamic>> get _me => _db.doc('users/${_auth.currentUser!.uid}');
  DocumentReference<Map<String, dynamic>> get _myAccount => _db.doc('accounts/${_auth.currentUser!.uid}');
  Future<void> setDisplayName(String name) => _me.update({'displayName': name.trim()});
  Future<void> setSearchable(bool v) => _me.update({'searchable': v});

  static String avatarPath(String uid) => 'avatars/$uid/avatar.jpg';
  Future<void> setAvatar(Uint8List jpeg, int currentVersion) async {
    await _storage.ref(avatarPath(_auth.currentUser!.uid)).putData(jpeg, SettableMetadata(contentType: 'image/jpeg'));
    await _me.update({'avatarVersion': currentVersion + 1});
  }

  Future<void> removeAvatar() async {
    await _me.update({'avatarVersion': 0});
    await _storage.ref(avatarPath(_auth.currentUser!.uid)).delete().onError<FirebaseException>((_, _) {});
  }

  Future<void> setNotifications({required bool shares, required bool messages}) => _myAccount.update({'notifications': {'shares': shares, 'messages': messages}});
  Future<void> setBackup(BackupSettings s, {bool consented = false}) => _myAccount.update({
    'backup.enabled': s.enabled, 'backup.scope': s.scope.name, 'backup.videos': s.videos, 'backup.wifiOnly': s.wifiOnly,
    if (consented) 'backup.consentedAt': FieldValue.serverTimestamp()});

  /// Feeds the aggregate active-user counts. Nothing about what was done is recorded.
  Future<void> touch() => _myAccount.update({'lastActiveAt': FieldValue.serverTimestamp()});

  Future<void> changePassword(String current, String next) async {
    final u = _auth.currentUser!;
    await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: current));
    await u.updatePassword(next);
  }

  /// Confirms identity, then erases the account and everything in it.
  Future<void> deleteAccount({String? password}) async {
    final u = _auth.currentUser!;
    final providers = [for (final i in u.providerData) i.providerId];
    if (password != null) {
      await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: password));
    } else if (providers.contains('google.com')) {
      await u.reauthenticateWithCredential(await _google());
    } else if (providers.contains('apple.com')) {
      final c = await _quietCancel(() => u.reauthenticateWithProvider(_apple));
      // Apple requires apps to revoke their tokens when an account is deleted.
      final code = c.additionalUserInfo?.authorizationCode;
      if (code != null) await _auth.revokeTokenWithAuthorizationCode(code).catchError((_) {});
    }
    await u.getIdToken(true);
    await _call('deleteAccount');
    await _auth.signOut();
  }

  Future<void> signOut() async {
    await _auth.signOut();
    if (_googleReady != null) await GoogleSignIn.instance.signOut();
  }
}
