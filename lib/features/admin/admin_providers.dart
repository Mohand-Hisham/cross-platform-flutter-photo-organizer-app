import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/firebase/firebase_providers.dart';
import '../auth/domain/session.dart';
import 'admin_models.dart';

final staffProvider = StreamProvider<StaffState>((ref) => ref.watch(authProvider).authStateChanges().asyncMap((user) async {
  if (user == null) return const StaffSignedOut();
  // Forced, so a role granted or removed since the last visit counts now.
  final token = await user.getIdTokenResult(true);
  return StaffState.from(uid: user.uid, email: user.email, claims: token.claims);
}), retry: (_, _) => null);

/// The signed-in staff member. Only read below the gate.
final meProvider = Provider<Staff>((ref) => ref.watch(staffProvider).requireValue as Staff);

Future<void> signOutStaff(WidgetRef ref) => ref.read(authProvider).signOut();
Future<void> signInWithGoogle(WidgetRef ref) => ref.read(authProvider).signInWithPopup(GoogleAuthProvider());

final overviewProvider = FutureProvider.autoDispose<Overview>(
    (ref) async => Overview.from(await ref.watch(callProvider)('adminOverview')), retry: (_, _) => null);

/// Public profile of anyone named in a report or the audit log. Null once the account is gone.
final personProvider = FutureProvider.autoDispose.family<Profile?, String>((ref, uid) async {
  final d = await ref.watch(firestoreProvider).doc('users/$uid').get();
  final m = d.data();
  return m == null ? null : Profile(uid: uid, username: m['username'] as String, displayName: m['displayName'] as String);
}, retry: (_, _) => null);

// ---- Users --------------------------------------------------------------

class UserList {
  const UserList({this.users = const [], this.cursor, this.loadingMore = false});
  final List<AdminUser> users;
  final int? cursor;
  final bool loadingMore;
}

/// Null means every status.
typedef UserQuery = ({String text, String? status});

final userQueryProvider = NotifierProvider<UserQueryController, UserQuery>(UserQueryController.new);

class UserQueryController extends Notifier<UserQuery> {
  @override
  UserQuery build() => (text: '', status: null);
  void search(String text) => state = (text: text.trim(), status: state.status);
  void filter(String? status) => state = (text: state.text, status: status);
}

final userListProvider = AsyncNotifierProvider<UserListController, UserList>(UserListController.new, retry: (_, _) => null);

class UserListController extends AsyncNotifier<UserList> {
  CallFunction get _call => ref.read(callProvider);

  @override
  Future<UserList> build() {
    ref.watch(userQueryProvider);
    return _page(null);
  }

  Future<UserList> _page(int? cursor) async {
    final q = ref.read(userQueryProvider);
    final r = await _call('adminListUsers', {
      if (q.text.isNotEmpty) 'query': q.text,
      if (q.status != null) 'status': q.status,
      'cursor': ?cursor,
    });
    return UserList(users: [for (final u in r['users'] as List) AdminUser.from(deepMap(u))], cursor: (r['cursor'] as num?)?.toInt());
  }

  Future<void> loadMore() async {
    final now = state.value;
    if (now == null || now.cursor == null || now.loadingMore) return;
    state = AsyncData(UserList(users: now.users, cursor: now.cursor, loadingMore: true));
    try {
      final next = await _page(now.cursor);
      // Accounts can share a creation time, so drop any that came round twice.
      final have = {for (final u in now.users) u.uid};
      state = AsyncData(UserList(users: [...now.users, ...next.users.where((u) => !have.contains(u.uid))], cursor: next.cursor));
    } catch (_) {
      state = AsyncData(now);
      rethrow;
    }
  }

