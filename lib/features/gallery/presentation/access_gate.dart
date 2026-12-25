import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../domain/media.dart';
import 'gallery_providers.dart';

/// Shows [child] once Tessera may read the library; otherwise explains what is needed and how to allow it.
class AccessGate extends ConsumerWidget {
  const AccessGate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(galleryAccessProvider);
    final c = ref.read(galleryAccessProvider.notifier);
    return switch (access) {
      AsyncValue(value: final a?) when a.canRead => child,
      AsyncValue(value: GalleryAccess.blocked) => EmptyState(
        icon: Icons.lock_outline_rounded, title: 'Photo access is off',
        body: 'Tessera can’t show your library until you allow it. Open settings, choose Photos, then come back here.',
        action: BusyButton(label: 'Open settings', onPressed: c.openSettings, expand: false)),
      AsyncValue(value: GalleryAccess()) => EmptyState(
        icon: Icons.photo_library_outlined, title: 'Let Tessera see your photos',
        body: 'It needs access to show, organise and edit them. They stay on your device unless you choose to back up or send something.',
        action: BusyButton(label: 'Continue', onPressed: c.request, expand: false)),
      AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(galleryAccessProvider)),
      _ => const Loading(),
    };
  }
}

/// Reminds people with a partial grant why some photos are missing, and lets them add more.
class LimitedBanner extends ConsumerWidget {
  const LimitedBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(galleryAccessProvider).value != GalleryAccess.limited) return const SizedBox.shrink();
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.xs), padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(color: p.glaze, borderRadius: BorderRadius.circular(Radii.control)),
      child: Row(children: [
        Expanded(child: Text('You’re sharing selected photos only.', style: context.type.titleSmall!.copyWith(color: p.onGlaze))),
        TextButton(onPressed: () => guarded(context, ref.read(galleryAccessProvider.notifier).manageLimited), child: const Text('Add more')),
      ]),
    );
  }
}
