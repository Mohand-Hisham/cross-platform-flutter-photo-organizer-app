import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../domain/sharing.dart';
import 'sharing_providers.dart';

/// Reports a person or a share, and says plainly what moderators will be able to see.
Future<void> showReport(BuildContext context, {required String type, required String id, required String name}) =>
    showSheet<void>(context, (c) => _ReportSheet(type: type, id: id, name: name));

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.type, required this.id, required this.name});
  final String type, id, name;
  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  ReportReason? _reason;
  final _details = TextEditingController();
  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.l), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
    Text('Report ${widget.name}', style: context.type.headlineSmall), const SizedBox(height: Space.s),
    Text(widget.type == 'share' ? 'Our moderators will be able to see the photos in this share until they’ve reviewed it. They can’t see your other photos or messages. ${widget.name} won’t know who reported them.'
        : 'Our moderators will see this person’s profile and what you write here, but not your photos or messages. ${widget.name} won’t know who reported them.', style: context.type.bodySmall),
    const SizedBox(height: Space.s),
    RadioGroup<ReportReason>(groupValue: _reason, onChanged: (v) => setState(() => _reason = v), child: Column(children: [
      for (final r in ReportReason.values) RadioListTile(value: r, title: Text(r.label, style: context.type.bodyLarge), contentPadding: EdgeInsets.zero, dense: true)])),
    TextField(controller: _details, maxLength: 1000, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: 'Anything else we should know? (optional)', counterText: '')),
    const SizedBox(height: Space.l),
    BusyButton(label: 'Send report', onPressed: _reason == null ? null : () async {
      await ref.read(sharingProvider).report(type: widget.type, id: widget.id, reason: _reason!, details: _details.text.trim());
      if (!context.mounted) return;
      showNotice(context, 'Thanks. We’ll review this.');
      Navigator.pop(context);
    }),
  ]));
}
