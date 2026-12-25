import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import 'admin_app.dart';
import 'admin_providers.dart';
import 'audit_page.dart';
import 'overview_page.dart';
import 'reports_page.dart';
import 'users_page.dart';

enum AdminSection {
  overview('Overview', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded),
  users('Users', Icons.people_outline_rounded, Icons.people_rounded),
  reports('Reports', Icons.flag_outlined, Icons.flag_rounded),
  audit('Audit log', Icons.receipt_long_outlined, Icons.receipt_long_rounded);

  const AdminSection(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon, activeIcon;
}

final sectionProvider = NotifierProvider<SectionController, AdminSection>(SectionController.new);

class SectionController extends Notifier<AdminSection> {
  @override
  AdminSection build() => AdminSection.overview;
  void go(AdminSection s) => state = s;
}

/// Wide enough for a list and its detail side by side.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1000;

/// Below this the sections move to a bar along the bottom.
bool hasRail(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;

class AdminShell extends ConsumerWidget {
  const AdminShell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(sectionProvider);
    final me = ref.watch(meProvider);
    final open = ref.watch(reportsProvider(true)).value?.length ?? 0;
    final sections = [for (final s in AdminSection.values) if (s != AdminSection.audit || me.isAdmin) s];
    final body = switch (section) {
      AdminSection.overview => const OverviewPage(),
      AdminSection.users => const UsersPage(),
      AdminSection.reports => const ReportsPage(),
      AdminSection.audit => me.isAdmin ? const AuditLogPage() : const OverviewPage(),
    };
    void go(AdminSection s) => ref.read(sectionProvider.notifier).go(s);

    if (hasRail(context)) {
      return Scaffold(body: Row(children: [
        Container(
          width: 224, padding: const EdgeInsets.fromLTRB(Space.m, Space.xl, Space.m, Space.l),
          decoration: BoxDecoration(color: context.palette.surface, border: Border(right: BorderSide(color: context.palette.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(Space.s, 0, 0, Space.xl), child: Row(children: [
              const TesseraMark(size: 28), const SizedBox(width: Space.m), Text('Console', style: context.type.headlineSmall),
            ])),
            for (final s in sections) _RailItem(section: s, selected: s == section, badge: s == AdminSection.reports ? open : 0, onTap: () => go(s)),
            const Spacer(),
            const _AccountButton(expanded: true),
          ]),
        ),
        Expanded(child: body),
      ]));
    }
    return Scaffold(
      appBar: AppBar(title: Row(children: [const TesseraMark(size: 24), const SizedBox(width: Space.m), Text(section.label)]), actions: const [_AccountButton(), SizedBox(width: Space.s)]),
      body: body,
      bottomNavigationBar: NavigationBar(
        backgroundColor: context.palette.surface, indicatorColor: context.palette.glaze,
        selectedIndex: sections.indexOf(section).clamp(0, sections.length - 1), onDestinationSelected: (i) => go(sections[i]),
        destinations: [for (final s in sections) NavigationDestination(
          label: s.label, selectedIcon: Icon(s.activeIcon),
          icon: Badge(isLabelVisible: s == AdminSection.reports && open > 0, label: Text('$open'), backgroundColor: context.palette.cobalt, textColor: context.palette.onCobalt, child: Icon(s.icon)))],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.section, required this.selected, required this.badge, required this.onTap});
  final AdminSection section;
  final bool selected;
  final int badge;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.palette, c = selected ? p.onGlaze : p.ink;
    return Padding(padding: const EdgeInsets.only(bottom: 4), child: Semantics(selected: selected, child: Material(
      color: selected ? p.glaze : Colors.transparent, borderRadius: BorderRadius.circular(Radii.control),
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(Radii.control),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 13), child: Row(children: [
          Icon(selected ? section.activeIcon : section.icon, size: 21, color: c), const SizedBox(width: Space.m),
          Expanded(child: Text(section.label, style: context.type.titleSmall!.copyWith(color: c))), CountBadge(badge),
        ])),
      ),
    )));
  }
}

class _AccountButton extends ConsumerWidget {
  const _AccountButton({this.expanded = false});
  final bool expanded;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider), mode = ref.watch(themeModeProvider);
    return MenuAnchor(
      menuChildren: [
        if (!expanded) Padding(padding: const EdgeInsets.all(Space.m), child: Text('${me.email ?? ''}\n${me.role.label}', style: context.type.bodySmall)),
        for (final (m, label) in const [(ThemeMode.system, 'Match system'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')])
          MenuItemButton(
            leadingIcon: Icon(m == mode ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 18),
            onPressed: () => ref.read(themeModeProvider.notifier).set(m), child: Text(label)),
        const Divider(),
        MenuItemButton(leadingIcon: const Icon(Icons.logout_rounded, size: 18), onPressed: () => guarded(context, () => signOutStaff(ref)), child: const Text('Sign out')),
      ],
      builder: (context, menu, _) {
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        if (!expanded) return IconButton(tooltip: 'Account', onPressed: toggle, icon: const Icon(Icons.account_circle_outlined));
        return InkWell(
          onTap: toggle, borderRadius: BorderRadius.circular(Radii.control),
          child: Padding(padding: const EdgeInsets.all(Space.s), child: Row(children: [
            Icon(Icons.account_circle_outlined, color: context.palette.muted), const SizedBox(width: Space.s),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me.role.label, style: context.type.titleSmall),
              Text(me.email ?? '', style: context.type.bodySmall, overflow: TextOverflow.ellipsis),
            ])),
            Icon(Icons.unfold_more_rounded, size: 18, color: context.palette.muted),
          ])),
        );
      },
    );
  }
}

