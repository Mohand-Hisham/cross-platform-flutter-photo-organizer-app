import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/firebase/firebase_providers.dart';

enum StaffRole {
  admin('Admin'),
  moderator('Moderator');

  const StaffRole(this.label);
  final String label;
  static StaffRole? parse(Object? v) => values.where((r) => r.name == v).firstOrNull;
}

/// Who is using the console.
@immutable
sealed class StaffState {
  const StaffState();

  /// Reads the role from the signed ID token. The server checks it again on every request.
  factory StaffState.from({required String uid, required String? email, required Map<String, dynamic>? claims}) {
    final role = StaffRole.parse(claims?['role']);
    return role == null ? NotStaff(email) : Staff(uid: uid, email: email, role: role);
  }
}

class StaffSignedOut extends StaffState {
  const StaffSignedOut();
}

class NotStaff extends StaffState {
  const NotStaff(this.email);
  final String? email;
}

class Staff extends StaffState {
  const Staff({required this.uid, required this.email, required this.role});
  final String uid;
  final String? email;
  final StaffRole role;
  bool get isAdmin => role == StaffRole.admin;
}

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
DateTime? _ms(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

@immutable
class DayStats {
  const DayStats(this.day, {this.signups = 0, this.shares = 0, this.bytesUploaded = 0});
  final DateTime day;
  final int signups, shares, bytesUploaded;
}

/// The last [length] UTC days, oldest first. The backend writes nothing on quiet days, so gaps become zeros.
List<DayStats> fillDays(List<Map<String, dynamic>> raw, {required DateTime now, int length = 30}) {
  final byDay = {for (final r in raw) r['day']: r};
  final u = now.toUtc();
  return [
    for (var i = length - 1; i >= 0; i--)
      () {
        final d = DateTime.utc(u.year, u.month, u.day - i);
        final r = byDay[d.toIso8601String().substring(0, 10)];
        return DayStats(d, signups: _int(r?['signups']), shares: _int(r?['shares']), bytesUploaded: _int(r?['bytesUploaded']));
      }(),
  ];
}

/// The smallest round number that leaves the tallest bar inside the plot. Byte axes round in 1024s.
double niceMax(num value, {bool bytes = false}) {
  if (value <= 0) return bytes ? 1024 : 4;
  var unit = 1.0;
  if (bytes) {
    while (value / unit >= 1024) {
      unit *= 1024;
    }
  } else if (value <= 4) {
    return 4;
  }
  final v = value / unit;
  final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final m in const [1, 2, 4, 6, 8, 10]) {
    if (v <= m * p + 1e-9) return m * p * unit;
  }
  return 10 * p * unit;
}

@immutable
class Overview {
  const Overview._(this._m, this.days);
  factory Overview.from(Map<String, dynamic> m, {DateTime? now}) =>
      Overview._(m, fillDays([for (final d in m['days'] as List? ?? const <Object>[]) deepMap(d)], now: now ?? DateTime.now()));
  final Map<String, dynamic> _m;
  final List<DayStats> days;
  int get users => _int(_m['users']);
  int get suspended => _int(_m['suspended']);
  int get activeDay => _int(_m['activeDay']);
  int get activeWeek => _int(_m['activeWeek']);
  int get activeMonth => _int(_m['activeMonth']);
  int get backupEnabled => _int(_m['backupEnabled']);
  int get backupBytes => _int(_m['backupBytes']);
  int get backupItems => _int(_m['backupItems']);
  int get shares => _int(_m['shares']);
  int get sharedBytes => _int(_m['sharedBytes']);
  int get pendingShares => _int(_m['pendingShares']);
  int get openReports => _int(_m['openReports']);
}

@immutable
class AdminUser {
  const AdminUser({required this.uid, this.username, this.displayName, this.email, this.status = 'active', this.role, this.usedBytes = 0,
      this.quotaBytes = 0, this.mediaCount = 0, this.createdAt, this.lastActiveAt});
  factory AdminUser.from(Map<String, dynamic> m) => AdminUser(
      uid: m['uid'] as String, username: m['username'] as String?, displayName: m['displayName'] as String?, email: m['email'] as String?,
      status: m['status'] as String? ?? 'active', role: StaffRole.parse(m['role']), usedBytes: _int(m['usedBytes']), quotaBytes: _int(m['quotaBytes']),
      mediaCount: _int(m['mediaCount']), createdAt: _ms(m['createdAt']), lastActiveAt: _ms(m['lastActiveAt']));
  final String uid, status;
  final String? username, displayName, email;
  final StaffRole? role;
  final int usedBytes, quotaBytes, mediaCount;
  final DateTime? createdAt, lastActiveAt;

