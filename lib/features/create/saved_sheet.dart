import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/firebase/firebase_providers.dart';
import '../gallery/domain/media.dart';
import '../gallery/presentation/gallery_providers.dart';
import '../gallery/presentation/media_tile.dart';
import '../sharing/presentation/send_screen.dart';

/// Confirms that something new is in the library and offers to share it.
Future<void> showSavedSheet(BuildContext context, MediaItem saved, {required String title}) => showSheet<void>(context, (c) => Consumer(builder: (c, ref, _) => Padding(
  padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.l),
  child: Column(mainAxisSize: MainAxisSize.min, children: [
    ClipRRect(borderRadius: BorderRadius.circular(Radii.control), child: SizedBox(height: 170, child: AspectRatio(aspectRatio: saved.aspectRatio.clamp(.6, 1.9), child: MediaThumb(saved, size: 512)))),
    const SizedBox(height: Space.l),
    Text(title, style: c.type.headlineSmall, textAlign: TextAlign.center),
    const SizedBox(height: Space.xs),
    Text('It’s in your library as a new photo.', style: c.type.bodySmall, textAlign: TextAlign.center),
    const SizedBox(height: Space.xl),
    if (ref.watch(cloudEnabledProvider)) ...[
      BusyButton(label: 'Send to someone', icon: Icons.send_rounded, onPressed: () => openSend(c, ref, [saved])),
      const SizedBox(height: Space.s),
    ],
    BusyButton(label: 'Share to another app', icon: Icons.ios_share_rounded, tonal: true, onPressed: () => shareOutside(c, ref, [saved])),
    TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
  ]),
)));

/// Hands originals to the system share sheet.
Future<void> shareOutside(BuildContext context, WidgetRef ref, List<MediaItem> items) async {
  final box = context.findRenderObject() as RenderBox?;
  final repo = ref.read(galleryRepositoryProvider);
  final files = <XFile>[];
  for (final m in items) {
    switch (await repo.original(m)) {
      case FileSource(:final path):
        files.add(XFile(path));
      case BytesSource(:final bytes):
        final f = File(p.join((await getTemporaryDirectory()).path, '${m.id.hashCode}.jpg'));
        await f.writeAsBytes(bytes);
        files.add(XFile(f.path));
    }
  }
  // iPad anchors the sheet to a rectangle and fails without one.
  await SharePlus.instance.share(ShareParams(files: files, sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size));
}
