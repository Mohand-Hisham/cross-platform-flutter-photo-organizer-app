import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/util/failure.dart';
import '../../auth/domain/session.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../backup/domain/backup_runner.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../data/sharing_repository.dart';
import '../domain/sharing.dart';

final sharingRepositoryProvider = Provider<SharingRepository?>((ref) {
  final uid = ref.watch(uidProvider);
  return uid == null ? null : SharingRepository(uid, ref.watch(firestoreProvider), ref.watch(storageProvider), ref.watch(callProvider), ref.watch(galleryRepositoryProvider));
});

/// For screens that only exist while signed in.
final sharingProvider = Provider<SharingRepository>((ref) => ref.watch(sharingRepositoryProvider) ?? (throw const AppFailure('Sign in to share photos.')));

Stream<T> _signedIn<T>(Ref ref, T empty, Stream<T> Function(SharingRepository) f) {
  final r = ref.watch(sharingRepositoryProvider);
  return r == null ? Stream.value(empty) : f(r);
}

final conversationsProvider = StreamProvider<List<Conversation>>((ref) => _signedIn(ref, const [], (r) => r.conversations()));
final conversationProvider = StreamProvider.autoDispose.family<Conversation?, String>((ref, id) => _signedIn(ref, null, (r) => r.conversation(id)));
final messageLimitProvider = NotifierProvider.autoDispose.family<MessageLimit, int, String>(MessageLimit.new);

class MessageLimit extends Notifier<int> {
  MessageLimit(this.id);
  final String id;
  @override
  int build() => 40;
  void more() => state += 40;
}

final messagesProvider = StreamProvider.autoDispose.family<List<Message>, String>((ref, id) => _signedIn(ref, const [], (r) => r.messages(id, ref.watch(messageLimitProvider(id)))));
final profileProvider = StreamProvider.autoDispose.family<Profile?, String>((ref, id) {
  ref.keepAlive(); // Names and pictures appear all over the app; one listener each is enough.
  return _signedIn(ref, null, (r) => r.profile(id));
});
final blockedProvider = StreamProvider<Set<String>>((ref) => _signedIn(ref, const {}, (r) => r.blocked()));
final trustedProvider = StreamProvider<Set<String>>((ref) => _signedIn(ref, const {}, (r) => r.trusted()));
final pendingSharesProvider = StreamProvider<List<Share>>((ref) => _signedIn(ref, const [], (r) => r.received(ShareStatus.pending)));
final acceptedSharesProvider = StreamProvider.autoDispose<List<Share>>((ref) => _signedIn(ref, const [], (r) => r.received(ShareStatus.accepted)));
final sentSharesProvider = StreamProvider.autoDispose<List<Share>>((ref) => _signedIn(ref, const [], (r) => r.sent()));
final shareProvider = StreamProvider.autoDispose.family<Share?, String>((ref, id) => _signedIn(ref, null, (r) => r.share(id)));

/// Items can only be read once accepted, so this waits for that.
final shareItemsProvider = FutureProvider.autoDispose.family<List<SharedItem>, String>((ref, id) async {
  final share = await ref.watch(shareProvider(id).future);
  final uid = ref.watch(uidProvider);
  if (share == null || (share.ownerId != uid && share.status != ShareStatus.accepted)) return const [];
  return ref.watch(sharingProvider).items(share);
});

/// Everything waiting for attention, for the tab badge.
final attentionProvider = Provider<int>((ref) =>
    (ref.watch(conversationsProvider).value ?? const []).fold(0, (a, c) => a + (c.unread > 0 ? 1 : 0)));

/// Marks new messages as delivered as soon as they reach this device.
final deliveryReceiptsProvider = Provider<void>((ref) {
  ref.listen(conversationsProvider, (_, next) {
    final repo = ref.read(sharingRepositoryProvider);
    if (repo == null) return;
    for (final c in next.value ?? const <Conversation>[]) {
      final at = c.last?.at;
      if (at == null || c.last!.senderId == repo.uid) continue;
      if (c.myDeliveredAt == null || c.myDeliveredAt!.isBefore(at)) unawaited(repo.markDelivered(c.id).catchError((_) {}));
    }
  });
});

/// One set of photos on its way to one person.
class SendJob {
  SendJob({required this.recipientId, required this.items, required this.quality, this.albumTitle, this.note, required this.key});
  final int key;
  final String recipientId;
  final List<MediaItem> items;
  final SendQuality quality;
  final String? albumTitle, note;
  final cancel = CancelToken();
  final progress = <String, double>{};
  final uploaded = <int>{};
  String? shareId, conversationId, error;
  List<String> itemIds = const [];
  double get fraction => items.isEmpty ? 0 : progress.values.fold(0.0, (a, b) => a + b) / items.length;
}

final outboxProvider = NotifierProvider<Outbox, List<SendJob>>(Outbox.new);

/// Sends in the background while the app is open. A failed job keeps its place and retries only what is missing.
class Outbox extends Notifier<List<SendJob>> {
  var _key = 0;
  DateTime _last = DateTime(0);

  @override
  List<SendJob> build() {
    ref.watch(uidProvider);
    return const [];
  }

  void _changed({bool force = false}) {
    // Progress arrives far faster than anyone can see.
    final now = DateTime.now();
    if (!ref.mounted || (!force && now.difference(_last).inMilliseconds < 80)) return;
    _last = now;
    state = [...state];
  }

  /// Resolves once the share is authorised and uploading, so refusals show up straight away.
  Future<String> send({required String recipientId, required List<MediaItem> items, required SendQuality quality, String? albumTitle, String? note}) async {
    final job = SendJob(recipientId: recipientId, items: items, quality: quality, albumTitle: albumTitle, note: note, key: _key++);
    await _authorise(job);
    state = [...state, job];
    unawaited(_upload(job));
    return job.conversationId!;
  }

  Future<void> _authorise(SendJob j) async {
    final r = await ref.read(sharingProvider).create(recipientId: j.recipientId, items: j.items, quality: j.quality, albumTitle: j.albumTitle, note: j.note);
    j
      ..shareId = r.shareId
      ..conversationId = r.conversationId
      ..itemIds = r.itemIds;
  }

  Future<void> _upload(SendJob j) async {
    final repo = ref.read(sharingProvider);
    var next = 0;
    Future<void> worker() async {
      while (next < j.items.length) {
        final i = next++;
        if (j.uploaded.contains(i)) continue;
        j.cancel.check();
        await repo.uploadItem(shareId: j.shareId!, itemId: j.itemIds[i], item: j.items[i], quality: j.quality, cancel: j.cancel, onProgress: (p) {
          j.progress['$i'] = p;
          _changed();
        });
        j.uploaded.add(i);
        j.progress['$i'] = 1;
        _changed();
      }
    }

    try {
      await Future.wait([worker(), worker(), worker()], eagerError: true);
      await repo.finalize(j.shareId!);
      if (ref.mounted) state = [...state]..remove(j);
    } on Cancelled {
      if (ref.mounted) state = [...state]..remove(j);
    } catch (e) {
      j.error = describeError(e);
      _changed(force: true);
    }
  }

  Future<void> retry(SendJob j) async {
    j.error = null;
    _changed(force: true);
    await _upload(j);
  }

  Future<void> discard(SendJob j) async {
    j.cancel.cancel();
    state = [...state]..remove(j);
    if (j.shareId != null) await ref.read(sharingProvider).revoke(j.shareId!);
  }
}
