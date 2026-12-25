import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' as sql;

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/util/failure.dart';
import '../../gallery/domain/media.dart';
import '../domain/backup_runner.dart';

/// SHA-256 of the original, streamed in the background so large videos never fill memory.
Future<String> hashSource(MediaSource source) async {
  switch (source) {
    case FileSource(:final path):
      return Isolate.run(() async => (await sha256.bind(File(path).openRead()).first).toString());
    case BytesSource(:final bytes):
      return compute(_hashBytes, bytes);
  }
}

String _hashBytes(Uint8List b) => sha256.convert(b).toString();

class SqliteBackupLedger implements BackupLedger {
  SqliteBackupLedger(this._db);
  final sql.Database _db;
  @override
  Future<Map<String, ({int modifiedAt, String hash})>> entries(String uid) async => {
    for (final r in await _db.query('backup_ledger', where: 'uid = ?', whereArgs: [uid]))
      r['asset_id']! as String: (modifiedAt: r['modified_at']! as int, hash: r['hash']! as String),
  };
  @override
  Future<void> record(String uid, MediaItem item, String hash) => _db.insert('backup_ledger',
      {'uid': uid, 'asset_id': item.id, 'modified_at': item.modifiedAt.millisecondsSinceEpoch, 'hash': hash}, conflictAlgorithm: sql.ConflictAlgorithm.replace);
  @override
  Future<void> removeHashes(String uid, Iterable<String> hashes) async {
    final b = _db.batch();
    for (final h in hashes) {
      b.delete('backup_ledger', where: 'uid = ? AND hash = ?', whereArgs: [uid, h]);
    }
    await b.commit(noResult: true);
  }
}

/// A photo or video in the user's private cloud backup.
@immutable
class CloudItem {
  const CloudItem({required this.hash, required this.uid, required this.name, required this.kind, required this.size, required this.width, required this.height, required this.duration, required this.takenAt});
  final String hash, uid, name;
  final MediaKind kind;
  final int size, width, height;
  final Duration duration;
  final DateTime takenAt;
  String get originalPath => 'users/$uid/media/$hash/original';
  String get thumbPath => 'users/$uid/media/$hash/thumb';
  double get aspectRatio => width <= 0 || height <= 0 ? 1 : width / height;
}

String contentTypeFor(String name, MediaKind kind) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  if (kind == MediaKind.video) {
    return switch (ext) { 'mov' => 'video/quicktime', 'webm' => 'video/webm', '3gp' => 'video/3gpp', 'mkv' => 'video/x-matroska', _ => 'video/mp4' };
  }
  return switch (ext) {
    'png' => 'image/png', 'gif' => 'image/gif', 'webp' => 'image/webp', 'heic' => 'image/heic', 'heif' => 'image/heif', 'bmp' => 'image/bmp',
    'tif' || 'tiff' => 'image/tiff', 'avif' => 'image/avif', 'dng' => 'image/x-adobe-dng', _ => 'image/jpeg',
  };
}

/// Runs one upload, reporting progress and honouring [cancel]. Firebase resumes it by itself after a dropped connection.
Future<void> uploadObject(Reference ref, MediaSource source, SettableMetadata meta, {void Function(double)? onProgress, CancelToken? cancel}) async {
  final task = switch (source) { FileSource(:final path) => ref.putFile(File(path), meta), BytesSource(:final bytes) => ref.putData(bytes, meta) };
  final sub = task.snapshotEvents.listen((s) => s.totalBytes > 0 ? onProgress?.call(s.bytesTransferred / s.totalBytes) : null, onError: (_) {});
  var finished = false;
  unawaited(cancel?.whenCancelled.then((_) => finished ? null : task.cancel()));
  try {
    await task;
  } on FirebaseException catch (e) {
    if (e.code == 'canceled') throw const Cancelled();
    rethrow;
  } finally {
    finished = true;
    await sub.cancel();
  }
}

class CloudBackup implements BackupRemote {
  CloudBackup(this.uid, this._db, this._storage, this._call, this._gallery);
  final String uid;
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final CallFunction _call;
  final GalleryRepository _gallery;

  CollectionReference<Map<String, dynamic>> get _media => _db.collection('users/$uid/media');

  @override
  Future<bool> exists(String hash) async => (await _media.doc(hash).get(const GetOptions(source: Source.server))).exists;

  @override
  Future<void> upload({required MediaItem item, required String hash, required MediaSource source, required String name, void Function(double)? onProgress, required CancelToken cancel}) async {
    final base = _storage.ref('users/$uid/media/$hash');
    try {
      final thumb = await _gallery.jpeg(item, maxSide: 512, quality: 80);
      await _ignoreExisting(() => uploadObject(base.child('thumb'), BytesSource(thumb), SettableMetadata(contentType: 'image/jpeg'), cancel: cancel), base.child('thumb'));
      // The original goes last: its arrival is what adds the item to the backup index.
      await _ignoreExisting(() => uploadObject(base.child('original'), source, SettableMetadata(
        contentType: contentTypeFor(name, item.kind),
        customMetadata: {'name': name, 'width': '${item.width}', 'height': '${item.height}', 'durationMs': '${item.duration.inMilliseconds}', 'takenAt': '${item.takenAt.millisecondsSinceEpoch}'},
      ), onProgress: onProgress, cancel: cancel), base.child('original'));
    } on FirebaseException catch (e) {
      if (e.code != 'unauthorized' && e.code != 'permission-denied') rethrow;
      final a = (await _db.doc('accounts/$uid').get(const GetOptions(source: Source.server))).data() ?? const {};
      final free = ((a['quotaBytes'] as num?) ?? 0) - ((a['usedBytes'] as num?) ?? 0);
      final size = switch (source) { FileSource(:final path) => await File(path).length(), BytesSource(:final bytes) => bytes.length };
      if (size > free) throw const QuotaExceeded();
      rethrow;
    }
  }

  /// Objects are write-once, so a retry after a half-finished attempt is refused for parts that already arrived.
  Future<void> _ignoreExisting(Future<void> Function() send, Reference ref) async {
    try {
      await send();
    } on FirebaseException catch (e) {
      if (e.code != 'unauthorized' && e.code != 'permission-denied') rethrow;
      try {
        await ref.getMetadata();
      } on FirebaseException {
        throw e;
      }
    }
  }

  CloudItem _item(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    return CloudItem(hash: d.id, uid: uid, name: m['name'] as String? ?? 'Photo', kind: m['kind'] == 'video' ? MediaKind.video : MediaKind.photo,
        size: n('size'), width: n('width'), height: n('height'), duration: Duration(milliseconds: n('durationMs')),
        takenAt: DateTime.fromMillisecondsSinceEpoch(n('takenAt')));
  }

  /// Newest first, live. Works offline from Firestore's cache.
  Stream<List<CloudItem>> watch(int limit) =>
      _media.orderBy('takenAt', descending: true).limit(limit).snapshots().map((s) => s.docs.map(_item).toList());

  Future<void> delete(List<String> hashes) async {
    for (var i = 0; i < hashes.length; i += 200) {
      await _call('deleteCloudMedia', {'hashes': hashes.sublist(i, i + 200 > hashes.length ? hashes.length : i + 200)});
    }
  }
}
