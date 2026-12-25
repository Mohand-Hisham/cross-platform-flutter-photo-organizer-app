import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../util/failure.dart';
import 'firebase_providers.dart';

/// Fetches private objects through the signed-in user's own permission.
///
/// Download URLs are deliberately never used: they carry a permanent token that would keep working
/// after a share is revoked. Files are cached on this device and wiped at sign-out.
class PrivateFiles {
  PrivateFiles(this._storage);
  final FirebaseStorage _storage;
  final _inFlight = <String, Future<File>>{};

  Future<Directory> _dir() async => Directory(p.join((await getTemporaryDirectory()).path, 'private')).create(recursive: true);
  Future<File> _target(String path) async => File(p.join((await _dir()).path, sha1.convert(utf8.encode(path)).toString()));

  Future<Uint8List> bytes(String path, {int maxBytes = 60 * 1024 * 1024}) async {
    if (kIsWeb) {
      final data = await _storage.ref(path).getData(maxBytes);
      if (data == null) throw const AppFailure('This is no longer available.');
      return data;
    }
    return (await file(path)).readAsBytes();
  }

  /// Downloads once, even when several widgets ask at the same moment.
  Future<File> file(String path, {void Function(double progress)? onProgress}) => _inFlight.putIfAbsent(path, () async {
    try {
      final target = await _target(path);
      if (await target.exists()) return target;
      final part = File('${target.path}.part');
      final task = _storage.ref(path).writeToFile(part);
      final sub = task.snapshotEvents.listen(
          (s) => s.totalBytes > 0 ? onProgress?.call(s.bytesTransferred / s.totalBytes) : null, onError: (_) {});
      try {
        await task;
      } finally {
        await sub.cancel();
      }
      return await part.rename(target.path);
    } finally {
      unawaited(Future.microtask(() => _inFlight.remove(path)));
    }
  });

  /// Forgets one object, for example after a share is declined.
  Future<void> evict(String path) async {
    if (kIsWeb) return;
    final f = await _target(path);
    if (await f.exists()) await f.delete();
  }

  Future<void> clear() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    if (kIsWeb) return;
    final d = await _dir();
    if (await d.exists()) await d.delete(recursive: true);
  }
}

final privateFilesProvider = Provider((ref) => PrivateFiles(ref.watch(storageProvider)));

/// An image in Firebase Storage, loaded with the current user's permission.
@immutable
class PrivateImage extends ImageProvider<PrivateImage> {
  const PrivateImage(this.files, this.path, {this.version = 0});
  final PrivateFiles files;
  final String path;

  /// Bump to reload an object that was overwritten in place, such as an avatar.
  final int version;

  @override
  Future<PrivateImage> obtainKey(ImageConfiguration c) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(PrivateImage key, ImageDecoderCallback decode) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      return await decode(await ui.ImmutableBuffer.fromUint8List(await files.bytes(path)));
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is PrivateImage && other.path == path && other.version == version;
  @override
  int get hashCode => Object.hash(path, version);
}
