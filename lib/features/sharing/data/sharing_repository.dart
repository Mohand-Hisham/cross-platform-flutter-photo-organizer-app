import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/session.dart';
import '../../backup/data/backup_data.dart';
import '../../backup/domain/backup_runner.dart';
import '../../gallery/domain/media.dart';
import '../domain/sharing.dart';

typedef _Doc = DocumentSnapshot<Map<String, dynamic>>;

class SharingRepository {
  SharingRepository(this.uid, this._db, this._storage, this._call, this._gallery);
  final String uid;
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final CallFunction _call;
  final GalleryRepository _gallery;

  // ---- People --------------------------------------------------------------
  Future<List<Profile>> search(String input) async {
    final q = input.trim().toLowerCase().replaceFirst(RegExp('^@'), '');
    if (q.isEmpty) return const [];
    final r = await _db.collection('users').where('searchable', isEqualTo: true).orderBy('username').startAt([q]).endAt(['$q\uf8ff']).limit(20).get();
    return [for (final d in r.docs) if (d.id != uid) AuthRepository.profileFrom(d)];
  }

  /// Null when the account no longer exists.
  Stream<Profile?> profile(String id) => _db.doc('users/$id').snapshots().where((d) => d.exists || !d.metadata.isFromCache).map((d) => d.exists ? AuthRepository.profileFrom(d) : null);
  Stream<Set<String>> blocked() => _db.collection('users/$uid/blocks').snapshots().map((s) => {for (final d in s.docs) d.id});
  Stream<Set<String>> trusted() => _db.collection('users/$uid/contacts').snapshots().map((s) => {for (final d in s.docs) d.id});
  Future<void> setBlocked(String id, bool blocked) => _call('setBlocked', {'uid': id, 'blocked': blocked});
  Future<void> stopTrusting(String id) => _db.doc('users/$uid/contacts/$id').delete();
  Future<void> report({required String type, required String id, required ReportReason reason, String? details}) =>
      _call('reportContent', {'targetType': type, 'targetId': id, 'reason': reason.code, 'details': details});

  // ---- Conversations -------------------------------------------------------
  Conversation _conversation(_Doc d) {
    final m = d.data()!;
    final other = (m['members'] as List<Object?>).cast<String>().firstWhere((x) => x != uid, orElse: () => uid);
    DateTime? at(String field, String who) => readTime((m[field] as Map<String, dynamic>?)?[who]);
    final last = m['lastMessage'] as Map<String, dynamic>?;
    return Conversation(
      id: d.id, otherId: other, unread: ((m['unread'] as Map<String, dynamic>?)?[uid] as num?)?.toInt() ?? 0, blocked: (m['blockedBy'] as List<Object?>? ?? const []).isNotEmpty,
      otherReadAt: at('readAt', other), otherDeliveredAt: at('deliveredAt', other), myDeliveredAt: at('deliveredAt', uid),
      last: last == null ? null : LastMessage(isShare: last['kind'] == 'share', senderId: last['senderId'] as String, at: readTime(last['at']), text: last['text'] as String?,
          count: (last['count'] as num?)?.toInt() ?? 0, albumTitle: last['albumTitle'] as String?));
  }

  Stream<List<Conversation>> conversations({int limit = 60}) => _db.collection('conversations').where('members', arrayContains: uid)
      .orderBy('updatedAt', descending: true).limit(limit).snapshots().map((s) => s.docs.map(_conversation).toList());
  Stream<Conversation?> conversation(String id) => _db.doc('conversations/$id').snapshots().where((d) => d.exists || !d.metadata.isFromCache).map((d) => d.exists ? _conversation(d) : null);

  /// Newest first.
  Stream<List<Message>> messages(String cid, int limit) => _db.collection('conversations/$cid/messages').orderBy('createdAt', descending: true).limit(limit)
      .snapshots(includeMetadataChanges: true).map((s) => [
        for (final d in s.docs)
          Message(id: d.id, senderId: d['senderId'] as String, createdAt: readTime(d['createdAt']), pending: d.metadata.hasPendingWrites, text: d.data()['text'] as String?,
              shareId: d.data()['shareId'] as String?, count: (d.data()['count'] as num?)?.toInt() ?? 0, albumTitle: d.data()['albumTitle'] as String?),
      ]);

  Future<String> openConversation(String otherId) async => (await _call('openConversation', {'uid': otherId}))['conversationId'] as String;

  /// Appears at once and is sent when there is a connection.
  Future<void> sendText(String cid, String text) => _db.collection('conversations/$cid/messages').add({'kind': 'text', 'senderId': uid, 'text': text, 'createdAt': FieldValue.serverTimestamp()});
  Future<void> deleteText(String cid, String mid) => _db.doc('conversations/$cid/messages/$mid').delete();
  Future<void> markRead(String cid) => _db.doc('conversations/$cid').update({'unread.$uid': 0, 'readAt.$uid': FieldValue.serverTimestamp(), 'deliveredAt.$uid': FieldValue.serverTimestamp()});
  Future<void> markDelivered(String cid) => _db.doc('conversations/$cid').update({'deliveredAt.$uid': FieldValue.serverTimestamp()});