  void _replace(AdminUser u, AdminUser? next) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData(UserList(cursor: now.cursor, users: [for (final x in now.users) if (x.uid != u.uid) x else ?next]));
  }

  Future<void> setSuspended(AdminUser u, bool suspended, String note) async {
    final status = suspended ? 'suspended' : 'active';
    await _call('adminSetUserStatus', {'uid': u.uid, 'status': status, 'note': note});
    _replace(u, u.copyWith(status: status));
  }

  Future<void> setRole(AdminUser u, StaffRole? role) async {
    await _call('adminSetUserRole', {'uid': u.uid, 'role': role?.name});
    _replace(u, u.copyWith(role: () => role));
  }

  Future<void> setQuota(AdminUser u, int gigabytes) async {
    await _call('adminSetQuota', {'uid': u.uid, 'gigabytes': gigabytes});
    _replace(u, u.copyWith(quotaBytes: gigabytes * 1024 * 1024 * 1024));
  }

  Future<void> delete(AdminUser u) async {
    await _call('adminDeleteUser', {'uid': u.uid});
    _replace(u, null);
  }
}

// ---- Reports ------------------------------------------------------------

/// Live list. The argument is whether to show open or resolved reports.
final reportsProvider = StreamProvider.autoDispose.family<List<Report>, bool>((ref, open) => ref
    .watch(firestoreProvider).collection('reports')
    .where('status', isEqualTo: open ? 'open' : 'resolved').orderBy('createdAt', descending: true).limit(100)
    .snapshots().map((s) => byUrgency([for (final d in s.docs) Report.from(d.id, d.data())])), retry: (_, _) => null);

/// The photos behind a report. The security rules allow this only while the report is open.
final reportedShareProvider = FutureProvider.autoDispose.family<ReportedShare, String>((ref, shareId) async {
  final db = ref.watch(firestoreProvider);
  final share = await db.doc('shares/$shareId').get();
  final items = await db.collection('shares/$shareId/items').orderBy('order').get();
  final s = share.data()!;
  return ReportedShare(title: s['title'] as String?, note: s['note'] as String?, status: s['status'] as String, items: [
    for (final d in items.docs)
      ReportedItem(
        path: 'shares/${s['ownerId']}/$shareId/${d.id}', name: d['name'] as String, isVideo: d['kind'] == 'video',
        size: (d['size'] as num).toInt(), contentType: d['contentType'] as String? ?? 'application/octet-stream'),
  ]);
}, retry: (_, _) => null);

enum ReportAction {
  dismiss('dismiss'), removeContent('remove_content'), suspendUser('suspend_user');

  const ReportAction(this.wire);
  final String wire;
}

/// Takes the container, not a widget's ref: resolving removes the report's own panel while this runs.
Future<void> resolveReport(ProviderContainer c, Report r, ReportAction action, String? note) async {
  await c.read(callProvider)('adminResolveReport', {'reportId': r.id, 'action': action.wire, 'note': ?note});
  c.invalidate(overviewProvider);
  if (action == ReportAction.suspendUser) c.invalidate(userListProvider);
}

// ---- Audit log ----------------------------------------------------------

class AuditPage {
  const AuditPage(this.entries, this.last, {this.loadingMore = false});
  final List<AuditEntry> entries;

  /// Null when there is nothing older.
  final DocumentSnapshot<Map<String, dynamic>>? last;
  final bool loadingMore;
}

final auditProvider = AsyncNotifierProvider.autoDispose<AuditController, AuditPage>(AuditController.new, retry: (_, _) => null);

class AuditController extends AsyncNotifier<AuditPage> {
  static const _size = 40;
  @override
  Future<AuditPage> build() => _fetch(const [], null);

  Future<AuditPage> _fetch(List<AuditEntry> have, DocumentSnapshot<Map<String, dynamic>>? after) async {
    var q = ref.read(firestoreProvider).collection('auditLogs').orderBy('createdAt', descending: true).limit(_size);
    if (after != null) q = q.startAfterDocument(after);
    final s = await q.get();
    return AuditPage([
      ...have,
      for (final d in s.docs)
        AuditEntry(id: d.id, actorId: d['actorId'] as String, action: d['action'] as String, target: d['target'] as String,
            detail: deepMap(d['detail']), at: readTime(d['createdAt'])),
    ], s.docs.length == _size ? s.docs.last : null);
  }

  Future<void> loadMore() async {
    final now = state.value;
    if (now == null || now.last == null || now.loadingMore) return;
    state = AsyncData(AuditPage(now.entries, now.last, loadingMore: true));
    try {
      state = AsyncData(await _fetch(now.entries, now.last));
    } catch (_) {
      state = AsyncData(now);
      rethrow;
    }
  }
}
