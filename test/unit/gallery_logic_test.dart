import 'package:flutter_test/flutter_test.dart';
import 'package:tessera/core/util/format.dart';
import 'package:tessera/features/gallery/domain/media.dart';
import 'package:tessera/features/gallery/domain/search_query.dart';
import 'package:tessera/features/gallery/domain/timeline_layout.dart';

MediaItem item(int i, DateTime d) => MediaItem(id: '$i', kind: MediaKind.photo, width: 4, height: 3, takenAt: d, modifiedAt: d);

void main() {
  group('timeline layout', () {
    final items = [
      for (var i = 0; i < 8; i++) item(i, DateTime(2026, 5, 10, 20 - i)),
      for (var i = 8; i < 12; i++) item(i, DateTime(2026, 5, 9, 12)),
      item(12, DateTime(2026, 4, 1)),
    ];
    TimelineLayout build(TimelineDensity d) => TimelineLayout.build(items: items, width: 306, density: d, gap: 3);

    test('shows every item exactly once, in order', () {
      for (final d in TimelineDensity.values) {
        final l = build(d);
        final seen = [for (final r in l.rows) ...l.frames(r).map((f) => f.index)];
        expect(seen, List.generate(items.length, (i) => i), reason: '$d');
        expect(l.height, closeTo(l.rows.fold(0.0, (a, r) => a + r.extent), .001));
      }
    });

    test('groups by day, or by month when zoomed out', () {
      int headers(TimelineDensity d) => build(d).rows.where((r) => r.kind == RowKind.header).length;
      expect(headers(TimelineDensity.mosaic), 3);
      expect(headers(TimelineDensity.months), 2);
      expect(build(TimelineDensity.mosaic).rows[1].kind, RowKind.mosaicLeft);
    });

    test('finds the item under a point', () {
      final l = build(TimelineDensity.mosaic);
      expect(l.itemAt(10, 10), isNull); // Header.
      expect(l.itemAt(10, 70), 0);
      expect(l.itemAt(300, 70), 1);
      expect(l.itemAt(300, 56 + 150), 2);
      expect(l.itemAt(10, l.height + 10), isNull);
      expect(l.dateAt(0), items.first.takenAt);
      expect(l.dateAt(l.height), items.last.takenAt);
    });

    test('stays quick with a very large library', () {
      final many = [for (var i = 0; i < 100000; i++) item(i, DateTime(2026).subtract(Duration(hours: i)))];
      final w = Stopwatch()..start();
      final l = TimelineLayout.build(items: many, width: 390, density: TimelineDensity.mosaic, gap: 3);
      expect(l.itemAt(5, l.height - 5), isNotNull);
      expect(w.elapsedMilliseconds, lessThan(1500));
    });
  });

  group('search', () {
    final now = DateTime(2026, 6, 15, 10);
    GalleryFilter q(String s) => SearchQuery.parse(s, now: now);
    test('reads dates', () {
      expect(q('march 2024'), GalleryFilter(from: DateTime(2024, 3), to: DateTime(2024, 4)));
      expect(q('2023'), GalleryFilter(from: DateTime(2023), to: DateTime(2024)));
      expect(q('December'), GalleryFilter(from: DateTime(2025, 12), to: DateTime(2026))); // Most recent one.
      expect(q('12 march 2024'), GalleryFilter(from: DateTime(2024, 3, 12), to: DateTime(2024, 3, 13)));
      expect(q('march 12th 2024'), q('12 march 2024'));
      expect(q('yesterday'), GalleryFilter(from: DateTime(2026, 6, 14), to: DateTime(2026, 6, 15)));
      expect(q('last month'), GalleryFilter(from: DateTime(2026, 5), to: DateTime(2026, 6)));
    });
    test('combines kind, favourites and leftover text', () {
      expect(q('videos beach'), const GalleryFilter(kind: MediaKind.video, text: 'beach'));
      expect(q('favourite photos 2025'), GalleryFilter(kind: MediaKind.photo, favorites: true, from: DateTime(2025), to: DateTime(2026)));
      expect(q('IMG_2041'), const GalleryFilter(text: 'img_2041'));
      expect(q('mars').text, 'mars'); // Not a month in this language.
    });
  });

  test('formats read naturally', () {
    final now = DateTime(2026, 6, 15, 10);
    expect(formatDay(DateTime(2026, 6, 15), now: now), 'Today');
    expect(formatDay(DateTime(2026, 6, 14, 23), now: now), 'Yesterday');
    expect(formatDay(DateTime(2026, 6, 11), now: now), 'Thursday');
    expect(formatDay(DateTime(2025, 6, 11), now: now), '11 June 2025');
    expect(formatBytes(900), '900 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(5 * 1024 * 1024 * 1024), '5 GB');
    expect(plural(1, 'photo'), '1 photo');
    expect(plural(1200, 'photo'), '1,200 photos');
    expect(formatDuration(const Duration(seconds: 65)), '1:05');
  });
}
