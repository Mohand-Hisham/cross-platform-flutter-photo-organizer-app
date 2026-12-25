import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/tokens.dart';
import '../features/sharing/presentation/sharing_providers.dart';

/// Bottom navigation, with Create as a raised tile in the middle.
class AppShell extends ConsumerWidget {
  const AppShell(this.shell, {super.key});
  final StatefulNavigationShell shell;
  static const _tabs = [
    (Icons.photo_outlined, Icons.photo_rounded, 'Photos'), (Icons.photo_album_outlined, Icons.photo_album_rounded, 'Albums'), (Icons.add_rounded, Icons.add_rounded, 'Create'),
    (Icons.send_outlined, Icons.send_rounded, 'Sharing'), (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette, unread = ref.watch(attentionProvider);
    return PopScope(
      canPop: shell.currentIndex == 0, onPopInvokedWithResult: (popped, _) => popped ? null : shell.goBranch(0),
      child: Scaffold(body: shell, bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.line))),
        child: SafeArea(top: false, child: SizedBox(height: 66, child: Row(children: [
          for (final (i, (icon, active, label)) in _tabs.indexed) Expanded(child: _tab(context, i, icon, active, label, unread)),
        ]))))));
  }

  Widget _tab(BuildContext context, int i, IconData icon, IconData active, String label, int unread) {
    final p = context.palette, on = shell.currentIndex == i, create = i == 2, badge = i == 3 && unread > 0;
    return Semantics(selected: on, button: true, label: badge ? '$label, $unread unread' : label, excludeSemantics: true, onTap: () => shell.goBranch(i), child: InkResponse(
      radius: 40, highlightShape: BoxShape.rectangle,
      onTap: () {
        if (!on) HapticFeedback.selectionClick();
        shell.goBranch(i, initialLocation: on);
      },
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        AnimatedContainer(duration: Motion.normal, curve: Motion.curve, width: create ? 46 : 52, height: 32, decoration: BoxDecoration(color: create ? p.cobalt : on ? p.glaze : p.glaze.withValues(alpha: 0), borderRadius: BorderRadius.circular(11)),
          child: Badge(isLabelVisible: badge, backgroundColor: p.saffron, smallSize: 9, alignment: const Alignment(.5, -.7), child: Center(child: Icon(on ? active : icon, size: 23, color: create ? p.onCobalt : on ? p.onGlaze : p.muted)))),
        const SizedBox(height: 4),
        Text(label, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2), maxLines: 1, style: context.type.labelSmall!.copyWith(color: on ? p.ink : p.muted, fontWeight: on ? FontWeight.w600 : FontWeight.w500)),
      ])));
  }
}
