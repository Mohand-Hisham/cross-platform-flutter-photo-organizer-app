import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/util/failure.dart';
import '../domain/media.dart';

/// [GalleryRepository] over MediaStore (Android) and PhotoKit (iOS).
class DeviceGalleryRepository implements GalleryRepository {
  DeviceGalleryRepository(this._prefs) {
    PhotoManager.addChangeCallback(_onChange);
  }

  final SharedPreferences _prefs;
  final _changes = StreamController<void>.broadcast();
  Timer? _debounce;
  static const _asked = 'gallery.timesAsked';
  static const _permission = PermissionRequestOption(
    // Without mediaLocation, Android strips GPS data from originals and a backup would not be faithful.
    androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
  );

  void _onChange(MethodCall _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _changes.add(null));
  }

  @override
  Stream<void> get changes => _changes.stream;

  GalleryAccess _map(PermissionState s) {
    switch (s) {
      case PermissionState.authorized:
        return GalleryAccess.full;
      case PermissionState.limited:
        return GalleryAccess.limited;
      case PermissionState.notDetermined:
        return GalleryAccess.undecided;
      case PermissionState.restricted:
        return GalleryAccess.blocked;
      case PermissionState.denied:
        final asked = _prefs.getInt(_asked) ?? 0;
        // iOS shows its dialog once. Android reports "denied" before ever asking and stops
        // showing the dialog after the second refusal.
        if (defaultTargetPlatform == TargetPlatform.iOS) return GalleryAccess.blocked;
        return asked == 0 ? GalleryAccess.undecided : asked >= 2 ? GalleryAccess.blocked : GalleryAccess.denied;
    }
  }

  @override
  Future<GalleryAccess> access() async {
    final a = _map(await PhotoManager.getPermissionState(requestOption: _permission));
    if (a.canRead) unawaited(PhotoManager.startChangeNotify());
    return a;
  }

  @override
  Future<GalleryAccess> requestAccess() async {
    await _prefs.setInt(_asked, (_prefs.getInt(_asked) ?? 0) + 1);
    final a = _map(await PhotoManager.requestPermissionExtend(requestOption: _permission));
    if (a.canRead) {
      // A later refusal (after revoking in settings) starts counting afresh.
      await _prefs.setInt(_asked, 0);
      unawaited(PhotoManager.startChangeNotify());
    }
    return a;
  }

  @override
  Future<void> manageLimited() async {
    await PhotoManager.presentLimited(type: RequestType.common);
    _changes.add(null);
  }

  @override
  Future<void> openSettings() => PhotoManager.openSetting();

  RequestType _type(MediaKind? k) => switch (k) {
    MediaKind.photo => RequestType.image,
    MediaKind.video => RequestType.video,
    null => RequestType.common,
  };

  FilterOptionGroup _options(GalleryFilter f) => FilterOptionGroup(
    imageOption: const FilterOption(sizeConstraint: SizeConstraint(ignoreSize: true)),
    videoOption: const FilterOption(sizeConstraint: SizeConstraint(ignoreSize: true)),
    containsPathModified: false,
    createTimeCond: f.from == null && f.to == null
        ? DateTimeCond.def().copyWith(ignore: true)
        : DateTimeCond(
            min: f.from ?? DateTime(1900),
            max: (f.to ?? DateTime.now().add(const Duration(days: 1))).subtract(const Duration(seconds: 1))),
    orders: const [OrderOption(type: OrderOptionType.createDate, asc: false)],
  )..setOption(AssetType.image, FilterOption(needTitle: f.text.isNotEmpty, sizeConstraint: const SizeConstraint(ignoreSize: true)))
   ..setOption(AssetType.video, FilterOption(needTitle: f.text.isNotEmpty, sizeConstraint: const SizeConstraint(ignoreSize: true)));

  static MediaItem _item(AssetEntity e) => MediaItem(
    id: e.id, kind: e.type == AssetType.video ? MediaKind.video : MediaKind.photo,
    width: e.orientatedWidth, height: e.orientatedHeight, takenAt: e.createDateTime, modifiedAt: e.modifiedDateTime,
    duration: e.videoDuration, title: e.title, systemFavorite: e.isFavorite);

  AssetEntity _entity(MediaItem m) =>
      AssetEntity(id: m.id, typeInt: m.isVideo ? AssetType.video.index : AssetType.image.index, width: m.width, height: m.height);

  Future<AssetPathEntity?> _album(GalleryFilter f) async {
    final paths = await PhotoManager.getAssetPathList(type: _type(f.kind), filterOption: _options(f));
    return paths.where((a) => a.id == f.albumId).firstOrNull;
  }

  @override
  Future<List<MediaItem>> load({required int offset, required int limit, GalleryFilter filter = const GalleryFilter()}) async {
    if (filter.albumId != null) {
      final album = await _album(filter);
      if (album == null) return const [];
      return (await album.getAssetListRange(start: offset, end: offset + limit)).map(_item).toList();
    }
    final list = await PhotoManager.getAssetListRange(start: offset, end: offset + limit, type: _type(filter.kind), filterOption: _options(filter));
    return list.map(_item).toList();
  }

  @override
  Future<int> count([GalleryFilter filter = const GalleryFilter()]) async {
    if (filter.albumId != null) return await (await _album(filter))?.assetCountAsync ?? 0;
    return PhotoManager.getAssetCount(type: _type(filter.kind), filterOption: _options(filter));
  }

  @override
  Future<List<DeviceAlbum>> albums() async {
    final paths = await PhotoManager.getAssetPathList(type: RequestType.common, filterOption: _options(const GalleryFilter()));
    final out = await Future.wait(paths.where((a) => !a.isAll).map((a) async {
      final count = await a.assetCountAsync;
      if (count == 0) return null;
      final first = await a.getAssetListRange(start: 0, end: 1);
      return DeviceAlbum(id: a.id, name: a.name, count: count, cover: first.isEmpty ? null : _item(first.first));
    }));
    return out.nonNulls.toList()..sort((a, b) => b.count.compareTo(a.count));
  }

  @override
  Future<List<MediaItem>> byIds(Iterable<String> ids) async {
    final out = <MediaItem>[];
    final all = ids.toList();
    // In chunks, so a large album doesn't flood the platform channel.
    for (var i = 0; i < all.length; i += 40) {
      final chunk = await Future.wait(all.skip(i).take(40).map(AssetEntity.fromId));
      out.addAll(chunk.nonNulls.map(_item));
    }
    return out;
  }

  @override
  Future<MediaDetails> details(MediaItem item) async {
    final e = await AssetEntity.fromId(item.id);
    if (e == null) throw const AppFailure('This item is no longer on your device.');
    final (title, size, mime, place) = await (
      e.titleAsync, e.fileSize.then<int?>((v) => v).onError((_, _) => null), e.mimeTypeAsync,
      e.latlngAsync().onError((_, _) => null),
    ).wait;
    final hasPlace = place != null && (place.latitude != 0 || place.longitude != 0);
    return MediaDetails(fileName: title, bytes: size, mimeType: mime, folder: e.relativePath,
        latitude: hasPlace ? place.latitude : null, longitude: hasPlace ? place.longitude : null);
  }

  @override
  ImageProvider thumbnail(MediaItem item, {int size = 256}) => _ThumbProvider(_entity(item), item.modifiedAt, size);

  @override
  ImageProvider full(MediaItem item) => _FullProvider(_entity(item), item.modifiedAt);

  @override
  Future<Uint8List> jpeg(MediaItem item, {required int maxSide, int quality = 85}) async {
    final longest = item.width > item.height ? item.width : item.height;
    final scale = longest <= 0 ? 1.0 : (maxSide / longest).clamp(0.0, 1.0);
    final w = longest <= 0 ? maxSide : (item.width * scale).round().clamp(1, maxSide);
    final h = longest <= 0 ? maxSide : (item.height * scale).round().clamp(1, maxSide);
    final data = await _entity(item).thumbnailDataWithOption(defaultTargetPlatform == TargetPlatform.iOS
        ? ThumbnailOption.ios(size: ThumbnailSize(w, h), quality: quality, deliveryMode: DeliveryMode.highQualityFormat)
        : ThumbnailOption(size: ThumbnailSize(w, h), quality: quality));
    if (data == null) throw const AppFailure("Couldn't read this item. It may have been deleted.");
    return data;
  }

  @override
  Future<Uint8List> originalBytes(MediaItem item) async {
    final data = await _entity(item).originBytes;
    if (data == null) throw const AppFailure("Couldn't read this photo. It may have been deleted.");
    return data;
  }

  @override
  Future<MediaSource> original(MediaItem item) async {
    final file = await _entity(item).originFile;
    if (file == null) throw const AppFailure("Couldn't read this item. It may still be downloading from the cloud.");
    return FileSource(file.path);
  }

  static String? get _folder => defaultTargetPlatform == TargetPlatform.android ? 'Pictures/Tessera' : null;

  @override
  Future<MediaItem> saveImage(Uint8List bytes, {required String name, DateTime? takenAt}) async =>
      _saved(await PhotoManager.editor.saveImage(bytes, filename: name, title: name, relativePath: _folder, creationDate: takenAt));

  @override
  Future<MediaItem> saveFile(String path, {required MediaKind kind, required String name, DateTime? takenAt}) async => _saved(
    kind == MediaKind.video
        ? await PhotoManager.editor.saveVideo(File(path), title: name,
            relativePath: _folder == null ? null : 'Movies/Tessera', creationDate: takenAt)
        : await PhotoManager.editor.saveImageWithPath(path, title: name, relativePath: _folder, creationDate: takenAt));

  /// The entity returned by a save can lack dimensions, so read it back.
  Future<MediaItem> _saved(AssetEntity e) async => _item(await AssetEntity.fromId(e.id) ?? e);

  @override
  Future<bool> get systemConfirmsDelete async => defaultTargetPlatform != TargetPlatform.android || (int.tryParse(await PhotoManager.systemVersion()) ?? 0) >= 30;
  @override
  Future<Set<String>> delete(Iterable<String> ids) async => (await PhotoManager.editor.deleteWithIds(ids.toList())).toSet();
}

