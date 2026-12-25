import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:tessera/features/gallery/domain/media.dart';

/// An in-memory photo library with small generated pictures. Every platform behaviour a screen
/// depends on (permission, filters, paging, saving, deleting) works for real against [items].
class FakeGallery implements GalleryRepository {
  FakeGallery({List<MediaItem>? items, this.state = GalleryAccess.full, this.stateAfterRequest = GalleryAccess.full, this.deviceAlbums = const {}})
    : items = [...?items] {
    _sort();
  }

  /// [count] items, newest first, about [perDay] a day going back from [newest]. Every seventh is a video.
  factory FakeGallery.seeded({int count = 40, DateTime? newest, int perDay = 6, GalleryAccess state = GalleryAccess.full}) {
    final from = newest ?? DateTime(2026, 6, 15, 18);
    return FakeGallery(state: state, items: [for (var i = 0; i < count; i++) photo('$i', takenAt: from.subtract(Duration(days: i ~/ perDay, minutes: (i % perDay) * 25)),
        video: i % 7 == 6, portrait: i % 3 == 1)]);
  }

  static MediaItem photo(String id, {DateTime? takenAt, bool video = false, bool portrait = false, bool favorite = false, String? title, int? width, int? height}) {
    final d = takenAt ?? DateTime(2026, 6, 15, 12);
    return MediaItem(id: id, kind: video ? MediaKind.video : MediaKind.photo, width: width ?? (portrait ? 90 : 120), height: height ?? (portrait ? 120 : 90), takenAt: d, modifiedAt: d,
        duration: video ? const Duration(seconds: 42) : Duration.zero, title: title ?? 'IMG_$id.${video ? 'mp4' : 'jpg'}', systemFavorite: favorite);
  }

  final List<MediaItem> items;

  /// Album name to item ids. The name doubles as the id.
  final Map<String, List<String>> deviceAlbums;
  GalleryAccess state, stateAfterRequest;

  /// Bytes written by [saveImage], and paths given to [saveFile], by new item id.
  final saved = <String, Uint8List>{};
  final savedFiles = <String, String>{};
  int requests = 0, settingsOpened = 0, limitedOpened = 0;

  /// Set false to act like someone cancelling the system's delete dialog.
  bool allowDelete = true;

  /// When set, [originalBytes] throws it.
  Object? originalError;

  final _changes = StreamController<void>.broadcast();
  final _cache = <String, Uint8List>{};

  void _sort() => items.sort((a, b) => b.takenAt.compareTo(a.takenAt));

  /// Simulates the library changing outside the app.
  void addExternally(MediaItem m) {
    items.add(m);
    _sort();
    _changes.add(null);
  }

  @override
  Future<GalleryAccess> access() async => state;
  @override
  Future<GalleryAccess> requestAccess() async {
    requests++;
    return state = stateAfterRequest;
  }

  @override
  Future<void> manageLimited() async => limitedOpened++;
  @override
  Future<void> openSettings() async => settingsOpened++;
  @override
  Stream<void> get changes => _changes.stream;

  Iterable<MediaItem> _where(GalleryFilter f) => items.where((m) =>
      (f.kind == null || m.kind == f.kind) && (f.from == null || !m.takenAt.isBefore(f.from!)) && (f.to == null || m.takenAt.isBefore(f.to!)) &&
      (f.albumId == null || (deviceAlbums[f.albumId] ?? const []).contains(m.id)));

