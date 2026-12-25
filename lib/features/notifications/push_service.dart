import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/config.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/firebase/firebase_providers.dart';
import '../auth/presentation/auth_providers.dart';
import '../gallery/presentation/gallery_providers.dart';
import '../sharing/presentation/chat_screen.dart';

/// Runs in its own isolate when a push arrives while the app is closed: tells the sender it was delivered.
@pragma('vm:entry-point')
Future<void> onBackgroundPush(RemoteMessage m) async {
  final options = AppConfig.firebaseOptions, cid = m.data['conversationId'] as String?;
  if (options == null || cid == null || cid.isEmpty) return;
  if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
  final uid = (await FirebaseAuth.instance.authStateChanges().first)?.uid;
  if (uid == null) return;
  await FirebaseFirestore.instance.doc('conversations/$cid').update({'deliveredAt.$uid': FieldValue.serverTimestamp()}).catchError((_) {});
}

final pushServiceProvider = Provider<PushService?>((ref) => !ref.watch(cloudEnabledProvider) || kIsWeb || AppConfig.useEmulators || AppConfig.freeSigning ? null : PushService(ref));

/// Registers this device for pushes and turns taps into navigation.
class PushService {
  PushService(this._ref);
  final Ref _ref;
  final _subs = <StreamSubscription<Object?>>[];
  String? _deviceId;
  FirebaseMessaging get _m => FirebaseMessaging.instance;

  Future<void> start({required void Function(String conversationId) open, required void Function(String conversationId, String title, String body) banner}) async {
    void tapped(RemoteMessage? m) {
      final c = m?.data['conversationId'] as String?;
      if (c != null && c.isNotEmpty) open(c);
    }

    _subs
      ..add(FirebaseMessaging.onMessageOpenedApp.listen(tapped))
      ..add(FirebaseMessaging.onMessage.listen((m) {
        final c = m.data['conversationId'] as String?, n = m.notification;
        if (c != null && n != null && _ref.read(openChatProvider) != c) banner(c, n.title ?? '', n.body ?? '');
      }))
      // The replacement API turns device tokens off, and the server sends to tokens.
      // ignore: deprecated_member_use
      ..add(_m.onTokenRefresh.listen((t) => unawaited(_save(t).catchError((_) {}))));
    _ref.read(beforeSignOutProvider).add(unregister);
    tapped(await _m.getInitialMessage());
  }

  Future<AuthorizationStatus> status() async => (await _m.getNotificationSettings()).authorizationStatus;
  static bool allowed(AuthorizationStatus s) => s == AuthorizationStatus.authorized || s == AuthorizationStatus.provisional;

  Future<bool> ask() async {
    final ok = allowed((await _m.requestPermission()).authorizationStatus);
    if (ok) await register();
    return ok;
  }

  /// Safe to call on every start.
  Future<void> register() async {
    if (_ref.read(uidProvider) == null || !allowed(await status())) return;
    // On iOS the Apple token can arrive a moment after launch; without it Firebase has none to give.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      for (var i = 0; i < 10 && await _m.getAPNSToken() == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    // ignore: deprecated_member_use
    final t = await _m.getToken();
    if (t != null) await _save(t);
  }

  Future<void> _save(String token) async {
    final uid = _ref.read(uidProvider);
    if (uid == null) return;
    _deviceId = sha1.convert(utf8.encode(token)).toString();
    await _ref.read(firestoreProvider).doc('users/$uid/devices/$_deviceId').set({'token': token, 'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android', 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> unregister() async {
    final uid = _ref.read(uidProvider), id = _deviceId;
    if (uid != null && id != null) await _ref.read(firestoreProvider).doc('users/$uid/devices/$id').delete();
    // ignore: deprecated_member_use
    await _m.deleteToken();
  }
}

final pushStatusProvider = FutureProvider.autoDispose<AuthorizationStatus?>((ref) => ref.watch(pushServiceProvider)?.status() ?? Future.value());

/// Offers notifications once, in context, before the system dialog.
class PushPrompt extends ConsumerWidget {
  const PushPrompt({super.key});
  static const _key = 'push.promptDismissed';
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(pushStatusProvider).value != AuthorizationStatus.notDetermined && !(defaultTargetPlatform == TargetPlatform.android && ref.watch(pushStatusProvider).value == AuthorizationStatus.denied)) return const SizedBox.shrink();
    final prefs = ref.read(prefsProvider);
    if (prefs.getBool(_key) ?? false) return const SizedBox.shrink();
    Future<void> done() async {
      await prefs.setBool(_key, true);
      ref.invalidate(pushStatusProvider);
    }

    return Padding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.m), child: Material(color: context.palette.glaze, borderRadius: BorderRadius.circular(Radii.control), child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 4, 4), child: Row(children: [
      Expanded(child: Text('Know when someone sends you photos', style: context.type.titleSmall!.copyWith(color: context.palette.onGlaze))),
      TextButton(onPressed: () => guarded(context, () async { await ref.read(pushServiceProvider)!.ask(); await done(); }), child: const Text('Turn on')),
      IconButton(tooltip: 'Not now', icon: Icon(Icons.close_rounded, size: 20, color: context.palette.onGlaze), onPressed: done),
    ]))));
  }
}
