import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'color_matrix.dart';

enum Adjustment {
  brightness('Brightness'), contrast('Contrast'), exposure('Exposure'), saturation('Saturation'),
  temperature('Temperature'), tint('Tint'), fade('Fade', signed: false), vignette('Vignette', signed: false);

  const Adjustment(this.label, {this.signed = true});
  final String label;

  /// Whether the control runs −1…1 rather than 0…1.
  final bool signed;
}

enum BlurMode { whole, focus }

/// Every change made to a photo, as data. The original is never touched; the recipe is replayed on export.
@immutable
class EditRecipe {
  const EditRecipe({
    this.quarterTurns = 0, this.flipped = false, this.straighten = 0, this.crop = const Rect.fromLTRB(0, 0, 1, 1),
    this.adjustments = const {}, this.filter = PhotoFilter.none, this.filterStrength = 1,
    this.blur = 0, this.blurMode = BlurMode.whole, this.focus = const Offset(.5, .5),
  });

  /// Clockwise.
  final int quarterTurns;

  /// Mirrored left-to-right, after turning.
  final bool flipped;

  /// Degrees, −45…45. The photo is enlarged just enough to leave no empty corners.
  final double straighten;

  /// Fraction of the turned and straightened frame that is kept.
  final Rect crop;
  final Map<Adjustment, double> adjustments;
  final PhotoFilter filter;
  final double filterStrength;

  /// 0…1.
  final double blur;
  final BlurMode blurMode;

  /// Centre of the sharp area, as a fraction of the cropped result.
  final Offset focus;

  static const focusInner = .22, focusOuter = .55;
  static const vignetteStart = .45, vignetteDepth = .8;

  double value(Adjustment a) => adjustments[a] ?? 0;
  bool get isIdentity => this == const EditRecipe();
  bool get hasGeometry => quarterTurns != 0 || flipped || straighten != 0 || crop != const Rect.fromLTRB(0, 0, 1, 1);

  ColorMatrix get matrix => Matrices.chain([
    Matrices.exposure(value(Adjustment.exposure)),
    Matrices.brightness(value(Adjustment.brightness)),
    Matrices.contrast(value(Adjustment.contrast)),
    Matrices.temperature(value(Adjustment.temperature)),
    Matrices.tint(value(Adjustment.tint)),
    Matrices.saturation(value(Adjustment.saturation)),
    Matrices.lerp(Matrices.identity, filter.matrix, filterStrength),
    Matrices.fade(value(Adjustment.fade)),
  ]);

  /// Size of the turned frame for a source of [w]×[h].
  Size frame(double w, double h) => quarterTurns.isOdd ? Size(h, w) : Size(w, h);

  /// Zoom that keeps the corners covered while straightened.
  static double coverScale(Size frame, double degrees) {
    final a = degrees.abs() * math.pi / 180;
    if (a == 0) return 1;
    final longOverShort = math.max(frame.width / frame.height, frame.height / frame.width);
    return math.cos(a) + math.sin(a) * longOverShort;
  }

  /// Blur radius in pixels for an output whose shorter side is [shortSide].
  double sigma(double shortSide) => blur * blur * shortSide * .035;

  EditRecipe copyWith({int? quarterTurns, bool? flipped, double? straighten, Rect? crop, Map<Adjustment, double>? adjustments,
      PhotoFilter? filter, double? filterStrength, double? blur, BlurMode? blurMode, Offset? focus}) => EditRecipe(
    quarterTurns: (quarterTurns ?? this.quarterTurns) % 4, flipped: flipped ?? this.flipped, straighten: straighten ?? this.straighten,
    crop: crop ?? this.crop, adjustments: adjustments ?? this.adjustments, filter: filter ?? this.filter,
    filterStrength: filterStrength ?? this.filterStrength, blur: blur ?? this.blur, blurMode: blurMode ?? this.blurMode, focus: focus ?? this.focus);

  EditRecipe adjust(Adjustment a, double v) => copyWith(adjustments: v == 0 ? ({...adjustments}..remove(a)) : {...adjustments, a: v});

  /// Turns a quarter clockwise, carrying the crop along.
  EditRecipe turn() => copyWith(quarterTurns: quarterTurns + 1, crop: Rect.fromLTRB(1 - crop.bottom, crop.left, 1 - crop.top, crop.right));
  EditRecipe flip() => copyWith(flipped: !flipped, straighten: -straighten, crop: Rect.fromLTRB(1 - crop.right, crop.top, 1 - crop.left, crop.bottom));

  @override
  bool operator ==(Object other) => other is EditRecipe && other.quarterTurns == quarterTurns && other.flipped == flipped &&
      other.straighten == straighten && other.crop == crop && mapEquals(other.adjustments, adjustments) && other.filter == filter &&
      (filter == PhotoFilter.none || other.filterStrength == filterStrength) && other.blur == blur &&
      (blur == 0 || (other.blurMode == blurMode && other.focus == focus));
  @override
  int get hashCode => Object.hash(quarterTurns, flipped, straighten, crop, filter, blur, adjustments.length);
}
