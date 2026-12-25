import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

enum MediaKind { photo, video }

/// A photo or video on this device.
@immutable
class MediaItem {
  const MediaItem({
    required this.id, required this.kind, required this.width, required this.height, required this.takenAt,
    required this.modifiedAt, this.duration = Duration.zero, this.title, this.systemFavorite = false,
  });
  final String id;
  final MediaKind kind;
  final int width, height;
  final DateTime takenAt, modifiedAt;
  final Duration duration;
  final String? title;

  /// The favourite flag kept by the operating system, before any choice made in Tessera.
  final bool systemFavorite;

  bool get isVideo => kind == MediaKind.video;
  double get aspectRatio => width <= 0 || height <= 0 ? 1 : width / height;

  @override
  bool operator ==(Object other) => other is MediaItem && other.id == id && other.modifiedAt == modifiedAt;
  @override
  int get hashCode => Object.hash(id, modifiedAt);
}

class MediaDetails {
  const MediaDetails({required this.fileName, required this.bytes, this.mimeType, this.folder, this.latitude, this.longitude});
  final String fileName;
  final int? bytes;
  final String? mimeType, folder;
  final double? latitude, longitude;
}

/// An album that belongs to the operating system's photo library.
@immutable
class DeviceAlbum {
  const DeviceAlbum({required this.id, required this.name, required this.count, this.cover});
  final String id, name;
  final int count;
  final MediaItem? cover;
}

/// What the operating system currently lets Tessera see.
enum GalleryAccess {
  /// Never asked.
  undecided,

  /// Everything.
  full,

  /// Only the items the person picked in the system sheet.
  limited,

  /// Refused, but the system will still show its dialog if we ask again.
  denied,

  /// Refused for good, or blocked by a profile. Only system settings can change it.
  blocked;

  bool get canRead => this == full || this == limited;
}

/// Narrows the library. Everything except [text] is applied by the operating system.
@immutable
class GalleryFilter {
  const GalleryFilter({this.kind, this.from, this.to, this.albumId, this.text = '', this.favorites = false});
  final MediaKind? kind;

  /// [from] is inclusive, [to] is exclusive.
  final DateTime? from, to;
  final String? albumId;
  final String text;
  final bool favorites;

  bool get isEmpty => kind == null && from == null && to == null && albumId == null && text.isEmpty && !favorites;

  @override
  bool operator ==(Object other) =>
      other is GalleryFilter && other.kind == kind && other.from == from && other.to == to && other.albumId == albumId &&
      other.text == text && other.favorites == favorites;
  @override
  int get hashCode => Object.hash(kind, from, to, albumId, text, favorites);
}

/// Where the bytes to upload come from.
sealed class MediaSource {
  const MediaSource();
}

class FileSource extends MediaSource {
  const FileSource(this.path);
  final String path;
}

class BytesSource extends MediaSource {
  const BytesSource(this.bytes);
  final Uint8List bytes;
}

/// The device's photo library. The rest of the app never talks to platform APIs directly.
abstract interface class GalleryRepository {
  Future<GalleryAccess> access();
  Future<GalleryAccess> requestAccess();

  /// Opens the system sheet for changing which items a limited grant includes.
  Future<void> manageLimited();
  Future<void> openSettings();

  /// Fires when the library changes outside Tessera.
  Stream<void> get changes;

  /// Newest first. Returns fewer than [limit] items only at the end.
  Future<List<MediaItem>> load({required int offset, required int limit, GalleryFilter filter = const GalleryFilter()});
  Future<int> count([GalleryFilter filter = const GalleryFilter()]);
  Future<List<DeviceAlbum>> albums();

  /// Items that still exist, in the order asked for.
  Future<List<MediaItem>> byIds(Iterable<String> ids);
  Future<MediaDetails> details(MediaItem item);

  /// Square-ish preview whose shorter side is about [size] pixels.
  ImageProvider thumbnail(MediaItem item, {int size = 256});
  ImageProvider full(MediaItem item);

  /// A JPEG no larger than [maxSide], without the original's metadata (including location).
  Future<Uint8List> jpeg(MediaItem item, {required int maxSide, int quality = 85});
  Future<Uint8List> originalBytes(MediaItem item);

  /// The untouched original. May download from iCloud or Google Photos first.
  Future<MediaSource> original(MediaItem item);

  Future<MediaItem> saveImage(Uint8List bytes, {required String name, DateTime? takenAt});
  Future<MediaItem> saveFile(String path, {required MediaKind kind, required String name, DateTime? takenAt});

  /// Whether the system asks the person before [delete] goes ahead. Android 10 and older don't.
  Future<bool> get systemConfirmsDelete;

  /// Asks the system to delete. Returns the ids actually removed.
  Future<Set<String>> delete(Iterable<String> ids);
}
