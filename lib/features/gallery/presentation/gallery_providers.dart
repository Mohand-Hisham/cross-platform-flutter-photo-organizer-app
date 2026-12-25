import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import '../../albums/domain/library_store.dart';
import '../domain/media.dart';
import '../domain/timeline_layout.dart';

// Overridden with real implementations at start-up, and with fakes in tests.
final prefsProvider = Provider<SharedPreferences>((_) => throw UnimplementedError());
final galleryRepositoryProvider = Provider<GalleryRepository>((_) => throw UnimplementedError());
final libraryStoreProvider = Provider<LibraryStore>((_) => throw UnimplementedError());

/// Current permission. Refreshed whenever the app returns to the foreground.
final galleryAccessProvider = AsyncNotifierProvider<GalleryAccessController, GalleryAccess>(GalleryAccessController.new);

class GalleryAccessController extends AsyncNotifier<GalleryAccess> {
  GalleryRepository get _repo => ref.read(galleryRepositoryProvider);
  @override
  Future<GalleryAccess> build() => _repo.access();

  Future<GalleryAccess> request() async {
    final a = await _repo.requestAccess();
    state = AsyncData(a);
    return a;
  }

  Future<void> refresh() async {
    final a = await _repo.access();
    if (!ref.mounted || a == state.value) return;
    state = AsyncData(a);
  }

  Future<void> manageLimited() async {
    await _repo.manageLimited();
    await refresh();
  }

  Future<void> openSettings() => _repo.openSettings();
}

/// Explicit favourite choices, by item id.
final favoriteChoicesProvider = StreamProvider<Map<String, bool>>((ref) async* {
  final store = ref.watch(libraryStoreProvider);
  yield await store.favorites();
  await for (final _ in store.changes) {
    yield await store.favorites();
  }
});

final isFavoriteProvider = Provider.family<bool, MediaItem>((ref, item) =>
    ref.watch(favoriteChoicesProvider.select((m) => m.value?[item.id])) ?? item.systemFavorite);

final densityProvider = NotifierProvider<DensityController, TimelineDensity>(DensityController.new);

class DensityController extends Notifier<TimelineDensity> {
  static const _key = 'timeline.density';
  @override
  TimelineDensity build() => TimelineDensity.values[(ref.read(prefsProvider).getInt(_key) ?? 0).clamp(0, TimelineDensity.values.length - 1)];
  void step(int by) => set(TimelineDensity.values[(state.index + by).clamp(0, TimelineDensity.values.length - 1)]);
  void set(TimelineDensity d) {
    if (d == state) return;
    state = d;
    unawaited(ref.read(prefsProvider).setInt(_key, d.index));
  }
}

class MediaPage {
  const MediaPage({this.items = const [], this.complete = false, this.loadingMore = false});
  final List<MediaItem> items;
  final bool complete, loadingMore;
}

/// Pages of the library for one filter. The unfiltered one is the main timeline.
final mediaListProvider = AsyncNotifierProvider.family<MediaListController, MediaPage, GalleryFilter>(MediaListController.new, isAutoDispose: true);

class MediaListController extends AsyncNotifier<MediaPage> {
  MediaListController(this.filter);
  final GalleryFilter filter;
  static const pageSize = 240;
  var _offset = 0;
  var _generation = 0;

  GalleryRepository get _repo => ref.read(galleryRepositoryProvider);

  @override
  Future<MediaPage> build() async {
    final access = await ref.watch(galleryAccessProvider.future);
    // The main timeline stays in memory: people return to it constantly.
    if (filter.isEmpty) ref.keepAlive();
    if (!access.canRead) return const MediaPage(complete: true);
    final sub = _repo.changes.listen((_) => unawaited(_reload()));
    ref.onDispose(sub.cancel);
    if (filter.favorites) ref.listen(favoriteChoicesProvider, (_, _) => unawaited(_reload()));
    _offset = 0;
    return _fetch(const [], pageSize);
  }

