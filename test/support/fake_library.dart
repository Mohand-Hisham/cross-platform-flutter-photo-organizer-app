import 'dart:async';

import 'package:tessera/features/albums/domain/library_store.dart';

/// [LibraryStore] kept in memory, with the same ordering and change events as the SQLite one.
class FakeLibrary implements LibraryStore {
  FakeLibrary({Map<String, bool> favorites = const {}}) : _favorites = {...favorites};
  final Map<String, bool> _favorites;
  final _albums = <String, (String name, DateTime created)>{};
  final _items = <String, List<String>>{};
  final _creations = <(String, CreationKind)>[];
  final _changes = StreamController<void>.broadcast();
  int _next = 0;

  @override
  Stream<void> get changes => _changes.stream;
  void _changed() => _changes.add(null);

  @override
  Future<Map<String, bool>> favorites() async => {..._favorites};
  @override
  Future<void> setFavorite(Iterable<String> assetIds, bool value) async {
    for (final id in assetIds) {
      _favorites[id] = value;
    }
    _changed();
  }

  CustomAlbum _album(String id) =>
      CustomAlbum(id: id, name: _albums[id]!.$1, createdAt: _albums[id]!.$2, count: _items[id]!.length, coverId: _items[id]!.firstOrNull);
  @override
  Future<List<CustomAlbum>> albums() async => [for (final id in _albums.keys.toList().reversed) _album(id)];
  @override
  Future<CustomAlbum> createAlbum(String name, {Iterable<String> assetIds = const []}) async {
    final id = 'album-${++_next}';
    _albums[id] = (name.trim(), DateTime.now());
    _items[id] = [];
    await addToAlbum(id, assetIds);
    return _album(id);
  }

  @override
  Future<void> renameAlbum(String id, String name) async {
    _albums[id] = (name.trim(), _albums[id]!.$2);
    _changed();
  }

  @override
  Future<void> deleteAlbum(String id) async {
    _albums.remove(id);
    _items.remove(id);
    _changed();
  }

  @override
  Future<List<String>> albumItems(String id) async => [...?_items[id]];
  @override
  Future<int> addToAlbum(String id, Iterable<String> assetIds) async {
    final list = _items[id]!;
    var n = 0;
    for (final a in assetIds) {
      if (list.contains(a)) continue;
      list.insert(0, a);
      n++;
    }
    _changed();
    return n;
  }

  @override
  Future<void> removeFromAlbum(String id, Iterable<String> assetIds) async {
    _items[id]?.removeWhere(assetIds.toSet().contains);
    _changed();
  }

  @override
  Future<List<String>> creations({CreationKind? kind, int limit = 60}) async =>
      [for (final (id, k) in _creations.reversed) if (kind == null || k == kind) id].take(limit).toList();
  @override
  Future<void> recordCreation(String assetId, CreationKind kind) async {
    _creations.add((assetId, kind));
    _changed();
  }

  @override
  Future<void> forget(Iterable<String> assetIds) async {
    final gone = assetIds.toSet();
    _favorites.removeWhere((k, _) => gone.contains(k));
    for (final l in _items.values) {
      l.removeWhere(gone.contains);
    }
    _creations.removeWhere((c) => gone.contains(c.$1));
    _changed();
  }
}
