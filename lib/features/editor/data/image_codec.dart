import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../domain/edit_recipe.dart';
import '../domain/pixel_pipeline.dart';

/// Decodes [bytes], shrinking only when the result would exceed [maxPixels].
Future<ui.Image> decodeImage(Uint8List bytes, {int? maxPixels}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    if (maxPixels == null || w * h <= maxPixels) return ui.TargetImageSize(width: w, height: h);
    final k = math.sqrt(maxPixels / (w * h));
    return ui.TargetImageSize(width: math.max(1, (w * k).floor()), height: math.max(1, (h * k).floor()));
  });
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

class _Job {
  const _Job(this.pixels, this.width, this.height, this.recipe, this.takenAt, this.quality);

  /// A `TransferableTypedData` where isolates exist (it moves without copying), plain bytes on the web.
  final Object pixels;
  final int width, height, quality;
  final EditRecipe recipe;
  final DateTime takenAt;
}

/// Applies [recipe] to [image] and encodes a JPEG, all off the UI thread.
Future<Uint8List> encodeJpeg(ui.Image image, {EditRecipe recipe = const EditRecipe(), required DateTime takenAt, int quality = 95}) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  if (data == null) throw StateError('The image could not be read back.');
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return compute(_encode, _Job(kIsWeb ? bytes : TransferableTypedData.fromList([bytes]), image.width, image.height, recipe, takenAt, quality));
}

Uint8List _encode(_Job j) {
  final raw = j.pixels;
  final bytes = raw is TransferableTypedData ? raw.materialize().asUint8List() : raw as Uint8List;
  final out = PixelPipeline.render(PixelBuffer(bytes, j.width, j.height), j.recipe);
  final image = img.Image.fromBytes(width: out.width, height: out.height, bytes: out.rgba.buffer, bytesOffset: out.rgba.offsetInBytes, numChannels: 4);
  final t = j.takenAt;
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${t.year.toString().padLeft(4, '0')}:${two(t.month)}:${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  image.exif.imageIfd['DateTime'] = stamp;
  image.exif.exifIfd['DateTimeOriginal'] = stamp;
  return img.encodeJpg(image, quality: j.quality);
}