  /// Text and favourites can't be asked of the system, so they are matched here, a page at a time.
  Future<MediaPage> _fetch(List<MediaItem> have, int want) async {
    final needle = filter.text.toLowerCase();
    final fav = filter.favorites ? await ref.read(libraryStoreProvider).favorites() : const <String, bool>{};
    final out = [...have];
    final target = have.length + want;
    // Later pages are larger, so a big library settles after a few steps.
    final step = have.length.clamp(pageSize, 3000);
    while (out.length < target) {
      final page = await _repo.load(offset: _offset, limit: step, filter: filter);
      _offset += page.length;
      out.addAll(page.where((m) =>
          (needle.isEmpty || (m.title ?? '').toLowerCase().contains(needle)) && (!filter.favorites || (fav[m.id] ?? m.systemFavorite))));
      if (page.length < step) return MediaPage(items: out, complete: true);
    }
    return MediaPage(items: out);
  }

  Future<void> loadMore() async {
    final now = state.value;
    if (now == null || now.complete || now.loadingMore) return;
    final generation = _generation;
    state = AsyncData(MediaPage(items: now.items, loadingMore: true));
    final next = await AsyncValue.guard(() => _fetch(now.items, pageSize));
    if (!ref.mounted || generation != _generation) return;
    state = next.hasValue ? next : AsyncData(MediaPage(items: now.items));
  }

  /// Re-reads as much as was already loaded, so the scroll position survives.
  Future<void> _reload() async {
    final generation = ++_generation;
    final had = state.value?.items.length ?? 0;
    _offset = 0;
    final next = await AsyncValue.guard(() => _fetch(const [], had < pageSize ? pageSize : had));
    if (ref.mounted && generation == _generation && next.hasValue) state = next;
  }

  Future<void> refresh() => _reload();

  /// Takes deleted items out immediately, before the system reports the change.
  void drop(Set<String> ids) {
    final now = state.value;
    if (now == null || ids.isEmpty) return;
    _offset -= now.items.where((m) => ids.contains(m.id)).length;
    state = AsyncData(MediaPage(items: [for (final m in now.items) if (!ids.contains(m.id)) m], complete: now.complete));
  }
}

const timelineFilter = GalleryFilter();

final deviceAlbumsProvider = StreamProvider<List<DeviceAlbum>>((ref) async* {
  final access = await ref.watch(galleryAccessProvider.future);
  if (!access.canRead) {
    yield const [];
    return;
  }
  final repo = ref.watch(galleryRepositoryProvider);
  yield await repo.albums();
  await for (final _ in repo.changes) {
    yield await repo.albums();
  }
});

final customAlbumsProvider = StreamProvider<List<CustomAlbum>>((ref) async* {
  final store = ref.watch(libraryStoreProvider);
  yield await store.albums();
  await for (final _ in store.changes) {
    yield await store.albums();
  }
});

final customAlbumItemsProvider = StreamProvider.autoDispose.family<List<MediaItem>, String>((ref, id) async* {
  await ref.watch(galleryAccessProvider.future);
  final store = ref.watch(libraryStoreProvider);
  final repo = ref.watch(galleryRepositoryProvider);
  yield await repo.byIds(await store.albumItems(id));
  await for (final _ in store.changes) {
    yield await repo.byIds(await store.albumItems(id));
  }
});

final creationsProvider = StreamProvider<List<MediaItem>>((ref) async* {
  final access = await ref.watch(galleryAccessProvider.future);
  if (!access.canRead) {
    yield const [];
    return;
  }
  final store = ref.watch(libraryStoreProvider);
  final repo = ref.watch(galleryRepositoryProvider);
  yield await repo.byIds(await store.creations());
  await for (final _ in store.changes) {
    yield await repo.byIds(await store.creations());
  }
});

final mediaByIdProvider = FutureProvider.autoDispose.family<MediaItem?, String>(
    (ref, id) async => (await ref.watch(galleryRepositoryProvider).byIds([id])).firstOrNull);

/// Deletes from the device once the person has confirmed, then tidies references.
Future<int> deleteFromDevice(BuildContext context, WidgetRef ref, Iterable<String> ids) async {
  final repo = ref.read(galleryRepositoryProvider);
  if (!await repo.systemConfirmsDelete) {
    if (!context.mounted || !await confirm(context, title: 'Delete ${plural(ids.length, 'item')}?', body: 'This removes them from your device for good.', action: 'Delete', danger: true)) return 0;
  }
  final gone = await repo.delete(ids);
  if (gone.isEmpty) return 0;
  ref.read(mediaListProvider(timelineFilter).notifier).drop(gone);
  await ref.read(libraryStoreProvider).forget(gone);
  return gone.length;
}
