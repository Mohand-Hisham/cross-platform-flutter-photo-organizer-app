import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/util/failure.dart';
import '../../auth/domain/session.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../data/backup_data.dart';
import '../domain/backup_runner.dart';

final backupLedgerProvider = Provider<BackupLedger>((_) => throw UnimplementedError());

final cloudBackupProvider = Provider<CloudBackup?>((ref) {
  final uid = ref.watch(uidProvider);
  return uid == null ? null : CloudBackup(uid, ref.watch(firestoreProvider), ref.watch(storageProvider), ref.watch(callProvider), ref.watch(galleryRepositoryProvider));
});

final connectivityProvider = StreamProvider<List<ConnectivityResult>>((_) async* {
  yield await Connectivity().checkConnectivity();
  yield* Connectivity().onConnectivityChanged;
});

enum BackupPhase { off, idle, preparing, uploading, waitingForWifi, offline, full, failed }

class BackupState {
  const BackupState(this.phase, {this.progress = const BackupProgress(), this.message});
  final BackupPhase phase;
  final BackupProgress progress;
  final String? message;
  bool get running => phase == BackupPhase.preparing || phase == BackupPhase.uploading;
}

final backupControllerProvider = NotifierProvider<BackupController, BackupState>(BackupController.new);

/// Runs backups while the app is open. Never starts anything unless the account has opted in.
class BackupController extends Notifier<BackupState> {
  CancelToken? _cancel;
  final _manual = <String, MediaItem>{};
  Timer? _soon;
  bool _again = false;

  BackupSettings get _settings => ref.read(signedInProvider)?.account.backup ?? const BackupSettings();

  @override
  BackupState build() {
    final settings = ref.watch(signedInProvider.select((s) => s?.account.backup));
    ref.watch(uidProvider);
    ref.onDispose(() {
      _cancel?.cancel();
      _soon?.cancel();
    });
    if (settings == null || !settings.enabled) {
      _manual.clear();
      return const BackupState(BackupPhase.off);
    }
    ref.listen(connectivityProvider, (_, _) => _schedule());
    final sub = ref.read(galleryRepositoryProvider).changes.listen((_) => _schedule());
    ref.onDispose(sub.cancel);
    _schedule();
    return const BackupState(BackupPhase.idle);
  }

  void _schedule() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => unawaited(_run()));
  }

  /// Adds chosen items to the queue, whatever the scope setting.
  void enqueue(Iterable<MediaItem> items) {
    for (final m in items) {
      _manual[m.id] = m;
    }
    unawaited(_run());
  }

  void retry() => unawaited(_run());
  void pause() => _cancel?.cancel();

  BackupPhase? _blocked() {
    final net = ref.read(connectivityProvider).value;
    if (net == null) return null;
    if (net.every((c) => c == ConnectivityResult.none)) return BackupPhase.offline;
    final free = net.contains(ConnectivityResult.wifi) || net.contains(ConnectivityResult.ethernet);
    return _settings.wifiOnly && !free ? BackupPhase.waitingForWifi : null;
  }

  Future<List<MediaItem>> _wanted() async {
    final out = {..._manual};
    if (_settings.scope == BackupScope.all && (await ref.read(galleryAccessProvider.future)).canRead) {
      final repo = ref.read(galleryRepositoryProvider);
      final filter = GalleryFilter(kind: _settings.videos ? null : MediaKind.photo);
      for (var offset = 0;; offset += 1000) {
        final page = await repo.load(offset: offset, limit: 1000, filter: filter);
        for (final m in page) {
          out[m.id] = m;
        }
        if (page.length < 1000) break;
      }
    }
    return out.values.toList();
  }

  Future<void> _run() async {
    final remote = ref.read(cloudBackupProvider);
    if (remote == null || !_settings.enabled || state.phase == BackupPhase.off) return;
    if (_cancel != null) {
      // Something changed mid-run: stop if the new conditions forbid it, otherwise look again afterwards.
      if (_blocked() != null) _cancel!.cancel();
      _again = true;
      return;
    }
    final blocked = _blocked();
    if (blocked != null) {
      state = BackupState(blocked);
      return;
    }
    final cancel = _cancel = CancelToken();
    void set(BackupState s) {
      if (ref.mounted && identical(_cancel, cancel) && state.phase != BackupPhase.off) state = s;
    }

    try {
      final runner = BackupRunner(uid: remote.uid, gallery: ref.read(galleryRepositoryProvider), ledger: ref.read(backupLedgerProvider), remote: remote, hash: hashSource);
      final items = await _wanted();
      if (items.isEmpty) return set(const BackupState(BackupPhase.idle));
      set(const BackupState(BackupPhase.preparing));
      final end = await runner.run(items, cancel: cancel, onProgress: (p) => p.total == 0 ? null : set(BackupState(BackupPhase.uploading, progress: p)));
      if (end.failed == 0) _manual.clear();
      set(end.failed == 0 ? const BackupState(BackupPhase.idle)
          : BackupState(BackupPhase.failed, progress: end, message: '${end.failed == 1 ? 'One item' : '${end.failed} items'} didn’t upload. We’ll try again next time.'));
    } on Cancelled {
      set(BackupState(_blocked() ?? BackupPhase.idle));
    } on QuotaExceeded {
      set(const BackupState(BackupPhase.full));
    } catch (e) {
      set(BackupState(BackupPhase.failed, message: describeError(e)));
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
      if (_again && ref.mounted) _schedule();
      _again = false;
    }
  }
}

final cloudLimitProvider = NotifierProvider.autoDispose<_Limit, int>(_Limit.new);

class _Limit extends Notifier<int> {
  @override
  int build() => 120;
  void more() => state += 120;
}

final cloudItemsProvider = StreamProvider.autoDispose<List<CloudItem>>((ref) =>
    ref.watch(cloudBackupProvider)?.watch(ref.watch(cloudLimitProvider)) ?? Stream.value(const []));
