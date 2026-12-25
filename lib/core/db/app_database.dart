import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Everything Tessera knows about on-device media that the operating system doesn't:
/// favourites, custom albums, what was made here, and what has been backed up.
/// It stores identifiers only, never photo contents.
abstract final class AppDatabase {
  static const version = 1;

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    return f.openDatabase(
      path ?? p.join(await f.getDatabasesPath(), 'tessera.db'),
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          final b = db.batch()
            ..execute('CREATE TABLE favorites (asset_id TEXT PRIMARY KEY, value INTEGER NOT NULL, updated_at INTEGER NOT NULL)')
            ..execute('CREATE TABLE albums (id TEXT PRIMARY KEY, name TEXT NOT NULL, created_at INTEGER NOT NULL)')
            ..execute('CREATE TABLE album_items (album_id TEXT NOT NULL REFERENCES albums(id) ON DELETE CASCADE, asset_id TEXT NOT NULL, added_at INTEGER NOT NULL, PRIMARY KEY (album_id, asset_id))')
            ..execute('CREATE INDEX album_items_asset ON album_items(asset_id)')
            ..execute('CREATE TABLE creations (asset_id TEXT PRIMARY KEY, kind TEXT NOT NULL, created_at INTEGER NOT NULL)')
            ..execute('CREATE TABLE backup_ledger (uid TEXT NOT NULL, asset_id TEXT NOT NULL, modified_at INTEGER NOT NULL, hash TEXT NOT NULL, PRIMARY KEY (uid, asset_id))')
            ..execute('CREATE INDEX backup_ledger_hash ON backup_ledger(uid, hash)');
          await b.commit(noResult: true);
        },
      ),
    );
  }
}
