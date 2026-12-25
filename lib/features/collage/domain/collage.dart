import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// A split of the canvas. Trees of these can't leave gaps or overlap, whatever the proportions.
sealed class _Node {
  const _Node();
}

class _Cell extends _Node {
  const _Cell();
}

class _Split extends _Node {
  const _Split(this.vertical, this.weights, this.children);
  final bool vertical;
  final List<double> weights;
  final List<_Node> children;
}

const _c = _Cell();
_Node _row(List<_Node> n, [List<double>? w]) => _Split(false, w ?? List.filled(n.length, 1), n);
_Node _col(List<_Node> n, [List<double>? w]) => _Split(true, w ?? List.filled(n.length, 1), n);
_Node _cells(int n, {bool vertical = false}) => _Split(vertical, List.filled(n, 1), List.filled(n, _c));

@immutable
class CollageLayout {
  const CollageLayout(this.id, this.cells);
  final String id;

  /// Cells as fractions of the canvas, in reading order of the template.
  final List<Rect> cells;
  int get count => cells.length;

  static const minPhotos = 2, maxPhotos = 9;

  static List<Rect> _resolve(_Node n, Rect r) {
    if (n is! _Split) return [r];
    final total = n.weights.fold(0.0, (a, b) => a + b);
    final out = <Rect>[];
    var at = 0.0;
    for (var i = 0; i < n.children.length; i++) {
      final from = at / total, to = (at += n.weights[i]) / total;
      out.addAll(_resolve(n.children[i], n.vertical
          ? Rect.fromLTRB(r.left, r.top + r.height * from, r.right, r.top + r.height * to)
          : Rect.fromLTRB(r.left + r.width * from, r.top, r.left + r.width * to, r.bottom)));
    }
    return out;
  }

  static final Map<int, List<_Node>> _templates = {
    2: [_cells(2), _cells(2, vertical: true), _row([_c, _c], [2, 1]), _col([_c, _c], [1, 2])],
    3: [_row([_c, _cells(2, vertical: true)], [2, 1]), _row([_cells(2, vertical: true), _c], [1, 2]), _col([_c, _cells(2)], [2, 1]), _cells(3), _cells(3, vertical: true), _col([_cells(2), _c], [1, 1.4])],
    4: [_col([_cells(2), _cells(2)]), _row([_c, _cells(3, vertical: true)], [2.2, 1]), _col([_c, _cells(3)], [2.2, 1]), _col([_row([_c, _c], [2, 1]), _row([_c, _c], [1, 2])]), _row([_col([_c, _c], [1, 2]), _col([_c, _c], [2, 1])]), _cells(4)],
    5: [_col([_cells(2), _cells(3)], [1.4, 1]), _row([_c, _col([_cells(2), _cells(2)])]), _col([_cells(3), _cells(2)], [1, 1.4]), _row([_cells(2, vertical: true), _cells(3, vertical: true)], [1.3, 1]), _col([_cells(2), _c, _cells(2)], [1, 1.5, 1])],
    6: [_col([_cells(3), _cells(3)]), _row([_col([_c, _cells(2)], [2, 1]), _cells(3, vertical: true)], [2, 1]), _col([_cells(2), _cells(2), _cells(2)]), _col([_row([_c, _cells(2, vertical: true)], [2, 1]), _cells(3)], [2, 1]), _row([_cells(2, vertical: true), _cells(2, vertical: true), _cells(2, vertical: true)], [1, 1.4, 1])],
    7: [_col([_cells(3), _c, _cells(3)], [1, 1.5, 1]), _col([_cells(2), _cells(3), _cells(2)]), _row([_c, _col([_cells(2), _cells(2), _cells(2)])]), _col([_row([_c, _cells(2, vertical: true)], [2, 1]), _cells(4)], [2.2, 1])],
    8: [_col([_cells(4), _cells(4)]), _col([_cells(3), _cells(2), _cells(3)], [1, 1.4, 1]), _row([_cells(4, vertical: true), _cells(4, vertical: true)]), _col([_row([_c, _cells(3, vertical: true)], [2.4, 1]), _cells(4)], [2.4, 1])],
    9: [_col([_cells(3), _cells(3), _cells(3)]), _col([_cells(4), _c, _cells(4)], [1, 1.8, 1]), _col([_cells(2), _cells(4), _cells(3)], [1.5, 1, 1.1]), _row([_cells(3, vertical: true), _cells(3, vertical: true), _cells(3, vertical: true)], [1, 1.5, 1])],
  };

  static final Map<int, List<CollageLayout>> _all = {
    for (final MapEntry(:key, :value) in _templates.entries)
      key: [for (final (i, n) in value.indexed) CollageLayout('$key-$i', _resolve(n, const Rect.fromLTRB(0, 0, 1, 1)))],
  };

  static List<CollageLayout> forCount(int n) => _all[n] ?? const [];
}

enum CollageAspect {
  square('1:1', 1), portrait('4:5', 4 / 5), story('9:16', 9 / 16), classic('3:2', 3 / 2), wide('16:9', 16 / 9);

  const CollageAspect(this.label, this.ratio);
  final String label;
  final double ratio;

  /// Export size, with the longer side at 4096 px.
  Size get exportSize => ratio >= 1 ? Size(4096, (4096 / ratio).roundToDouble()) : Size((4096 * ratio).roundToDouble(), 4096);
}

