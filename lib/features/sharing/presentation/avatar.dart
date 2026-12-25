import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/firebase/private_files.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/session.dart';

/// Square-cornered like a tile, with initials when there is no picture.
class Avatar extends ConsumerWidget {
  const Avatar(this.profile, {super.key, this.size = 44});
  final Profile? profile;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette, u = profile;
    final initials = (u?.displayName ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first.toUpperCase()).join();
    final fallback = ColoredBox(color: p.glaze, child: Center(child: initials.isEmpty ? Icon(Icons.person_rounded, size: size * .5, color: p.onGlaze)
        : Text(initials, textScaler: TextScaler.noScaling, style: context.type.titleMedium!.copyWith(fontSize: size * .36, color: p.onGlaze))));
    return ExcludeSemantics(child: ClipRRect(borderRadius: BorderRadius.circular(size * .3), child: SizedBox.square(dimension: size, child: u == null || u.avatarVersion == 0
        ? fallback
        : Image(image: PrivateImage(ref.watch(privateFilesProvider), AuthRepository.avatarPath(u.uid), version: u.avatarVersion), fit: BoxFit.cover, gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback, frameBuilder: (_, c, f, sync) => sync || f != null ? c : fallback))));
  }
}
