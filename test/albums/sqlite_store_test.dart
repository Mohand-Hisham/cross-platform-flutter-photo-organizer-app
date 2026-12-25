import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tessera/core/db/app_database.dart';
import 'package:tessera/features/albums/data/sqlite_library_store.dart';
import 'package:tessera/features/albums/domain/library_store.dart';
import 'package:tessera/features/backup/data/backup_data.dart';

import '../support/fake_gallery.dart';

void main() {
  late Database db;
  late SqliteLibraryStore store;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    store = SqliteLibraryStore(db);
  });
  tearDown(() => db.close());

  test('albums keep newest additions first, ignore repeats, and use the newest as cover', () async {
    final a = await store.createAlbum('  Lisbon ', assetIds: ['1', '2']);
    expect(a.name, 'Lisbon');
    expect(await store.addToAlbum(a.id, ['2', '3']), 1);
    expect(await store.albumItems(a.id), ['3', '2', '1']);
    final listed = (await store.albums()).single;
    expect((listed.count, listed.coverId), (3, '3'));
    await store.removeFromAlbum(a.id, ['3']);
    expect((await store.albums()).single.coverId, '2');
    await store.renameAlbum(a.id, 'Porto');
    expect((await store.albums()).single.name, 'Porto');
  });

  test('deleting an album removes its entries but nothing else', () async {
    final a = await store.createAlbum('A', assetIds: ['1']), b = await store.createAlbum('B', assetIds: ['1']);
    await store.deleteAlbum(a.id);
    expect(await store.albumItems(a.id), isEmpty);
    expect(await store.albumItems(b.id), ['1']);
  });

  test('turning off a system favourite is remembered as a choice', () async {
    await store.setFavorite(['1'], true);
    await store.setFavorite(['2'], false);
    expect(await store.favorites(), {'1': true, '2': false});
  });

  test('forgetting a deleted item clears it everywhere', () async {
    final a = await store.createAlbum('A', assetIds: ['1', '2']);
    await store.setFavorite(['1'], true);
    await store.recordCreation('1', CreationKind.collage);
    await store.forget(['1']);
    expect(await store.favorites(), isEmpty);
    expect(await store.creations(), isEmpty);
    expect(await store.albumItems(a.id), ['2']);
  });

  test('the backup ledger is separate for each account', () async {
    final l = SqliteBackupLedger(db), m = FakeGallery.photo('1');
    await l.record('ann', m, 'h1');
    await l.record('ben', m, 'h1');
    await l.removeHashes('ann', ['h1']);
    expect(await l.entries('ann'), isEmpty);
    expect((await l.entries('ben'))['1']!.hash, 'h1');
  });

  test('announces writes', () async {
    final heard = expectLater(store.changes, emits(anything));
    await store.setFavorite(['1'], true);
    await heard;
  });
}
