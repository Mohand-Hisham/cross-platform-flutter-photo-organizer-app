
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tessera/core/util/failure.dart';
import 'package:tessera/features/backup/domain/backup_runner.dart';
import 'package:tessera/features/gallery/domain/media.dart';

import '../support/fake_gallery.dart';

class _Ledger implements BackupLedger {
  final map = <String, ({int modifiedAt, String hash})>{};
  @override
  Future<Map<String, ({int modifiedAt, String hash})>> entries(String uid) async => {...map};
  @override
  Future<void> record(String uid, MediaItem item, String hash) async => map[item.id] = (modifiedAt: item.modifiedAt.millisecondsSinceEpoch, hash: hash);
  @override
  Future<void> removeHashes(String uid, Iterable<String> hashes) async => map.removeWhere((_, v) => hashes.contains(v.hash));
}

class _Remote implements BackupRemote {
  final stored = <String>{};
  final calls = <String>[];
  Future<void> Function(MediaItem item, CancelToken cancel)? before;
  @override
  Future<bool> exists(String hash) async => stored.contains(hash);
  @override
  Future<void> upload({required MediaItem item, required String hash, required MediaSource source, required String name, void Function(double)? onProgress, required CancelToken cancel}) async {
    calls.add(item.id);
    await before?.call(item, cancel);
    onProgress?.call(1);
    stored.add(hash);
  }
}

void main() {
  late FakeGallery gallery;
  late _Ledger ledger;
  late _Remote remote;
  late List<Duration> waits;
  BackupRunner runner({int workers = 2}) => BackupRunner(uid: 'me', gallery: gallery, ledger: ledger, remote: remote, workers: workers,
      hash: (s) async => sha256.convert((s as BytesSource).bytes).toString(), wait: (d) async => waits.add(d));
  setUp(() {
    gallery = FakeGallery(items: [for (var i = 0; i < 6; i++) FakeGallery.photo('$i')]);
    ledger = _Ledger();
    remote = _Remote();
    waits = [];
  });

  test('uploads each item once, and a second run has nothing to do', () async {
    final seen = <BackupProgress>[];
    final r = await runner().run(gallery.items, cancel: CancelToken(), onProgress: seen.add);
    expect((r.done, r.failed, r.skipped), (6, 0, 0));
    expect(remote.calls.toSet(), hasLength(6));
    expect(seen.last.overall, 1);
    expect(await runner().pending(gallery.items), isEmpty);
  });

  test('skips what another device already uploaded', () async {
    await runner().run(gallery.items, cancel: CancelToken(), onProgress: (_) {});
    ledger.map.clear();
    remote.calls.clear();
    final r = await runner().run(gallery.items, cancel: CancelToken(), onProgress: (_) {});
    expect((r.done, r.skipped, remote.calls.length), (6, 6, 0));
  });

  test('retries with growing pauses, then counts a failure and carries on', () async {
    var flaky = 0;
    remote.before = (m, _) async {
      if (m.id == '1' && flaky++ < 2) throw Exception('dropped');
      if (m.id == '2') throw Exception('always');
    };
    final r = await runner(workers: 1).run(gallery.items, cancel: CancelToken(), onProgress: (_) {});
    expect((r.done, r.failed), (5, 1));
    expect(waits, const [Duration(seconds: 2), Duration(seconds: 4), Duration(seconds: 2), Duration(seconds: 4), Duration(seconds: 8)]);
    expect((await runner().pending(gallery.items)).single.id, '2');
  });

  test('an interrupted run continues where it stopped', () async {
    final cancel = CancelToken();
    remote.before = (m, c) async {
      if (remote.calls.length == 3) cancel.cancel();
      c.check();
    };
    await expectLater(runner(workers: 1).run(gallery.items, cancel: cancel, onProgress: (_) {}), throwsA(isA<Cancelled>()));
    expect(ledger.map, hasLength(2));
    remote.before = null;
    remote.calls.clear();
    await runner(workers: 1).run(gallery.items, cancel: CancelToken(), onProgress: (_) {});
    expect(remote.calls, hasLength(4));
  });

  test('running out of space stops the run without retrying', () async {
    remote.before = (_, _) async => throw const QuotaExceeded();
    await expectLater(runner(workers: 1).run(gallery.items, cancel: CancelToken(), onProgress: (_) {}), throwsA(isA<QuotaExceeded>()));
    expect(remote.calls, hasLength(1));
    expect(waits, isEmpty);
  });

  test('an edited photo counts as new', () async {
    await runner().run(gallery.items, cancel: CancelToken(), onProgress: (_) {});
    final m = gallery.items.first;
    final edited = MediaItem(id: m.id, kind: m.kind, width: m.width, height: m.height, takenAt: m.takenAt, modifiedAt: m.modifiedAt.add(const Duration(minutes: 1)), duration: m.duration, title: m.title, systemFavorite: false);
    expect(await runner().pending([edited]), [edited]);
  });
}
