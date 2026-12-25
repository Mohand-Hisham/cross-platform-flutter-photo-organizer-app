import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../gallery/domain/media.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/media_tile.dart';

class AlbumCover extends ConsumerWidget {
  const AlbumCover({super.key, this.item, this.mediaId, this.radius = Radii.control, this.icon = Icons.photo_album_outlined});
  final MediaItem? item;
  final String? mediaId;
  final double radius;
  final IconData icon;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = item ?? (mediaId == null ? null : ref.watch(mediaByIdProvider(mediaId!)).value);
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: m == null
        ? ColoredBox(color: context.palette.raised, child: Center(child: Icon(icon, color: context.palette.muted)))
        : MediaThumb(m, size: 384));
  }
}