  bool get suspended => status == 'suspended';
  String get name => displayName ?? email ?? 'Unnamed account';

  AdminUser copyWith({String? status, StaffRole? Function()? role, int? quotaBytes}) => AdminUser(
      uid: uid, username: username, displayName: displayName, email: email, status: status ?? this.status, role: role == null ? this.role : role(),
      usedBytes: usedBytes, quotaBytes: quotaBytes ?? this.quotaBytes, mediaCount: mediaCount, createdAt: createdAt, lastActiveAt: lastActiveAt);
}

const reportReasons = {
  'nudity': 'Nudity or sexual content',
  'minor_safety': 'Child safety',
  'harassment': 'Harassment or bullying',
  'violence': 'Violence or threats',
  'spam': 'Spam',
  'impersonation': 'Impersonation',
  'other': 'Something else',
};

const reportResolutions = {'dismiss': 'Dismissed', 'remove_content': 'Content removed', 'suspend_user': 'Account suspended'};

@immutable
class Report {
  const Report({required this.id, required this.targetType, required this.targetId, required this.reportedUid, required this.reporterId,
      required this.reason, required this.open, this.details, this.createdAt, this.resolution, this.resolvedBy, this.resolvedAt, this.note});
  factory Report.from(String id, Map<String, dynamic> m) => Report(
      id: id, targetType: m['targetType'] as String, targetId: m['targetId'] as String, reportedUid: m['reportedUid'] as String,
      reporterId: m['reporterId'] as String, reason: m['reason'] as String, open: m['status'] == 'open', details: m['details'] as String?,
      createdAt: readTime(m['createdAt']), resolution: m['resolution'] as String?, resolvedBy: m['resolvedBy'] as String?,
      resolvedAt: readTime(m['resolvedAt']), note: m['note'] as String?);
  final String id, targetType, targetId, reportedUid, reporterId, reason;
  final bool open;
  final String? details, resolution, resolvedBy, note;
  final DateTime? createdAt, resolvedAt;
  bool get isShare => targetType == 'share';
  bool get urgent => open && reason == 'minor_safety';
  String get reasonLabel => reportReasons[reason] ?? reason;
}

/// Open child-safety reports come first; otherwise the order is kept.
List<Report> byUrgency(List<Report> reports) => [...reports.where((r) => r.urgent), ...reports.where((r) => !r.urgent)];

@immutable
class ReportedItem {
  const ReportedItem({required this.path, required this.name, required this.isVideo, required this.size, required this.contentType});

  /// Storage folder holding `original` and `thumb`.
  final String path;
  final String name, contentType;
  final bool isVideo;
  final int size;
}

@immutable
class ReportedShare {
  const ReportedShare({required this.title, required this.note, required this.status, required this.items});
  final String? title, note;
  final String status;
  final List<ReportedItem> items;
}

@immutable
class AuditEntry {
  const AuditEntry({required this.id, required this.actorId, required this.action, required this.target, required this.detail, this.at});
  final String id, actorId, action, target;
  final Map<String, dynamic> detail;
  final DateTime? at;

  String get label => switch (action) {
    'user.suspended' => 'Suspended an account',
    'user.active' => 'Restored an account',
    'user.role' => detail['role'] == null ? 'Removed a staff role' : 'Made someone ${detail['role'] == 'admin' ? 'an admin' : 'a moderator'}',
    'user.quota' => 'Set storage to ${detail['gigabytes']} GB',
    'user.deleted' => 'Deleted an account',
    'report.dismiss' => 'Dismissed a report',
    'report.remove_content' => 'Removed reported content',
    'report.suspend_user' => 'Suspended an account from a report',
    _ => action,
  };

  /// The account an entry is about.
  String? get subjectUid => action.startsWith('user.') ? target : detail['reportedUid'] as String?;
}
