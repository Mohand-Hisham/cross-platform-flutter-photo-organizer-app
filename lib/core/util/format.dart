import 'package:intl/intl.dart';

String formatBytes(num bytes) {
  if (bytes < 1024) return '${bytes.toInt()} B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var v = bytes / 1024, i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v >= 100 || v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} ${units[i]}';
}

String plural(int n, String one, [String? many]) =>
    '${NumberFormat.decimalPattern().format(n)} ${n == 1 ? one : many ?? '${one}s'}';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

String formatDay(DateTime d, {DateTime? now}) {
  final today = dayOf(now ?? DateTime.now()), day = dayOf(d);
  // Rounding keeps this right across daylight-saving changes.
  final diff = (today.difference(day).inHours / 24).round();
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return DateFormat.EEEE().format(d);
  return day.year == today.year ? DateFormat('EEEE, d MMMM').format(d) : DateFormat('d MMMM y').format(d);
}

String formatMonth(DateTime d, {DateTime? now}) =>
    d.year == (now ?? DateTime.now()).year ? DateFormat.MMMM().format(d) : DateFormat.yMMMM().format(d);

String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final s = two(d.inSeconds % 60);
  return d.inHours > 0 ? '${d.inHours}:${two(d.inMinutes % 60)}:$s' : '${d.inMinutes}:$s';
}

/// Short relative time for chat lists: "14:05", "Tue", "3 Mar".
String formatWhen(DateTime? d, {DateTime? now}) {
  if (d == null) return '';
  final n = now ?? DateTime.now();
  final diff = (dayOf(n).difference(dayOf(d)).inHours / 24).round();
  if (diff <= 0) return DateFormat.Hm().format(d);
  if (diff < 7) return DateFormat.E().format(d);
  return d.year == n.year ? DateFormat('d MMM').format(d) : DateFormat('d MMM y').format(d);
}
