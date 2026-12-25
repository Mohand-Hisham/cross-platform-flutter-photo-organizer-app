import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/util/format.dart';
import 'admin_models.dart';
import 'admin_providers.dart';
import 'admin_shell.dart';
import 'day_chart.dart';

final _number = NumberFormat.decimalPattern();

class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});
  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
  bool _table = false;

  @override
  Widget build(BuildContext context) => switch (ref.watch(overviewProvider)) {
    AsyncValue(value: final o?) => _content(o),
    AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(overviewProvider)),
    _ => const Loading(),
  };

  Widget _content(Overview o) {
    int sum(int Function(DayStats) f) => o.days.fold(0, (a, d) => a + f(d));
    final days = [for (final d in o.days) d.day];
    final average = o.users == 0 ? 0 : o.backupBytes / o.users;
    final groups = [
      _Group(lead: _number.format(o.users), label: 'people signed up', rows: [
        ('Active today', _number.format(o.activeDay)), ('Active this week', _number.format(o.activeWeek)),
        ('Active this month', _number.format(o.activeMonth)), ('Suspended', _number.format(o.suspended)),
      ]),
      _Group(lead: formatBytes(o.backupBytes), label: 'in private backups', rows: [
        ('Items backed up', _number.format(o.backupItems)), ('People using backup', _number.format(o.backupEnabled)),
        ('Average per person', formatBytes(average)), ('In shared copies', formatBytes(o.sharedBytes)),
      ]),
      _Group(lead: _number.format(o.shares), label: 'shares on record', rows: [
        ('Waiting for an answer', _number.format(o.pendingShares)), ('Reports to review', _number.format(o.openReports)),
      ], action: o.openReports == 0 ? null : () => ref.read(sectionProvider.notifier).go(AdminSection.reports)),
    ];
    final charts = [
      DayChart(title: 'Signups', total: plural(sum((d) => d.signups), 'new person', 'new people'), days: days, values: [for (final d in o.days) d.signups], format: _number.format),
      DayChart(title: 'Shares sent', total: plural(sum((d) => d.shares), 'share'), days: days, values: [for (final d in o.days) d.shares], format: _number.format),
      DayChart(title: 'Backup uploads', total: formatBytes(sum((d) => d.bytesUploaded)), days: days, values: [for (final d in o.days) d.bytesUploaded], format: formatBytes, bytes: true),
    ];
    // Fills the page, so short content starts at the top like every other section.
    return SizedBox.expand(child: SingleChildScrollView(
      padding: const EdgeInsets.all(Space.xl),
      child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeading('Overview', subtitle: 'Totals only. Nothing here identifies a person or a photo.', actions: [
          IconButton(tooltip: 'Refresh', onPressed: () => ref.invalidate(overviewProvider), icon: const Icon(Icons.refresh_rounded)),
        ]),
        _Columns(children: groups),
        const SizedBox(height: Space.xxl),
        Row(children: [
          Expanded(child: Semantics(header: true, child: Text('Last 30 days', style: context.type.headlineSmall))),
          TextButton.icon(onPressed: () => setState(() => _table = !_table), icon: Icon(_table ? Icons.bar_chart_rounded : Icons.table_rows_outlined, size: 19), label: Text(_table ? 'Show charts' : 'Show table')),
        ]),
        const SizedBox(height: Space.s),
        if (_table) _DayTable(o.days) else _Columns(children: charts),
        const SizedBox(height: Space.s),
        Text('Days are counted in UTC.', style: context.type.bodySmall),
      ]))),
    ));
  }
}

/// Three across when there is room, otherwise stacked.
class _Columns extends StatelessWidget {
  const _Columns({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) => c.maxWidth < 760
      ? Column(children: [for (final w in children) Padding(padding: const EdgeInsets.only(bottom: Space.m), child: SizedBox(width: double.infinity, child: w))])
      : _ThreeAcross(children: children));
}

class _ThreeAcross extends StatelessWidget {
  const _ThreeAcross({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(width: Space.l), Expanded(child: w)],
  ]);
}

class _Group extends StatelessWidget {
  const _Group({required this.lead, required this.label, required this.rows, this.action});
  final String lead, label;
  final List<(String, String)> rows;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(lead, style: context.type.displayMedium),
    Text(label, style: context.type.bodyMedium!.copyWith(color: context.palette.muted)),
    const SizedBox(height: Space.m),
    for (final (k, v) in rows)
      Container(
        padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(border: Border(top: BorderSide(color: context.palette.line))),
        child: Row(children: [Expanded(child: Text(k, style: context.type.bodyMedium)), Text(v, style: context.type.titleSmall)])),
    if (action != null) Padding(padding: const EdgeInsets.only(top: Space.xs), child: FilledButton.tonal(onPressed: action, child: const Text('Review reports'))),
  ]);
}

class _DayTable extends StatelessWidget {
  const _DayTable(this.days);
  final List<DayStats> days;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity, constraints: const BoxConstraints(maxWidth: 640), decoration: BoxDecoration(color: context.palette.surface, borderRadius: BorderRadius.circular(Radii.card)),
    child: DataTable(
      columnSpacing: 20, horizontalMargin: Space.l,
      columns: const [DataColumn(label: Text('Day')), DataColumn(label: Text('Signups'), numeric: true), DataColumn(label: Text('Shares'), numeric: true), DataColumn(label: Text('Uploaded'), numeric: true)],
      rows: [for (final d in days.reversed) DataRow(cells: [
        DataCell(Text(DateFormat('d MMM').format(d.day))), DataCell(Text(_number.format(d.signups))),
        DataCell(Text(_number.format(d.shares))), DataCell(Text(formatBytes(d.bytesUploaded))),
      ])],
    ),
  );
}
