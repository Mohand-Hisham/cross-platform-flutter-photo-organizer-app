import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../../../core/util/format.dart';
import 'backup_controller.dart';
import 'backup_screen.dart';

({IconData icon, String title, String? body}) describeBackup(BackupState s) => switch (s.phase) {
  BackupPhase.off => (icon: Icons.cloud_outlined, title: 'Backup is off', body: 'Nothing is uploaded unless you turn it on'),
  BackupPhase.idle => (icon: Icons.cloud_done_outlined, title: 'Up to date', body: null),
  BackupPhase.preparing => (icon: Icons.cloud_sync_outlined, title: 'Checking for new photos', body: null),
  BackupPhase.uploading => (icon: Icons.cloud_upload_outlined, title: 'Backing up ${s.progress.done + s.progress.failed} of ${plural(s.progress.total, 'item')}', body: s.progress.current),
  BackupPhase.waitingForWifi => (icon: Icons.wifi_off_rounded, title: 'Waiting for Wi‑Fi', body: 'Backup continues when you’re connected'),
  BackupPhase.offline => (icon: Icons.cloud_off_rounded, title: 'You’re offline', body: 'Backup continues when you’re connected'),
  BackupPhase.full => (icon: Icons.sd_card_alert_outlined, title: 'Your storage is full', body: 'Delete some cloud copies to make room'),
  BackupPhase.failed => (icon: Icons.sync_problem_rounded, title: 'Backup didn’t finish', body: s.message),
};

/// Small status in the timeline's app bar. Hidden while backup is off.
class BackupIndicator extends ConsumerWidget {
  const BackupIndicator({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(backupControllerProvider);
    if (s.phase == BackupPhase.off) return const SizedBox.shrink();
    final d = describeBackup(s), p = context.palette;
    final bad = s.phase == BackupPhase.full || s.phase == BackupPhase.failed;
    return IconButton(tooltip: d.title, onPressed: () => pushScreen<void>(context, const BackupScreen()), icon: s.running
        ? SizedBox.square(dimension: 22, child: Stack(alignment: Alignment.center, children: [CircularProgressIndicator(strokeWidth: 2.4, value: s.phase == BackupPhase.uploading ? s.progress.overall : null), Icon(Icons.arrow_upward_rounded, size: 12, color: p.cobalt)]))
        : Icon(d.icon, color: bad ? p.danger : null));
  }
}
