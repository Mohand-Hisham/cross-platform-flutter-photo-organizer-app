import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/firebase/private_files.dart';
import '../../core/util/failure.dart';
import '../../core/util/format.dart';
import 'admin_models.dart';
import 'admin_providers.dart';
import 'admin_shell.dart';
import 'audit_page.dart';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});
  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  bool _open = true;
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(reportsProvider(_open));
    final selected = reports.value?.where((r) => r.id == _selected).firstOrNull;
    return SplitView(
      onClose: () => setState(() => _selected = null),
      placeholder: const EmptyState(icon: Icons.flag_outlined, title: 'Choose a report', body: 'Reported photos open to you only while their report is open. Nothing else a person has stored is visible.'),
      detail: selected == null ? null : ReportDetail(selected, key: ValueKey(selected.id)),
      list: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageHeading('Reports'),
          Wrap(spacing: Space.s, children: [
            for (final (open, label) in const [(true, 'To review'), (false, 'Resolved')])
              ChoiceChip(label: Text(label), selected: _open == open, onSelected: (_) => setState(() {
                _open = open;
                _selected = null;
              })),
          ]),
          const SizedBox(height: Space.m),
          Expanded(child: switch (reports) {
            AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(reportsProvider(_open))),
            AsyncData(:final value) when value.isEmpty => EmptyState(
              icon: Icons.check_circle_outline_rounded, title: _open ? 'All caught up' : 'Nothing resolved yet',
              body: _open ? 'New reports appear here as they arrive.' : 'Decisions you make are kept here.'),
            AsyncData(:final value) => ListView(padding: const EdgeInsets.only(bottom: Space.xl), children: [
              for (final r in value) _ReportRow(r, selected: r.id == _selected, onTap: () => setState(() => _selected = r.id)),
            ]),
            _ => const Loading(),
          }),
        ]),
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow(this.report, {required this.selected, required this.onTap});
  final Report report;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListCard(selected: selected, onTap: onTap, child: Row(children: [
    Icon(report.isShare ? Icons.photo_library_outlined : Icons.person_outline_rounded, color: context.palette.muted), const SizedBox(width: Space.m),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(report.reasonLabel, style: context.type.titleMedium, overflow: TextOverflow.ellipsis),
      PersonName(report.reportedUid, style: context.type.bodySmall),
    ])),
    const SizedBox(width: Space.s),
    if (report.urgent) const Padding(padding: EdgeInsets.only(right: Space.s), child: Tag('Urgent', icon: Icons.priority_high_rounded, danger: true)),
    Text(formatWhen(report.createdAt), style: context.type.bodySmall),
  ]));
}

class ReportDetail extends ConsumerStatefulWidget {
  const ReportDetail(this.report, {super.key});
  final Report report;
  @override
  ConsumerState<ReportDetail> createState() => _ReportDetailState();
}

