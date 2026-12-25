import 'dart:async';
import 'dart:math' as math;

import '../../../core/util/failure.dart';
import '../../gallery/domain/media.dart';

/// Which items on this device are already in the cloud, so nothing is hashed or sent twice.
abstract interface class BackupLedger {
  Future<Map<String, ({int modifiedAt, String hash})>> entries(String uid);
  Future<void> record(String uid, MediaItem item, String hash);

  /// After cloud copies are deleted, their items count as not backed up again.
  Future<void> removeHashes(String uid, Iterable<String> hashes);
}

abstract interface class BackupRemote {
  Future<bool> exists(String hash);
  Future<void> upload({required MediaItem item, required String hash, required MediaSource source, required String name, void Function(double)? onProgress, required CancelToken cancel});
}

class CancelToken {
  final _c = Completer<void>();
  bool get cancelled => _c.isCompleted;
  Future<void> get whenCancelled => _c.future;
  void cancel() {
    if (!_c.isCompleted) _c.complete();
  }

  void check() {
    if (cancelled) throw const Cancelled();
  }
}

/// Stops the whole run, because every following upload would fail the same way.
class QuotaExceeded implements Exception {
  const QuotaExceeded();
}

class BackupProgress {
  const BackupProgress({this.total = 0, this.done = 0, this.failed = 0, this.skipped = 0, this.current, this.fraction = 0});
  final int total, done, failed;

  /// Already in the cloud from this or another device.
  final int skipped;
  final String? current;

  /// Progress of the items in flight, 0…1 each, summed.
  final double fraction;
  double get overall => total == 0 ? 0 : ((done + failed + fraction) / total).clamp(0, 1);
}

/// Uploads a list of items: hashes each, skips what the cloud already has, retries flaky ones, and
/// remembers successes as it goes, so an interrupted run continues where it stopped.
class BackupRunner {
  BackupRunner({required this.uid, required this.gallery, required this.ledger, required this.remote, required this.hash, this.workers = 2, this.attempts = 4,
      this.wait = Future<void>.delayed});
  final String uid;
  final GalleryRepository gallery;
  final BackupLedger ledger;
  final BackupRemote remote;
  final Future<String> Function(MediaSource) hash;
  final int workers, attempts;
  final Future<void> Function(Duration) wait;

  /// Items not yet recorded, or changed since they were.
  Future<List<MediaItem>> pending(List<MediaItem> items) async {
    final known = await ledger.entries(uid);
    return [for (final m in items) if (known[m.id]?.modifiedAt != m.modifiedAt.millisecondsSinceEpoch) m];
  }

  Future<BackupProgress> run(List<MediaItem> items, {required CancelToken cancel, required void Function(BackupProgress) onProgress}) async {
    final queue = await pending(items);
    var next = 0, done = 0, failed = 0, skipped = 0;
    final inFlight = <String, double>{};
    String? current;
    BackupProgress now() => BackupProgress(total: queue.length, done: done, failed: failed, skipped: skipped, current: current, fraction: inFlight.values.fold(0, (a, b) => a + b));
    void report() => onProgress(now());
    Object? fatal;

    Future<void> worker() async {
      while (next < queue.length && fatal == null && !cancel.cancelled) {
        final item = queue[next++];
        inFlight[item.id] = 0;
        try {
          final uploaded = await _one(item, cancel, (name) { current = name; report(); }, (p) { inFlight[item.id] = p; report(); });
          done++;
          if (!uploaded) skipped++;
        } on Cancelled {
          return;
        } on QuotaExceeded catch (e) {
          fatal = e;
          return;
        } catch (_) {
          failed++;
        } finally {
          inFlight.remove(item.id);
          report();
        }
      }
    }

    report();
    await Future.wait([for (var i = 0; i < math.min(workers, queue.length); i++) worker()]);
    if (fatal != null) throw fatal!;
    cancel.check();
    return now();
  }

  /// Returns false when the cloud already had it.
  Future<bool> _one(MediaItem item, CancelToken cancel, void Function(String) onStart, void Function(double) onProgress) async {
    for (var attempt = 1;; attempt++) {
      cancel.check();
      try {
        final source = await gallery.original(item);
        final name = item.title ?? (await gallery.details(item)).fileName;
        onStart(name);
        final h = await hash(source);
        cancel.check();
        final exists = await remote.exists(h);
        if (!exists) await remote.upload(item: item, hash: h, source: source, name: name, onProgress: onProgress, cancel: cancel);
        await ledger.record(uid, item, h);
        return !exists;
      } on Cancelled {
        rethrow;
      } on QuotaExceeded {
        rethrow;
      } catch (_) {
        if (attempt >= attempts) rethrow;
        // 2 s, 4 s, 8 s…, cut short by a cancel.
        await Future.any([wait(Duration(seconds: 1 << attempt)), cancel.whenCancelled]);
      }
    }
  }
}
