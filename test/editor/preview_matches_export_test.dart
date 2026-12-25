import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tessera/features/editor/data/edit_exporter.dart';
import 'package:tessera/features/editor/data/image_codec.dart';
import 'package:tessera/features/editor/domain/color_matrix.dart';
import 'package:tessera/features/editor/domain/edit_recipe.dart';
import 'package:tessera/features/editor/domain/pixel_pipeline.dart';
import 'package:tessera/features/editor/presentation/edit_painter.dart';

import '../support/fake_gallery.dart';
import '../support/fake_library.dart';

Future<Uint8List> rgba(ui.Image i) async => (await i.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();

/// Mean and 99th-percentile channel difference between what the screen draws and what is saved.
Future<(double, int)> difference(ui.Image image, EditRecipe r) async {
  final saved = PixelPipeline.render(PixelBuffer(await rgba(image), image.width, image.height), r);
  final rec = ui.PictureRecorder();
  paintEdit(ui.Canvas(rec), ui.Rect.fromLTWH(0, 0, saved.width.toDouble(), saved.height.toDouble()), image, r);
  final shown = await rgba(await rec.endRecording().toImage(saved.width, saved.height));
  expect(shown.length, saved.rgba.length);
  final d = [for (var i = 0; i < shown.length; i++) if (i % 4 != 3) (shown[i] - saved.rgba[i]).abs()]..sort();
  return (d.reduce((a, b) => a + b) / d.length, d[(d.length * .99).floor()]);
}

void main() {
  const crop = ui.Rect.fromLTRB(.1, .2, .7, .9);
  final recipes = <String, EditRecipe>{
    'untouched': const EditRecipe(),
    'turned once': const EditRecipe().turn(),
    'turned twice': const EditRecipe().turn().turn(),
    'turned three times': const EditRecipe().turn().turn().turn(),
    'flipped': const EditRecipe().flip(),
    'turned, then flipped': const EditRecipe().turn().flip(),
    'cropped, turned and flipped': const EditRecipe(crop: crop).turn().flip(),
    'straightened': const EditRecipe(straighten: 12),
    'straightened, turned, flipped, cropped': const EditRecipe(straighten: -23, crop: crop).turn().flip(),
    for (final f in PhotoFilter.values) 'filter ${f.label}': EditRecipe(filter: f, filterStrength: .8),
    'adjusted': const EditRecipe().adjust(Adjustment.exposure, .3).adjust(Adjustment.contrast, -.4).adjust(Adjustment.temperature, .7).adjust(Adjustment.fade, .4),
    'vignetted': const EditRecipe(crop: crop).adjust(Adjustment.vignette, 1),
    'blurred': const EditRecipe(blur: .8),
    'blurred around a spot': const EditRecipe(blur: .9, blurMode: BlurMode.focus, focus: ui.Offset(.35, .6)).adjust(Adjustment.saturation, .5),
  };

  test('the preview shows what will be saved', () async {
    final gallery = FakeGallery();
    final image = await decodeImage(gallery.picture(FakeGallery.photo('x', width: 240, height: 160), maxSide: 4096));
    for (final MapEntry(key: name, value: r) in recipes.entries) {
      final (mean, p99) = await difference(image, r);
      printOnFailure('$name: mean $mean, p99 $p99');
      expect(mean, lessThan(2), reason: name);
      // Hard edges resample slightly differently on the two paths.
      expect(p99, lessThan(r.straighten != 0 || r.blur > 0 ? 40 : 4), reason: name);
    }
  });

  test('exporting writes a dated JPEG beside the original at full size', () async {
    final taken = DateTime(2024, 3, 9, 7, 5, 2);
    final item = FakeGallery.photo('a', width: 300, height: 200, takenAt: taken, title: 'IMG_7.HEIC');
    final gallery = FakeGallery(items: [item]), library = FakeLibrary();
    final before = gallery.picture(item, maxSide: 4096);
    final saved = await EditExporter(gallery, library).save(item, const EditRecipe(crop: ui.Rect.fromLTRB(0, 0, .5, 1)).turn());
    expect((saved.width, saved.height, saved.title, saved.takenAt), (200, 150, 'IMG_7_edit.jpg', taken));
    final exif = img.decodeJpgExif(gallery.saved[saved.id]!)!;
    expect(exif.exifIfd['DateTimeOriginal'].toString(), '2024:03:09 07:05:02');
    expect(await library.creations(), [saved.id]);
    expect(gallery.items.length, 2);
    expect(gallery.picture(item, maxSide: 4096), same(before));
  });

  test('falls back to the system rendering when the original cannot be decoded', () async {
    final item = FakeGallery.photo('raw', title: 'DSC_1.NEF');
    final gallery = FakeGallery(items: [item])..originalError = StateError('unsupported');
    expect((await EditExporter(gallery, FakeLibrary()).save(item, const EditRecipe().flip())).width, item.width);
  });

  test('very large photos are reduced to the pixel budget with their shape kept', () async {
    final big = img.encodePng(img.Image(width: 900, height: 600), level: 1);
    final i = await decodeImage(big, maxPixels: 60000);
    expect(i.width * i.height, lessThanOrEqualTo(60000));
    expect(i.width / i.height, closeTo(1.5, .02));
    expect(math.max(i.width, i.height), greaterThan(290));
  });

  test('names edits without piling up suffixes', () {
    expect(EditExporter.editedName('IMG_1.jpg'), 'IMG_1_edit.jpg');
    expect(EditExporter.editedName('IMG_1_edit.jpg'), 'IMG_1_edit.jpg');
    expect(EditExporter.editedName(null), 'photo_edit.jpg');
  });
}