  @override
  Future<List<MediaItem>> load({required int offset, required int limit, GalleryFilter filter = const GalleryFilter()}) async => _where(filter).skip(offset).take(limit).toList();
  @override
  Future<int> count([GalleryFilter filter = const GalleryFilter()]) async => _where(filter).length;
  @override
  Future<List<DeviceAlbum>> albums() async => [
    for (final MapEntry(:key, :value) in deviceAlbums.entries)
      DeviceAlbum(id: key, name: key, count: value.length, cover: items.where((m) => value.contains(m.id)).firstOrNull),
  ];
  @override
  Future<List<MediaItem>> byIds(Iterable<String> ids) async => [for (final id in ids) ...items.where((m) => m.id == id)];
  @override
  Future<MediaDetails> details(MediaItem item) async => MediaDetails(fileName: item.title ?? item.id, bytes: 2400000, mimeType: item.isVideo ? 'video/mp4' : 'image/jpeg', folder: 'DCIM/Camera');

  /// A two-colour gradient with a disc, distinct for each id. Lossless, so tests can compare pixels.
  Uint8List picture(MediaItem m, {int maxSide = 160}) => _cache.putIfAbsent('${m.id}@$maxSide', () {
    if (saved[m.id] case final s?) return s;
    final longest = m.width > m.height ? m.width : m.height;
    final k = longest > maxSide ? maxSide / longest : 1.0;
    final w = (m.width * k).round().clamp(1, 4096), h = (m.height * k).round().clamp(1, 4096);
    final hue = (m.id.hashCode % 360).toDouble();
    List<int> tone(double shift, double s, double l) {
      final c = HSLColor.fromAHSL(1, (hue + shift) % 360, s, l).toColor();
      return [for (final v in [c.r, c.g, c.b]) (v * 255).round()];
    }

    final a = tone(0, .55, .62), b = tone(47, .5, .3), c = tone(180, .6, .72);
    final out = img.Image(width: w, height: h);
    for (final p in out) {
      final t = (p.x / w + p.y / h) / 2, dx = p.x - w * .62, dy = p.y - h * .4, r = h * .2;
      final disc = dx * dx + dy * dy < r * r;
      int mix(int i) => disc ? c[i] : (a[i] + (b[i] - a[i]) * t).round();
      p.setRgb(mix(0), mix(1), mix(2));
    }
    return img.encodePng(out, level: 1);
  });

  @override
  ImageProvider thumbnail(MediaItem item, {int size = 256}) => MemoryImage(picture(item));
  @override
  ImageProvider full(MediaItem item) => MemoryImage(picture(item));
  @override
  Future<Uint8List> jpeg(MediaItem item, {required int maxSide, int quality = 85}) async => picture(item, maxSide: maxSide);
  @override
  Future<Uint8List> originalBytes(MediaItem item) async => originalError == null ? picture(item, maxSide: 4096) : throw originalError!;
  @override
  Future<MediaSource> original(MediaItem item) async => BytesSource(await originalBytes(item));

  MediaItem _store(MediaItem m) {
    items.add(m);
    _sort();
    _changes.add(null);
    return m;
  }

  @override
  Future<MediaItem> saveImage(Uint8List bytes, {required String name, DateTime? takenAt}) async {
    final info = img.JpegDecoder().startDecode(bytes) ?? img.findDecoderForData(bytes)?.startDecode(bytes);
    final id = 'saved-${saved.length + savedFiles.length + 1}';
    saved[id] = bytes;
    return _store(photo(id, takenAt: takenAt ?? DateTime.now(), title: name, width: info?.width, height: info?.height));
  }

  @override
  Future<MediaItem> saveFile(String path, {required MediaKind kind, required String name, DateTime? takenAt}) async {
    final id = 'saved-${saved.length + savedFiles.length + 1}';
    savedFiles[id] = path;
    return _store(photo(id, takenAt: takenAt ?? DateTime.now(), title: name, video: kind == MediaKind.video));
  }

  @override
  Future<bool> get systemConfirmsDelete async => true;
  @override
  Future<Set<String>> delete(Iterable<String> ids) async {
    if (!allowDelete) return {};
    final gone = {for (final m in items) if (ids.contains(m.id)) m.id};
    items.removeWhere((m) => gone.contains(m.id));
    if (gone.isNotEmpty) _changes.add(null);
    return gone;
  }
}
