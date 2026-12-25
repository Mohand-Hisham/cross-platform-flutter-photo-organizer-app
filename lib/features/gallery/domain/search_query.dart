import 'media.dart';

/// Reads "videos march 2024 beach" as a kind, a date range and leftover text.
abstract final class SearchQuery {
  static const _months = ['january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december'];
  static const _kinds = {
    'video': MediaKind.video, 'videos': MediaKind.video, 'photo': MediaKind.photo, 'photos': MediaKind.photo,
    'picture': MediaKind.photo, 'pictures': MediaKind.photo,
  };

  static GalleryFilter parse(String input, {DateTime? now, GalleryFilter base = const GalleryFilter()}) {
    final today = now ?? DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    MediaKind? kind = base.kind;
    int? year, month, dayOfMonth;
    DateTime? from, to;
    var favorites = base.favorites;
    final rest = <String>[];
    final words = input.toLowerCase().trim().split(RegExp(r'[\s,]+')).where((w) => w.isNotEmpty).toList();
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final next = i + 1 < words.length ? words[i + 1] : '';
      if (_kinds[w] != null) {
        kind = _kinds[w];
      } else if (w == 'favorites' || w == 'favourites' || w == 'favorite' || w == 'favourite') {
        favorites = true;
      } else if (w == 'today') {
        (from, to) = (day, day.add(const Duration(days: 1)));
      } else if (w == 'yesterday') {
        (from, to) = (DateTime(day.year, day.month, day.day - 1), day);
      } else if (w == 'last' && const {'week', 'month', 'year'}.contains(next)) {
        switch (next) {
          case 'week':
            (from, to) = (DateTime(day.year, day.month, day.day - 7), day.add(const Duration(days: 1)));
          case 'month':
            (year, month) = day.month == 1 ? (day.year - 1, 12) : (day.year, day.month - 1);
          default:
            year = day.year - 1;
        }
        i++;
      } else if (RegExp(r'^(19|20)\d\d$').hasMatch(w)) {
        year = int.parse(w);
      } else if (_month(w) case final m?) {
        month = m;
        // "12 march" and "march 12".
        if (_day(rest.lastOrNull) case final d?) {
          dayOfMonth = d;
          rest.removeLast();
        } else if (_day(next) case final d?) {
          dayOfMonth = d;
          i++;
        }
      } else {
        rest.add(w);
      }
    }
    if (from == null && (year != null || month != null)) {
      // A month on its own means its most recent occurrence.
      final y = year ?? (month! > today.month ? today.year - 1 : today.year);
      if (month == null) {
        (from, to) = (DateTime(y), DateTime(y + 1));
      } else if (dayOfMonth != null) {
        (from, to) = (DateTime(y, month, dayOfMonth), DateTime(y, month, dayOfMonth + 1));
      } else {
        (from, to) = (DateTime(y, month), DateTime(y, month + 1));
      }
    }
    return GalleryFilter(kind: kind, from: from ?? base.from, to: to ?? base.to, albumId: base.albumId, favorites: favorites, text: rest.join(' '));
  }

  static int? _month(String w) {
    if (w.length < 3) return null;
    final i = _months.indexWhere((m) => m == w || (w.length == 3 && m.startsWith(w)) || (w == 'sept' && m == 'september'));
    return i < 0 ? null : i + 1;
  }

  static int? _day(String? w) {
    if (w == null) return null;
    final n = int.tryParse(w.replaceFirst(RegExp(r'(st|nd|rd|th)$'), ''));
    return n != null && n >= 1 && n <= 31 ? n : null;
  }
}