/// Title row shared by every section.
class PageHeading extends StatelessWidget {
  const PageHeading(this.title, {super.key, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    // On phones the app bar already names the section.
    final named = !hasRail(context);
    if (named && subtitle == null && actions.isEmpty) return const SizedBox.shrink();
    return Padding(
    padding: const EdgeInsets.only(bottom: Space.l),
    child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!named) Semantics(header: true, child: Text(title, style: context.type.headlineMedium)),
        if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, style: context.type.bodyMedium!.copyWith(color: context.palette.muted))),
      ])),
      ...actions,
    ]),
    );
  }
}

/// A list on the left and its detail on the right; on narrow screens the detail opens on top.
class SplitView extends StatelessWidget {
  const SplitView({super.key, required this.list, required this.detail, required this.placeholder, required this.onClose});
  final Widget list, placeholder;
  final Widget? detail;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) {
      if (detail == null) return list;
      return PopScope(
        canPop: false, onPopInvokedWithResult: (_, _) => onClose(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(Space.s, Space.s, 0, 0), child: TextButton.icon(onPressed: onClose, icon: const Icon(Icons.arrow_back_rounded, size: 20), label: const Text('Back to list'))),
          Expanded(child: detail!),
        ]));
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(flex: 5, child: list),
      VerticalDivider(width: 1, color: context.palette.line),
      Expanded(flex: 6, child: detail ?? placeholder),
    ]);
  }
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.danger = false, this.quiet = false});
  final String text;
  final IconData? icon;
  final bool danger, quiet;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = danger ? p.danger : quiet ? p.muted : p.onGlaze;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: danger ? p.danger.withValues(alpha: .12) : quiet ? p.raised : p.glaze, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
        Text(text, style: context.type.labelSmall!.copyWith(color: fg, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// A row in the user and report lists.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: Space.s), child: Semantics(
    button: true, selected: selected, child: Material(
      color: selected ? context.palette.glaze : context.palette.surface, borderRadius: BorderRadius.circular(16),
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(16), child: Padding(padding: const EdgeInsets.all(14), child: child))),
  ));
}

class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key, this.copyable = false});
  final String label, value;
  final bool copyable;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 11),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 128, child: Text(label, style: context.type.bodyMedium!.copyWith(color: context.palette.muted))),
      Expanded(child: copyable ? SelectableText(value, style: context.type.bodyMedium) : Text(value, style: context.type.bodyMedium)),
    ]),
  );
}

/// Asks why. The answer goes in the audit log, so an empty one isn't accepted.
Future<String?> askReason(BuildContext context, {required String title, required String body, required String action, bool danger = false}) =>
    showDialog<String>(context: context, builder: (_) => _PromptDialog(title: title, body: body, action: action, danger: danger, hint: 'Reason, for the audit log',
        accepts: (v) => v.length >= 3, maxLines: 3));

/// For what can't be undone: the button stays off until [phrase] is typed exactly.
Future<bool> confirmTyped(BuildContext context, {required String title, required String body, required String action, required String phrase}) async =>
    await showDialog<String>(context: context, builder: (_) => _PromptDialog(title: title, body: body, action: action, danger: true, hint: 'Type $phrase',
        accepts: (v) => v == phrase)) != null;

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({required this.title, required this.body, required this.action, required this.danger, required this.hint, required this.accepts, this.maxLines = 1});
  final String title, body, action, hint;
  final bool danger;
  final bool Function(String) accepts;
  final int maxLines;
  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette, ok = widget.accepts(_c.text.trim());
    void submit() => ok ? Navigator.pop(context, _c.text.trim()) : null;
    return AlertDialog(
      title: Text(widget.title),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.body), const SizedBox(height: Space.l),
        TextField(controller: _c, autofocus: true, minLines: 1, maxLines: widget.maxLines, maxLength: 1000, onChanged: (_) => setState(() {}),
            onSubmitted: (_) => submit(), decoration: InputDecoration(labelText: widget.hint, counterText: '')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(style: widget.danger ? FilledButton.styleFrom(backgroundColor: p.danger, foregroundColor: p.ground) : null, onPressed: ok ? submit : null, child: Text(widget.action)),
      ],
    );
  }
}
