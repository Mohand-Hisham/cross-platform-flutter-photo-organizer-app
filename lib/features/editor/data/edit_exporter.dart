import 'dart:ui' as ui;

import '../../albums/domain/library_store.dart';
import '../../gallery/domain/media.dart';
import '../domain/edit_recipe.dart';
import 'image_codec.dart';

/// Replays an edit at full resolution and saves the result beside the original, which is never changed.
class EditExporter {
  const EditExporter(this._gallery, this._library);
  final GalleryRepository _gallery;
  final LibraryStore _library;

  /// Larger photos are reduced to this, so a phone doesn't run out of memory half-way through a save.
  static const maxPixels = 24000000;

  Future<ui.Image> _decode(MediaItem item) async {
    try {
      return await decodeImage(await _gallery.originalBytes(item), maxPixels: maxPixels);
    } catch (_) {
      // RAW and other formats Flutter can't read: use the system's own rendering.
      return decodeImage(await _gallery.jpeg(item, maxSide: 4096, quality: 95));
    }
  }

  Future<MediaItem> save(MediaItem item, EditRecipe recipe) async {
    final image = await _decode(item);
    final bytes = await encodeJpeg(image, recipe: recipe, takenAt: item.takenAt).whenComplete(image.dispose);
    final saved = await _gallery.saveImage(bytes, name: editedName(item.title), takenAt: item.takenAt);
    await _library.recordCreation(saved.id, CreationKind.edit);
    return saved;
  }

  /// "IMG_12.HEIC" becomes "IMG_12_edit.jpg"; editing an edit doesn't pile up suffixes.
  static String editedName(String? title) {
    final base = (title ?? '').replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,5}$'), '').replaceFirst(RegExp(r'_edit$'), '');
    return '${base.isEmpty ? 'photo' : base}_edit.jpg';
  }
}