/// Small native-decoded preview. Keyed by modification time, so an edited photo refreshes.
@immutable
class _ThumbProvider extends ImageProvider<_ThumbProvider> {
  const _ThumbProvider(this.entity, this.modified, this.size);
  final AssetEntity entity;
  final DateTime modified;
  final int size;

  @override
  Future<_ThumbProvider> obtainKey(ImageConfiguration c) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(_ThumbProvider key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final data = await entity.thumbnailDataWithSize(ThumbnailSize.square(size), quality: 88);
    if (data == null) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      throw const AppFailure('No preview.');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(data));
  }

  @override
  bool operator ==(Object other) => other is _ThumbProvider && other.entity.id == entity.id && other.modified == modified && other.size == size;
  @override
  int get hashCode => Object.hash(entity.id, modified, size);
}

/// Full-resolution image, falling back to a large native render for formats Flutter can't decode (RAW, TIFF).
@immutable
class _FullProvider extends ImageProvider<_FullProvider> {
  const _FullProvider(this.entity, this.modified);
  final AssetEntity entity;
  final DateTime modified;

  @override
  Future<_FullProvider> obtainKey(ImageConfiguration c) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(_FullProvider key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    // Beyond 4096 px a phone screen gains nothing, and very large photos would exhaust memory.
    ui.TargetImageSize fit(int w, int h) {
      final longest = w > h ? w : h;
      return longest <= 4096 ? ui.TargetImageSize(width: w, height: h) : ui.TargetImageSize(width: w * 4096 ~/ longest, height: h * 4096 ~/ longest);
    }

    try {
      final bytes = await entity.originBytes;
      if (bytes != null) return await decode(await ui.ImmutableBuffer.fromUint8List(bytes), getTargetSize: fit);
    } catch (_) {
      // Fall through to the system's own renderer.
    }
    final data = await entity.thumbnailDataWithSize(const ThumbnailSize(2048, 2048), quality: 92);
    if (data == null) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      throw const AppFailure('This photo can’t be shown.');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(data));
  }

  @override
  bool operator ==(Object other) => other is _FullProvider && other.entity.id == entity.id && other.modified == modified;
  @override
  int get hashCode => Object.hash(entity.id, modified, 'full');
}