class _ReportDetailState extends ConsumerState<ReportDetail> {
  final _note = TextEditingController();
  Report get r => widget.report;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _resolve(ReportAction action) async {
    final deletes = r.isShare && action != ReportAction.dismiss;
    final (title, body, label) = switch (action) {
      ReportAction.dismiss => ('Dismiss this report?', r.isShare ? 'The share stays as it is and you lose access to its photos.' : 'No action is taken against the account.', 'Dismiss'),
      ReportAction.removeContent => ('Remove this content?', 'The shared photos are deleted for both people. This can’t be undone.', 'Remove content'),
      ReportAction.suspendUser => ('Suspend this account?', 'They are signed out everywhere and can’t sign in.${deletes ? ' The shared photos are also deleted, which can’t be undone.' : ''}', 'Suspend account'),
    };
    final urgent = deletes && r.reason == 'minor_safety';
    final ok = urgent
        ? await confirmTyped(context, title: title, body: '$body Go ahead only if the legal report has been made and the evidence preserved. Type REPORTED to confirm.', action: label, phrase: 'REPORTED')
        : await confirm(context, title: title, body: body, action: label, danger: action != ReportAction.dismiss);
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context), container = ProviderScope.containerOf(context);
    final note = _note.text.trim();
    // The report leaves the open list as it resolves, taking this panel with it.
    await guarded(context, () async {
      await resolveReport(container, r, action, note.isEmpty ? null : note);
      messenger.showSnackBar(SnackBar(content: Text('${reportResolutions[action.wire]}. The report is closed.')));
    });
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(Space.xl),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(r.reasonLabel, style: context.type.headlineMedium)),
      const SizedBox(height: 4),
      Text('${r.isShare ? 'Shared photos' : 'A person'}, reported ${r.createdAt == null ? 'just now' : DateFormat('d MMM y, HH:mm').format(r.createdAt!)}', style: context.type.bodyMedium!.copyWith(color: context.palette.muted)),
      const SizedBox(height: Space.xl),
      if (r.urgent) const _LegalNotice(),
      Panel(children: [
        _Person('Reported', r.reportedUid), _Person('Reported by', r.reporterId),
        Fact('What they said', r.details ?? 'No details given', copyable: r.details != null),
        if (!r.open) ...[
          Fact('Decision', reportResolutions[r.resolution] ?? 'Resolved'),
          if (r.resolvedBy != null) _Person('Decided by', r.resolvedBy!),
          if (r.note != null) Fact('Note', r.note!),
        ],
      ]),
      if (r.isShare && r.open) ReportedPhotos(r.targetId)
      else if (r.isShare) Text('Access to the reported photos ended when this was resolved.', style: context.type.bodySmall),
      if (r.open) ...[
        TextField(controller: _note, minLines: 2, maxLines: 5, maxLength: 1000, decoration: const InputDecoration(labelText: 'Note for the audit log (optional)', counterText: '', alignLabelWithHint: true)),
        const SizedBox(height: Space.l),
        Wrap(spacing: Space.s, runSpacing: Space.s, children: [
          OutlinedButton(onPressed: () => _resolve(ReportAction.dismiss), child: const Text('Dismiss')),
          if (r.isShare) FilledButton.tonal(onPressed: () => _resolve(ReportAction.removeContent), child: const Text('Remove content')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.palette.danger, foregroundColor: context.palette.ground),
            onPressed: () => _resolve(ReportAction.suspendUser), child: const Text('Suspend account')),
        ]),
      ],
    ]),
  );
}

class _Person extends StatelessWidget {
  const _Person(this.label, this.uid);
  final String label, uid;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 11),
    child: Row(children: [
      SizedBox(width: 128, child: Text(label, style: context.type.bodyMedium!.copyWith(color: context.palette.muted))),
      Expanded(child: PersonName(uid, style: context.type.bodyMedium)),
    ]),
  );
}

class _LegalNotice extends StatelessWidget {
  const _LegalNotice();
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: Space.xl), padding: const EdgeInsets.all(Space.l),
      decoration: BoxDecoration(color: p.danger.withValues(alpha: .1), borderRadius: BorderRadius.circular(Radii.card)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.gavel_rounded, color: p.danger), const SizedBox(width: Space.m),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Report to the authorities first', style: context.type.titleMedium), const SizedBox(height: 4),
          Text('You may be legally required to report this, for example to NCMEC in the United States, and to preserve the evidence. Removing the content or suspending the account here deletes the photos. Don’t copy or forward them yourself.', style: context.type.bodyMedium),
        ])),
      ]),
    );
  }
}

/// Blurred until the moderator chooses to look, one at a time or all together.
class ReportedPhotos extends ConsumerStatefulWidget {
  const ReportedPhotos(this.shareId, {super.key});
  final String shareId;
  @override
  ConsumerState<ReportedPhotos> createState() => _ReportedPhotosState();
}

