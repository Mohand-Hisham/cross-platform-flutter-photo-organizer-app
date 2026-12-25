import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/util/format.dart';
import '../domain/media.dart';
import 'gallery_providers.dart';

class MediaThumb extends ConsumerWidget {
  const MediaThumb(this.item, {super.key, this.size = 256, this.fit = BoxFit.cover});
  final MediaItem item;
  final int size;
  final BoxFit fit;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ColoredBox(
    color: context.palette.raised,
    child: Image(
      image: ref.watch(galleryRepositoryProvider).thumbnail(item, size: size), fit: fit, gaplessPlayback: true, excludeFromSemantics: true,
      frameBuilder: (_, child, frame, sync) => sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.quick, child: child),
      errorBuilder: (c, _, _) => Icon(Icons.broken_image_outlined, color: c.palette.muted, size: 20),
    ),
  );
}

/// One photo in a grid, with its video length, favourite mark and selection state.
class MediaTile extends ConsumerWidget {
  const MediaTile({super.key, required this.item, this.onTap, this.selectionIndex, this.selecting = false, this.large = false, this.heroTag});
  final MediaItem item;
  final VoidCallback? onTap;

  /// 0 when unselected.
  final int? selectionIndex;
  final bool selecting, large;
  final Object? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final selected = (selectionIndex ?? 0) > 0;
    final favorite = ref.watch(isFavoriteProvider(item));
    Widget image = MediaThumb(item, size: large ? 512 : 256);
    if (heroTag != null) image = Hero(tag: heroTag!, child: image);
    return Semantics(
      button: true, selected: selecting ? selected : null,
      label: '${item.isVideo ? 'Video, ${formatDuration(item.duration)}' : 'Photo'}, ${DateFormat('d MMMM y, HH:mm').format(item.takenAt)}${favorite ? ', favourite' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: onTap,
        child: AnimatedPadding(
          duration: Motion.quick, curve: Motion.curve, padding: EdgeInsets.all(selected ? 8 : 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(selected ? 12 : Radii.tile),
            child: Stack(fit: StackFit.expand, children: [
              image,
              if (item.isVideo || favorite)
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment(0, .3), end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x80000000)]))),
              if (item.isVideo)
                Positioned(right: 6, bottom: 5, child: Row(children: [
                  const Icon(Icons.play_arrow_rounded, size: 14, color: Colors.white),
                  Text(formatDuration(item.duration), style: context.type.labelSmall!.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                ])),
              if (favorite) Positioned(left: 6, bottom: 6, child: Icon(Icons.star_rounded, size: 16, color: Palette.dark.saffron)),
              if (selecting)
                Positioned(left: 6, top: 6, child: AnimatedContainer(
                  duration: Motion.quick, width: 24, height: 24, alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? p.cobalt : const Color(0x55000000), borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: selected ? p.cobalt : Colors.white, width: 1.6)),
                  child: selected ? Text('$selectionIndex', style: context.type.labelSmall!.copyWith(color: p.onCobalt, fontWeight: FontWeight.w700)) : null,
                )),
            ]),
          ),
        ),
      ),
    );
  }
}
