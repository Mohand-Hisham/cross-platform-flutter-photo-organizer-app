import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../albums/domain/library_store.dart';
import '../../editor/data/image_codec.dart';
import '../../gallery/domain/media.dart';
import '../domain/collage.dart';
import '../presentation/collage_painter.dart';

/// Renders a collage at full export size and saves it as a new photo.
class CollageExporter {
  const CollageExporter(this._gallery, this._library);
  final GalleryRepository _gallery;
  final LibraryStore _library;

  /// Longest side to load each photo at, so that cells are sharp at [size] without decoding more than they show.
  static Map<String, int> sizesNeeded(Collage collage, Map<String, MediaItem> items, ui.Size size) {
    final frames = collage.frames(size), out = <String, int>{};
    for (final (i, cell) in collage.cells.indexed) {
      final m = items[cell.mediaId]!, f = frames[i];
      final w = math.max(1, m.width), h = math.max(1, m.height);
      final longest = (math.max(f.width / w, f.height / h) * cell.zoom * math.max(w, h)).ceil().clamp(1, 4096);
      out[cell.mediaId] = math.max(out[cell.mediaId] ?? 0, longest);
    }
    return out;
  }

  Future<ui.Image> render(Collage collage, Map<String, MediaItem> items, {ui.Size? size}) async {
    final target = size ?? collage.aspect.exportSize;
    final images = <String, ui.Image>{};
    try {
      for (final MapEntry(:key, :value) in sizesNeeded(collage, items, target).entries) {
        images[key] = await decodeImage(await _gallery.jpeg(items[key]!, maxSide: value, quality: 95));
      }
      final recorder = ui.PictureRecorder();
      paintCollage(ui.Canvas(recorder), target, collage, images);
      final picture = recorder.endRecording();
      return await picture.toImage(target.width.round(), target.height.round()).whenComplete(picture.dispose);
    } finally {
      for (final i in images.values) {
        i.dispose();
      }
    }
  }

  Future<MediaItem> save(Collage collage, Map<String, MediaItem> items, {ui.Size? size}) async {
    final now = DateTime.now();
    final image = await render(collage, items, size: size);
    final bytes = await encodeJpeg(image, takenAt: now).whenComplete(image.dispose);
    final saved = await _gallery.saveImage(bytes, name: 'collage_${now.millisecondsSinceEpoch}.jpg', takenAt: now);
    await _library.recordCreation(saved.id, CreationKind.collage);
    return saved;
  }
}
