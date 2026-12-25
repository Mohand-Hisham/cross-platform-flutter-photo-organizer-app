import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../collage/domain/collage.dart';
import '../gallery/domain/media.dart';
import '../gallery/presentation/gallery_providers.dart';
import '../profile/legal_screens.dart';

const onboardedKey = 'onboarding.done';

/// First launch: what Tessera is, then exactly what photo access means, and only then the system dialog.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _explain = false;

  Future<void> _finish() async {
    await ref.read(prefsProvider).setBool(onboardedKey, true);
    if (mounted) context.go('/photos');
  }

  Future<void> _allow() async {
    final a = await ref.read(galleryAccessProvider.notifier).request();
    if (!mounted) return;
    if (a.canRead) return _finish();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_explain, onPopInvokedWithResult: (p, _) => p ? null : setState(() => _explain = false),
    child: Scaffold(body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: AnimatedSwitcher(
      duration: Motion.normal, switchInCurve: Motion.curve, child: _explain ? _permission(context) : _welcome(context)))))));

  Widget _welcome(BuildContext context) => Column(key: const ValueKey('welcome'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Expanded(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(reverse: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: (box.maxHeight - 230).clamp(160, 640), child: const Padding(padding: EdgeInsets.all(Space.l), child: _TileWall())),
      Padding(padding: const EdgeInsets.symmetric(horizontal: Space.xl), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Every photo\nin its place', style: context.type.displayLarge), const SizedBox(height: Space.m),
        Text('Organise your library, make collages, edit, and send photos to people you know. Private by default.', style: context.type.bodyLarge!.copyWith(color: context.palette.muted)),
      ])),
    ])))),
    Padding(padding: const EdgeInsets.fromLTRB(Space.xl, Space.l, Space.xl, Space.l), child: BusyButton(label: 'Get started', onPressed: () => setState(() => _explain = true))),
  ]);

  Widget _permission(BuildContext context) {
    final access = ref.watch(galleryAccessProvider).value;
    final blocked = access == GalleryAccess.blocked, denied = access == GalleryAccess.denied;
    return Column(key: const ValueKey('permission'), children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.m), children: [
        Text('Tessera needs to see your photos', style: context.type.displaySmall), const SizedBox(height: Space.s),
        Text('Next, your device will ask whether to allow access to your photos and videos. Here’s what that means.', style: context.type.bodyLarge!.copyWith(color: context.palette.muted)), const SizedBox(height: Space.xl),
        const _Point(Icons.grid_view_rounded, 'Used on your device', 'To display, organise and edit your photos and videos, and make collages with them.'),
        const _Point(Icons.cloud_off_rounded, 'Nothing uploads by itself', 'Photos go to cloud storage only when you turn on backup or choose to send them.'),
        const _Point(Icons.person_outline_rounded, 'Sharing is your choice', 'Photos you send can be opened by the people you send them to, once they accept.'),
        const _Point(Icons.shield_outlined, 'We don’t get access', 'The makers of Tessera don’t receive your private photos when you allow this.'),
        Text('You can allow everything or only selected photos, and change your mind in system settings.', style: context.type.bodySmall),
        Align(alignment: Alignment.centerLeft, child: TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => pushScreen<void>(context, const PrivacyScreen()), child: const Text('Read more about privacy'))),
        if (blocked || denied) Container(padding: const EdgeInsets.all(Space.l), decoration: BoxDecoration(color: context.palette.glaze, borderRadius: BorderRadius.circular(Radii.control)), child: Text(
            blocked ? 'Access is turned off. To allow it, open settings, choose Photos, then come back.' : 'Access wasn’t allowed. Without it Tessera can’t show your library. You can try again or continue and decide later.', style: context.type.bodyMedium!.copyWith(color: context.palette.onGlaze))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(Space.xl, Space.s, Space.xl, Space.l), child: Column(children: [
        BusyButton(label: blocked ? 'Open settings' : denied ? 'Ask again' : 'Continue', onPressed: blocked ? ref.read(galleryAccessProvider.notifier).openSettings : _allow),
        if (access?.canRead ?? false) TextButton(onPressed: _finish, child: const Text('Open my library')) else if (blocked || denied) TextButton(onPressed: _finish, child: const Text('Not now')),
      ])),
    ]);
  }
}

class _Point extends StatelessWidget {
  const _Point(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: Space.l), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(width: 44, height: 44, decoration: BoxDecoration(color: context.palette.glaze, borderRadius: BorderRadius.circular(13)), child: Icon(icon, size: 22, color: context.palette.onGlaze)), const SizedBox(width: Space.l),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.type.titleMedium), const SizedBox(height: 2), Text(body, style: context.type.bodyMedium!.copyWith(color: context.palette.muted))]))]));
}

/// The mark grown into a wall of tiles that settle into place. One of the app's own collage templates.
class _TileWall extends StatefulWidget {
  const _TileWall();
  @override
  State<_TileWall> createState() => _TileWallState();
}

class _TileWallState extends State<_TileWall> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _a.value = 1;
    } else if (!_a.isAnimating && _a.value == 0) {
      _a.forward();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette, cells = CollageLayout.forCount(7)[2].cells;
    final colors = [p.cobalt, p.glaze, p.raised, p.saffron, p.cobalt.withValues(alpha: .55), p.raised, p.glaze];
    return ExcludeSemantics(child: LayoutBuilder(builder: (_, c) => AnimatedBuilder(animation: _a, builder: (_, _) => Stack(clipBehavior: Clip.none, children: [
      for (final (i, r) in cells.indexed) () {
        final t = Interval(i * .08, .5 + i * .08, curve: Curves.easeOutCubic).transform(_a.value);
        return Positioned(left: r.left * c.maxWidth + 4, top: r.top * c.maxHeight + 4 + (1 - t) * 60, width: r.width * c.maxWidth - 8, height: r.height * c.maxHeight - 8, child: Opacity(opacity: t, child: Transform.rotate(
          angle: (1 - t) * (i.isEven ? .18 : -.18) + (i == 3 ? .1 * t : 0), child: DecoratedBox(decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(Radii.card))))));
      }(),
    ]))));
  }
}
