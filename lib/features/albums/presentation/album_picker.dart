import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../domain/library_store.dart';
import 'album_cover.dart';

/// Lets someone pick or create an album for [items]. False when they back out.
Future<bool> addToAlbumFlow(BuildContext context, WidgetRef ref, List<MediaItem> items) async {
  final store = ref.read(libraryStoreProvider);
  final ids = items.map((m) => m.id);
  final choice = await showSheet<Object>(context, (c) => Consumer(builder: (c, ref, _) => ListView(shrinkWrap: true, children: [
    Padding(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s), child: Text('Add to album', style: c.type.titleLarge)),
    ListTile(
      leading: Container(width: 48, height: 48, decoration: BoxDecoration(color: c.palette.glaze, borderRadius: BorderRadius.circular(12)), child: Icon(Icons.add_rounded, color: c.palette.onGlaze)),
      title: const Text('New album'), onTap: () => Navigator.pop(c, 'new')),
    for (final a in ref.watch(customAlbumsProvider).value ?? const <CustomAlbum>[])
      ListTile(leading: SizedBox.square(dimension: 48, child: AlbumCover(mediaId: a.coverId, radius: 12)), title: Text(a.name), subtitle: Text(plural(a.count, 'item')), onTap: () => Navigator.pop(c, a)),
  ])));
  if (choice == null || !context.mounted) return false;
  if (choice is CustomAlbum) {
    final n = await store.addToAlbum(choice.id, ids);
    if (context.mounted) showNotice(context, n == 0 ? 'Already in ${choice.name}.' : 'Added ${plural(n, 'item')} to ${choice.name}.');
    return true;
  }
  final name = await askText(context, title: 'New album', action: 'Create', hint: 'Album name');
  if (name == null) return false;
  await store.createAlbum(name, assetIds: ids);
  if (context.mounted) showNotice(context, 'Created $name.');
  return true;
}
