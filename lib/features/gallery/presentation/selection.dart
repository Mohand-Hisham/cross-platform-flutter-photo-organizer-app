import 'package:flutter/foundation.dart';

import '../domain/media.dart';

/// Items picked on one screen, in the order they were picked.
class Selection extends ChangeNotifier {
  Selection({this.max, Iterable<MediaItem> initial = const []}) : _items = {for (final m in initial) m.id: m};
  final int? max;
  final Map<String, MediaItem> _items;

  bool get active => _items.isNotEmpty;
  int get length => _items.length;
  List<MediaItem> get items => _items.values.toList();
  Iterable<String> get ids => _items.keys;
  bool contains(String id) => _items.containsKey(id);
  int positionOf(String id) => _items.keys.toList().indexOf(id) + 1;
  bool get full => max != null && _items.length >= max!;

  /// False when the limit stopped it.
  bool toggle(MediaItem m) {
    if (_items.remove(m.id) == null) {
      if (full) return false;
      _items[m.id] = m;
    }
    notifyListeners();
    return true;
  }

  void setAll(Iterable<MediaItem> items, bool on) {
    for (final m in items) {
      if (on && !full) {
        _items[m.id] = m;
      } else if (!on) {
        _items.remove(m.id);
      }
    }
    notifyListeners();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}
