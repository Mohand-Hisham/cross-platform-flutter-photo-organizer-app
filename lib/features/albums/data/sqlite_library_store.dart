import 'dart:async';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../domain/library_store.dart';

class SqliteLibraryStore implements LibraryStore {
  SqliteLibraryStore(this._db);
  final Database _db;
  final _changes = StreamController<void>.broadcast();
  final _random = Random.secure();

  @override
  Stream<void> get changes => _changes.stream;
  int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<T> _write<T>(Future<T> Function(Transaction tx) body) async {
    final r = await _db.transaction(body);
    _changes.add(null);
    return r;
  }

  @override
  Future<Map<String, bool>> favorites() async => {
    for (final r in await _db.query('favorites')) r['asset_id']! as String: r['value'] == 1,
  };

  @override
  Future<void> setFavorite(Iterable<String> assetIds, bool value) => _write((tx) async {
    final b = tx.batch();
    for (final id in assetIds) {
      b.insert('favorites', {'asset_id': id, 'value': value ? 1 : 0, 'updated_at': _now}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b.commit(noResult: true);
  });

  @override
  Future<List<CustomAlbum>> albums() async {
    final rows = await _db.rawQuery('''
      SELECT a.id, a.name, a.created_at, COUNT(i.asset_id) AS n,
        (SELECT asset_id FROM album_items WHERE album_id = a.id ORDER BY added_at DESC, rowid DESC LIMIT 1) AS cover
      FROM albums a LEFT JOIN album_items i ON i.album_id = a.id
      GROUP BY a.id ORDER BY a.created_at DESC, a.rowid DESC''');
    return [
      for (final r in rows)
        CustomAlbum(id: r['id']! as String, name: r['name']! as String, count: r['n']! as int, coverId: r['cover'] as String?,
            createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int)),
    ];
  }

  Future<int> _add(Transaction tx, String id, Iterable<String> assetIds) async {
    var added = 0;
    for (final a in assetIds) {
      final n = await tx.rawInsert('INSERT OR IGNORE INTO album_items (album_id, asset_id, added_at) VALUES (?, ?, ?)', [id, a, _now]);
      if (n > 0) added++;
    }
    return added;
  }

  @override
  Future<CustomAlbum> createAlbum(String name, {Iterable<String> assetIds = const []}) async {
    final id = List.generate(16, (_) => _random.nextInt(36).toRadixString(36)).join();
    final n = await _write((tx) async {
      await tx.insert('albums', {'id': id, 'name': name.trim(), 'created_at': _now});
      return _add(tx, id, assetIds);
    });
    return CustomAlbum(id: id, name: name.trim(), createdAt: DateTime.now(), count: n, coverId: assetIds.lastOrNull);
  }

  @override
  Future<void> renameAlbum(String id, String name) =>
      _write((tx) => tx.update('albums', {'name': name.trim()}, where: 'id = ?', whereArgs: [id]));
  @override
  Future<void> deleteAlbum(String id) => _write((tx) => tx.delete('albums', where: 'id = ?', whereArgs: [id]));

  @override
  Future<List<String>> albumItems(String id) async => [
    for (final r in await _db.query('album_items', columns: ['asset_id'], where: 'album_id = ?', whereArgs: [id], orderBy: 'added_at DESC, rowid DESC'))
      r['asset_id']! as String,
  ];
  @override
  Future<int> addToAlbum(String id, Iterable<String> assetIds) => _write((tx) => _add(tx, id, assetIds));
  @override
  Future<void> removeFromAlbum(String id, Iterable<String> assetIds) => _write((tx) async {
    final b = tx.batch();
    for (final a in assetIds) {
      b.delete('album_items', where: 'album_id = ? AND asset_id = ?', whereArgs: [id, a]);
    }
    await b.commit(noResult: true);
  });

  @override
  Future<List<String>> creations({CreationKind? kind, int limit = 60}) async => [
    for (final r in await _db.query('creations', columns: ['asset_id'], where: kind == null ? null : 'kind = ?',
        whereArgs: kind == null ? null : [kind.name], orderBy: 'created_at DESC, rowid DESC', limit: limit))
      r['asset_id']! as String,
  ];
  @override
  Future<void> recordCreation(String assetId, CreationKind kind) => _write((tx) => tx.insert('creations',
      {'asset_id': assetId, 'kind': kind.name, 'created_at': _now}, conflictAlgorithm: ConflictAlgorithm.replace));

  @override
  Future<void> forget(Iterable<String> assetIds) => _write((tx) async {
    final b = tx.batch();
    for (final a in assetIds) {
      for (final t in const ['favorites', 'album_items', 'creations', 'backup_ledger']) {
        b.delete(t, where: 'asset_id = ?', whereArgs: [a]);
      }
    }
    await b.commit(noResult: true);
  });
}
