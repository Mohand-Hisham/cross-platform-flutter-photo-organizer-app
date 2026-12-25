import 'dart:math' as math;

import 'media.dart';

/// How dense the timeline is. Pinch to move between them.
enum TimelineDensity {
  mosaic(3),
  compact(5),
  months(7);

  const TimelineDensity(this.columns);
  final int columns;
}

enum RowKind { header, plain, mosaicLeft, mosaicRight }

/// One row of the timeline: a date header, a run of equal tiles, or a mosaic (one large tile, two small).
class TimelineRow {
  const TimelineRow.header(this.date, this.first, this.count) : kind = RowKind.header, extent = headerExtent;
  const TimelineRow.tiles(this.kind, this.date, this.first, this.count, this.extent);

  static const headerExtent = 56.0;
  final RowKind kind;
  final DateTime date;

  /// Index of the row's first item in the timeline; for headers, of the first item in the section.
  final int first;

  /// Items in the row; for headers, in the whole section.
  final int count;
  final double extent;
}

class TileFrame {
  const TileFrame(this.index, this.left, this.top, this.width, this.height);
  final int index;
  final double left, top, width, height;
}

/// Turns a flat, newest-first list into rows with known heights. Because every height is known up
/// front, scrolling, the date scrubber and drag-selection never have to build off-screen tiles.
class TimelineLayout {
  TimelineLayout._(this.rows, this.width, this.columns, this.gap) {
    _tops = List.filled(rows.length + 1, 0);
    for (var i = 0; i < rows.length; i++) {
      _tops[i + 1] = _tops[i] + rows[i].extent;
    }
  }

  factory TimelineLayout.build({required List<MediaItem> items, required double width, required TimelineDensity density, required double gap}) {
    final columns = math.max(density.columns, (width / (density == TimelineDensity.mosaic ? 190 : 110)).floor());
    final tile = (width - gap * (columns - 1)) / columns;
    final byMonth = density == TimelineDensity.months;
    final rows = <TimelineRow>[];
    var i = 0, section = 0;
    while (i < items.length) {
      final d = items[i].takenAt;
      var end = i + 1;
      while (end < items.length && _sameSection(items[end].takenAt, d, byMonth)) {
        end++;
      }
      final n = end - i;
      rows.add(TimelineRow.header(d, i, n));
      var at = i;
      // Each busy day opens with a mosaic, alternating sides. It needs exactly three columns.
      if (density == TimelineDensity.mosaic && columns == 3 && n >= 3 && n != 4) {
        rows.add(TimelineRow.tiles(section.isEven ? RowKind.mosaicLeft : RowKind.mosaicRight, d, at, 3, tile * 2 + gap * 2));
        at += 3;
        section++;
      }
      while (at < end) {
        final c = math.min(columns, end - at);
        rows.add(TimelineRow.tiles(RowKind.plain, d, at, c, tile + gap));
        at += c;
      }
      i = end;
    }
    return TimelineLayout._(rows, width, columns, gap);
  }

  final List<TimelineRow> rows;
  final double width, gap;
  final int columns;
  late final List<double> _tops;

  double get height => _tops.last;
  double topOf(int row) => _tops[row];
  double get tile => (width - gap * (columns - 1)) / columns;

  static bool _sameSection(DateTime a, DateTime b, bool byMonth) => a.year == b.year && a.month == b.month && (byMonth || a.day == b.day);

  /// Positions of a row's tiles, relative to the row.
  List<TileFrame> frames(TimelineRow r) {
    final t = tile, big = t * 2 + gap;
    switch (r.kind) {
      case RowKind.header:
        return const [];
      case RowKind.plain:
        return [for (var i = 0; i < r.count; i++) TileFrame(r.first + i, i * (t + gap), 0, t, t)];
      case RowKind.mosaicLeft:
        return [TileFrame(r.first, 0, 0, big, big), TileFrame(r.first + 1, big + gap, 0, t, t), TileFrame(r.first + 2, big + gap, t + gap, t, t)];
      case RowKind.mosaicRight:
        return [TileFrame(r.first, 0, 0, t, t), TileFrame(r.first + 1, t + gap, 0, big, big), TileFrame(r.first + 2, 0, t + gap, t, t)];
    }
  }

  int rowAt(double y) {
    if (rows.isEmpty) return -1;
    var lo = 0, hi = rows.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_tops[mid] <= y) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  DateTime? dateAt(double y) => rows.isEmpty ? null : rows[rowAt(y)].date;

  /// The item under a point in content coordinates, or null over a header or an empty cell.
  int? itemAt(double x, double y) {
    if (y < 0 || y >= height) return null;
    final row = rowAt(y);
    if (row < 0) return null;
    final dy = y - _tops[row];
    for (final f in frames(rows[row])) {
      if (x >= f.left && x <= f.left + f.width + gap && dy >= f.top && dy <= f.top + f.height + gap) return f.index;
    }
    return null;
  }
}