class _ReportedPhotosState extends ConsumerState<ReportedPhotos> {
  final _shown = <String>{};

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: Space.xl), child: switch (ref.watch(reportedShareProvider(widget.shareId))) {
    AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(reportedShareProvider(widget.shareId))),
    AsyncData(:final value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text([plural(value.items.length, 'reported item'), if (value.title != null) 'from “${value.title}”'].join(' '), style: context.type.titleMedium)),
        TextButton(
          onPressed: () => setState(() => _shown.length == value.items.length ? _shown.clear() : _shown.addAll(value.items.map((i) => i.path))),
          child: Text(_shown.length == value.items.length ? 'Blur all' : 'Reveal all')),
      ]),
      if (value.note != null) Padding(padding: const EdgeInsets.only(bottom: Space.m), child: Text('Sent with: “${value.note}”', style: context.type.bodyMedium)),
      GridView.extent(
        maxCrossAxisExtent: 180, mainAxisSpacing: grout, crossAxisSpacing: grout, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        children: [for (final (n, i) in value.items.indexed) _tile(i, n + 1)]),
    ]),
    _ => const SizedBox(height: 180, child: Loading()),
  });

  Widget _tile(ReportedItem i, int n) {
    final shown = _shown.contains(i.path), files = ref.watch(privateFilesProvider);
    final what = i.isVideo ? 'video' : 'photo';
    Widget image = Image(image: PrivateImage(files, '${i.path}/thumb'), fit: BoxFit.cover, excludeFromSemantics: true,
        errorBuilder: (c, _, _) => Icon(Icons.broken_image_outlined, color: c.palette.muted));
    if (!shown) image = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22, tileMode: TileMode.clamp), child: image);
    return Semantics(
      button: true, label: shown ? 'Open $what $n' : 'Reveal $what $n', excludeSemantics: true,
      child: ClipRRect(borderRadius: BorderRadius.circular(Radii.tile), child: Material(color: context.palette.raised, child: InkWell(
        onTap: () => shown ? showDialog<void>(context: context, builder: (_) => _FullView(i)) : setState(() => _shown.add(i.path)),
        child: Stack(fit: StackFit.expand, children: [
          image,
          if (!shown) const Center(child: Icon(Icons.visibility_off_outlined, color: Colors.white, shadows: [Shadow(blurRadius: 8)]))
          else if (i.isVideo) const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 40, shadows: [Shadow(blurRadius: 8)])),
        ]),
      ))),
    );
  }
}

class _FullView extends ConsumerWidget {
  const _FullView(this.item);
  final ReportedItem item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(privateFilesProvider);
    return Dialog(
      insetPadding: const EdgeInsets.all(Space.xl), clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 820), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.s, Space.s), child: Row(children: [
          Expanded(child: Text(item.name, style: context.type.titleMedium, overflow: TextOverflow.ellipsis)),
          IconButton(tooltip: 'Close', autofocus: true, onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
        ])),
        Flexible(child: item.isVideo ? _ReportedVideo(item) : InteractiveViewer(maxScale: 6, child: Image(
          image: PrivateImage(files, '${item.path}/original'), fit: BoxFit.contain, semanticLabel: 'Reported photo',
          loadingBuilder: (_, child, p) => p == null ? child : const SizedBox(height: 320, child: Loading()),
          // Some phone formats, such as HEIC, don't open in browsers.
          errorBuilder: (_, _, _) => Image(image: PrivateImage(files, '${item.path}/thumb'), fit: BoxFit.contain)))),
      ])),
    );
  }
}

/// Fetched with the moderator's own permission and played from memory. A shareable link is never made.
class _ReportedVideo extends ConsumerStatefulWidget {
  const _ReportedVideo(this.item);
  final ReportedItem item;
  static const maxBytes = 60 * 1024 * 1024;
  @override
  ConsumerState<_ReportedVideo> createState() => _ReportedVideoState();
}

class _ReportedVideoState extends ConsumerState<_ReportedVideo> {
  VideoPlayerController? _c;
  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await ref.read(privateFilesProvider).bytes('${widget.item.path}/original', maxBytes: _ReportedVideo.maxBytes);
    final c = VideoPlayerController.networkUrl(Uri.dataFromBytes(data, mimeType: widget.item.contentType));
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      throw const AppFailure('This browser can’t play this kind of video. Try Safari for videos from an iPhone.');
    }
    if (!mounted) return c.dispose();
    setState(() => _c = c);
    await c.play();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c, size = formatBytes(widget.item.size);
    if (c != null) {
      return GestureDetector(
        onTap: () => c.value.isPlaying ? c.pause() : c.play(),
        child: Semantics(button: true, label: 'Play or pause', child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))));
    }
    if (widget.item.size > _ReportedVideo.maxBytes) {
      return EmptyState(icon: Icons.movie_outlined, title: 'Too large to play here', body: 'This video is $size. An admin with access to the Firebase console can open it from Storage at ${widget.item.path}/original.');
    }
    return EmptyState(icon: Icons.movie_outlined, title: 'Reported video', body: 'It plays here without leaving a copy on this computer.',
        action: BusyButton(label: 'Load video ($size)', expand: false, onPressed: _load));
  }
}