  // ---- Shares --------------------------------------------------------------
  static Share _share(_Doc d) {
    final m = d.data()!;
    return Share(id: d.id, ownerId: m['ownerId'] as String, recipientId: m['recipientId'] as String, conversationId: m['conversationId'] as String,
        itemCount: (m['itemCount'] as num?)?.toInt() ?? 0, bytes: (m['bytes'] as num?)?.toInt() ?? 0, createdAt: readTime(m['createdAt']),
        status: ShareStatus.values.asNameMap()[m['status']] ?? ShareStatus.removed, albumTitle: m['title'] as String?, note: m['note'] as String?);
  }

  Stream<Share?> share(String id) => _db.doc('shares/$id').snapshots().where((d) => d.exists || !d.metadata.isFromCache).map((d) => d.exists ? _share(d) : null);
  Stream<List<Share>> received(ShareStatus status, {int limit = 60}) => _db.collection('shares').where('recipientId', isEqualTo: uid).where('status', isEqualTo: status.name)
      .orderBy('createdAt', descending: true).limit(limit).snapshots().map((s) => s.docs.map(_share).toList());
  Stream<List<Share>> sent({int limit = 60}) => _db.collection('shares').where('ownerId', isEqualTo: uid).orderBy('createdAt', descending: true).limit(limit)
      .snapshots().map((s) => s.docs.map(_share).where((x) => x.status != ShareStatus.uploading).toList());

  Future<List<SharedItem>> items(Share s) async {
    final r = await _db.collection('shares/${s.id}/items').orderBy('order').get();
    return [for (final d in r.docs) _item(s, d)];
  }

  static SharedItem _item(Share s, _Doc d) {
    final m = d.data()!;
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    return SharedItem(id: d.id, share: s, name: m['name'] as String? ?? 'Photo', kind: m['kind'] == 'video' ? MediaKind.video : MediaKind.photo, width: n('width'), height: n('height'),
        size: n('size'), duration: Duration(milliseconds: n('durationMs')), takenAt: m['takenAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(n('takenAt')));
  }

  Future<void> respond(String shareId, {required bool accept, bool autoAccept = false}) => _call('respondToShare', {'shareId': shareId, 'accept': accept, 'autoAccept': autoAccept});
  Future<void> revoke(String shareId) => _call('revokeShare', {'shareId': shareId});

  // ---- Sending -------------------------------------------------------------
  Future<({String shareId, String conversationId, List<String> itemIds})> create({required String recipientId, required List<MediaItem> items, required SendQuality quality, String? albumTitle, String? note}) async {
    final names = [for (final m in items) m.title ?? (await _gallery.details(m)).fileName];
    final r = await _call('createShare', {
      'recipientId': recipientId, 'kind': albumTitle == null ? 'photos' : 'album', 'title': albumTitle, 'note': note,
      'items': [
        for (final (i, m) in items.indexed)
          {'name': _optimise(m, quality) ? '${names[i].replaceFirst(RegExp(r'\.[^.]*$'), '')}.jpg' : names[i], 'kind': m.kind.name, 'width': m.width, 'height': m.height, 'durationMs': m.duration.inMilliseconds, 'takenAt': m.takenAt.millisecondsSinceEpoch},
      ]});
    return (shareId: r['shareId'] as String, conversationId: r['conversationId'] as String, itemIds: (r['itemIds'] as List<Object?>).cast<String>());
  }

  static bool _optimise(MediaItem m, SendQuality q) => q == SendQuality.optimised && !m.isVideo;

  Future<void> uploadItem({required String shareId, required String itemId, required MediaItem item, required SendQuality quality, required void Function(double) onProgress, required CancelToken cancel}) async {
    final base = _storage.ref('shares/$uid/$shareId/$itemId');
    final jpeg = SettableMetadata(contentType: 'image/jpeg');
    await uploadObject(base.child('thumb'), BytesSource(await _gallery.jpeg(item, maxSide: 640, quality: 80)), jpeg, cancel: cancel);
    if (_optimise(item, quality)) {
      return uploadObject(base.child('original'), BytesSource(await _gallery.jpeg(item, maxSide: 2560, quality: 88)), jpeg, onProgress: onProgress, cancel: cancel);
    }
    final name = item.title ?? (await _gallery.details(item)).fileName;
    await uploadObject(base.child('original'), await _gallery.original(item), SettableMetadata(contentType: contentTypeFor(name, item.kind)), onProgress: onProgress, cancel: cancel);
  }

  Future<void> finalize(String shareId) => _call('finalizeShare', {'shareId': shareId});
}