/// What shows between and around the photos.
@immutable
sealed class CollageBackground {
  const CollageBackground();
}

class SolidBackground extends CollageBackground {
  const SolidBackground(this.color);
  final Color color;
  @override
  bool operator ==(Object other) => other is SolidBackground && other.color == color;
  @override
  int get hashCode => color.hashCode;
}

class GradientBackground extends CollageBackground {
  const GradientBackground(this.from, this.to);
  final Color from, to;
  @override
  bool operator ==(Object other) => other is GradientBackground && other.from == from && other.to == to;
  @override
  int get hashCode => Object.hash(from, to);
}

/// The first photo, blurred and enlarged.
class PhotoBackground extends CollageBackground {
  const PhotoBackground();
  @override
  bool operator ==(Object other) => other is PhotoBackground;
  @override
  int get hashCode => 1;
}

/// Which photo fills a cell, and how it is framed.
@immutable
class CellContent {
  const CellContent(this.mediaId, {this.zoom = 1, this.pan = Offset.zero});
  final String mediaId;

  /// 1 just covers the cell.
  final double zoom;

  /// −1…1 on each axis: how far towards the photo's edge the frame has moved.
  final Offset pan;

  CellContent copyWith({double? zoom, Offset? pan}) => CellContent(mediaId, zoom: zoom ?? this.zoom, pan: pan ?? this.pan);

  /// The part of a photo of [image] size that shows in a cell of [cell] size.
  Rect source(Size image, Size cell) {
    final cover = math.max(cell.width / image.width, cell.height / image.height) * zoom;
    final w = math.min(cell.width / cover, image.width), h = math.min(cell.height / cover, image.height);
    return Rect.fromLTWH((image.width - w) / 2 * (1 + pan.dx), (image.height - h) / 2 * (1 + pan.dy), w, h);
  }

  /// Moves the photo by [delta] on-screen pixels, so it follows the finger exactly.
  CellContent drag(Offset delta, Size image, Size cell) {
    final s = source(image, cell);
    final toSource = s.width / cell.width;
    double axis(double pan, double d, double full, double part) {
      final slack = (full - part) / 2;
      return slack < .5 ? pan : (pan - d * toSource / slack).clamp(-1.0, 1.0);
    }

    return copyWith(pan: Offset(axis(pan.dx, delta.dx, image.width, s.width), axis(pan.dy, delta.dy, image.height, s.height)));
  }

  @override
  bool operator ==(Object other) => other is CellContent && other.mediaId == mediaId && other.zoom == zoom && other.pan == pan;
  @override
  int get hashCode => Object.hash(mediaId, zoom, pan);
}

@immutable
class Collage {
  const Collage({required this.layout, required this.cells, this.aspect = CollageAspect.square, this.spacing = .25, this.border = .25,
      this.corners = .12, this.background = const SolidBackground(Color(0xFFFFFFFF))});

  factory Collage.of(List<String> mediaIds) => Collage(
      layout: CollageLayout.forCount(mediaIds.length).first, cells: [for (final id in mediaIds) CellContent(id)]);

  final CollageLayout layout;
  final List<CellContent> cells;
  final CollageAspect aspect;

  /// 0…1 each.
  final double spacing, border, corners;
  final CollageBackground background;

  Collage copyWith({CollageLayout? layout, List<CellContent>? cells, CollageAspect? aspect, double? spacing, double? border, double? corners, CollageBackground? background}) =>
      Collage(layout: layout ?? this.layout, cells: cells ?? this.cells, aspect: aspect ?? this.aspect, spacing: spacing ?? this.spacing,
          border: border ?? this.border, corners: corners ?? this.corners, background: background ?? this.background);

  Collage withCell(int i, CellContent c) => copyWith(cells: [...cells]..[i] = c);
  Collage swap(int a, int b) => copyWith(cells: [...cells]..[a] = cells[b].copyWith(zoom: 1, pan: Offset.zero)..[b] = cells[a].copyWith(zoom: 1, pan: Offset.zero));

  /// Changes the photos, keeping the layout when the count still fits it.
  Collage withPhotos(List<String> ids) {
    final old = {for (final c in cells) c.mediaId: c};
    return copyWith(layout: ids.length == layout.count ? layout : CollageLayout.forCount(ids.length).first, cells: [for (final id in ids) old[id] ?? CellContent(id)]);
  }

  /// Cell rectangles in pixels. Everything scales with the canvas, so preview and export match.
  List<Rect> frames(Size canvas) {
    final short = canvas.shortestSide, gap = spacing * short * .05, margin = border * short * .08;
    final area = (Offset.zero & canvas).deflate(margin).inflate(gap / 2);
    return [
      for (final c in layout.cells)
        Rect.fromLTRB(area.left + c.left * area.width, area.top + c.top * area.height, area.left + c.right * area.width, area.top + c.bottom * area.height).deflate(gap / 2),
    ];
  }

  double cornerRadius(Size canvas) => corners * canvas.shortestSide * .12;

  @override
  bool operator ==(Object other) => other is Collage && other.layout.id == layout.id && listEquals(other.cells, cells) && other.aspect == aspect &&
      other.spacing == spacing && other.border == border && other.corners == corners && other.background == background;
  @override
  int get hashCode => Object.hash(layout.id, Object.hashAll(cells), aspect, spacing, border, corners, background);
}
