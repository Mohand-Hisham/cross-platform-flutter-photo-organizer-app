import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../util/failure.dart';
import 'tokens.dart';

/// The mark: four tiles, one of them lifted out of the grid.
class TesseraMark extends StatelessWidget {
  const TesseraMark({super.key, this.size = 40, this.color, this.accent});
  final double size;
  final Color? color, accent;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(color ?? context.palette.cobalt, accent ?? context.palette.saffron),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, this.accent);
  final Color color, accent;
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 100;
    final r = Radius.circular(9 * u);
    final p = Paint()..color = color;
    canvas.drawRRect(RRect.fromLTRBR(6 * u, 6 * u, 58 * u, 58 * u, r), p);
    canvas.drawRRect(RRect.fromLTRBR(6 * u, 64 * u, 34 * u, 94 * u, r), p);
    canvas.drawRRect(RRect.fromLTRBR(40 * u, 64 * u, 94 * u, 94 * u, r), p);
    canvas.save();
    canvas.translate(80 * u, 32 * u);
    canvas.rotate(.26);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 27 * u, height: 42 * u), r), Paint()..color = accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color || old.accent != accent;
}

/// Runs [onPressed] once at a time, shows progress, and reports failures in plain words.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.tonal = false, this.danger = false, this.expand = true});
  final String label;
  final IconData? icon;
  final FutureOr<void> Function()? onPressed;
  final bool tonal, danger, expand;
  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;
  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } on Cancelled {
      // Backing out isn't an error.
    } catch (e) {
      if (mounted) showNotice(context, describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = widget.danger
        ? FilledButton.styleFrom(backgroundColor: p.danger, foregroundColor: p.ground)
        : widget.tonal ? FilledButton.styleFrom(backgroundColor: p.glaze, foregroundColor: p.onGlaze) : null;
    final fg = widget.danger ? p.ground : widget.tonal ? p.onGlaze : p.onCobalt;
    final child = AnimatedSwitcher(
      duration: Motion.quick,
      child: _busy
          ? SizedBox.square(key: const ValueKey('busy'), dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg, semanticsLabel: widget.label))
          : Row(key: const ValueKey('label'), mainAxisSize: MainAxisSize.min, children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
            ]),
    );
    final b = FilledButton(style: style, onPressed: widget.onPressed == null || _busy ? null : _run, child: child);
    return widget.expand ? SizedBox(width: double.infinity, child: b) : b;
  }
}

void showNotice(BuildContext context, String message, {String? action, VoidCallback? onAction}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    action: action == null ? null : SnackBarAction(label: action, onPressed: onAction!),
  ));
}

/// Runs an action from a menu or icon, showing its failure as a notice.
Future<T?> guarded<T>(BuildContext context, Future<T> Function() action, {String? done}) async {
  try {
    final r = await action();
    if (done != null && context.mounted) showNotice(context, done);
    return r;
  } on Cancelled {
    return null;
  } catch (e) {
    if (context.mounted) showNotice(context, describeError(e));
    return null;
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String action, bool danger = false}) async {
  final p = context.palette;
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title), content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              style: danger ? FilledButton.styleFrom(backgroundColor: p.danger, foregroundColor: p.ground) : null,
              onPressed: () => Navigator.pop(c, true), child: Text(action)),
          ],
        ),
      ) ?? false;
}

Future<String?> askText(BuildContext context, {required String title, required String action, String initial = '', String? hint, int max = 80}) {
  return showDialog<String>(context: context, builder: (_) => _TextDialog(title, action, initial, hint, max));
}

class _TextDialog extends StatefulWidget {
  const _TextDialog(this.title, this.action, this.initial, this.hint, this.max);
  final String title, action, initial;
  final String? hint;
  final int max;
  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _c = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _c.text.trim();
    if (v.isNotEmpty) Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(controller: _c, autofocus: true, maxLength: widget.max, textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: widget.hint, counterText: ''), onSubmitted: (_) => _submit()),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}

/// An empty or blocked screen: says what goes here and offers the one next step.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.body, this.action, this.secondary});
  final IconData icon;
  final String title, body;
  final Widget? action, secondary;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Space.xxl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 64, height: 64, alignment: Alignment.center,
            decoration: BoxDecoration(color: context.palette.glaze, borderRadius: BorderRadius.circular(18)),
            child: Icon(icon, size: 30, color: context.palette.onGlaze),
          ),
          const SizedBox(height: Space.l),
          Text(title, style: context.type.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: Space.s),
          Text(body, style: context.type.bodyMedium!.copyWith(color: context.palette.muted), textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: Space.xl), action!],
          if (secondary != null) ...[const SizedBox(height: Space.xs), secondary!],
        ]),
      ),
    ),
  );
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.cloud_off_rounded, title: "This didn't load", body: describeError(error),
    action: onRetry == null ? null : BusyButton(label: 'Try again', tonal: true, onPressed: onRetry, expand: false),
  );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3)));
}

/// Rounded surface that groups related rows.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.title, this.footnote});
  final String? title, footnote;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xl),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title != null) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text(title!, style: context.type.titleSmall!.copyWith(color: context.palette.muted))),
      Material(
        color: context.palette.surface, borderRadius: BorderRadius.circular(Radii.card), clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) const Divider(indent: Space.l, endIndent: Space.l), c],
        ]),
      ),
      if (footnote != null) Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text(footnote!, style: context.type.bodySmall)),
    ]),
  );
}

class NavRow extends StatelessWidget {
  const NavRow({super.key, required this.icon, required this.title, this.subtitle, this.onTap, this.danger = false, this.trailing});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = danger ? context.palette.danger : null;
    return ListTile(
      leading: Icon(icon, color: c), title: Text(title, style: TextStyle(color: c)), minTileHeight: 58,
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing ?? (onTap == null || danger ? null : Icon(Icons.chevron_right_rounded, color: context.palette.muted)),
      onTap: onTap,
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});
  final int count;
  @override
  Widget build(BuildContext context) => count <= 0 ? const SizedBox.shrink() : Container(
    constraints: const BoxConstraints(minWidth: 20), height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    decoration: BoxDecoration(color: context.palette.cobalt, borderRadius: BorderRadius.circular(7)),
    child: Center(widthFactor: 1, child: Text(count > 99 ? '99+' : '$count', style: context.type.labelSmall!.copyWith(color: context.palette.onCobalt, fontWeight: FontWeight.w700))),
  );
}

Future<T?> pushScreen<T>(BuildContext context, Widget screen, {bool modal = false}) =>
    Navigator.of(context, rootNavigator: true).push<T>(MaterialPageRoute(builder: (_) => screen, fullscreenDialog: modal));

/// Fades instead of sliding, so a Hero photo appears to grow out of the grid.
Future<T?> pushFade<T>(BuildContext context, Widget screen) => Navigator.of(context, rootNavigator: true).push<T>(PageRouteBuilder(
  opaque: false, transitionDuration: Motion.normal, reverseTransitionDuration: Motion.normal,
  pageBuilder: (_, _, _) => screen, transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c)));

Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
  context: context, useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
  builder: (c) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom), child: SafeArea(top: false, child: builder(c))));
