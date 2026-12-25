import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tessera/core/firebase/firebase_providers.dart';
import 'package:tessera/features/admin/admin_app.dart';
import 'package:tessera/features/admin/admin_models.dart';
import 'package:tessera/features/admin/admin_providers.dart';
import 'package:tessera/features/admin/admin_shell.dart';
import 'package:tessera/features/admin/day_chart.dart';

Map<String, dynamic> user(String id, {String status = 'active', String? role}) => {
  'uid': id, 'username': id, 'displayName': 'Person $id', 'email': '$id@example.com', 'status': status, 'role': role,
  'usedBytes': 1024, 'quotaBytes': 5 * 1024 * 1024 * 1024, 'mediaCount': 3, 'createdAt': 1.7e12, 'lastActiveAt': null,
};

const overview = {'users': 1204, 'suspended': 2, 'activeDay': 10, 'activeWeek': 40, 'activeMonth': 90, 'backupEnabled': 5, 'backupBytes': 1048576,
  'backupItems': 7, 'shares': 31, 'sharedBytes': 2048, 'pendingShares': 1, 'openReports': 0, 'days': <Object>[]};

class FakeBackend {
  final calls = <(String, Map<String, dynamic>)>[];
  final pages = <int?, Map<String, dynamic>>{
    null: {'users': [user('ana'), user('ben', role: 'admin')], 'cursor': 5},
    5: {'users': [user('ben', role: 'admin'), user('cat')], 'cursor': null},
  };
  Object? failWith;

  Future<Map<String, dynamic>> call(String name, [Map<String, dynamic> data = const {}]) async {
    calls.add((name, data));
    if (failWith != null) throw failWith!;
    return deepMap(switch (name) { 'adminOverview' => overview, 'adminListUsers' => pages[data['cursor']], _ => {'ok': true} });
  }

  List<Map<String, dynamic>> sent(String name) => [for (final c in calls) if (c.$1 == name) c.$2];
}

void main() {
  late FakeBackend backend;
  setUp(() => backend = FakeBackend());

  var reports = const <Report>[];
  Future<void> open(WidgetTester t, StaffState state, {Size size = const Size(1400, 1000)}) async {
    t.view..physicalSize = size..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(overrides: [
      cloudEnabledProvider.overrideWithValue(true),
      callProvider.overrideWithValue(backend.call),
      staffProvider.overrideWith((_) => Stream.value(state)),
      reportsProvider.overrideWith((_, open) => Stream.value([for (final r in reports) if (r.open == open) r])),
      personProvider.overrideWith((_, _) => null),
      reportedShareProvider.overrideWith((_, _) => const ReportedShare(title: null, note: null, status: 'accepted', items: [])),
    ], child: const AdminApp()));
    await t.pumpAndSettle();
  }

  const admin = Staff(uid: 'boss', email: 'boss@example.com', role: StaffRole.admin);
  const moderator = Staff(uid: 'mod', email: 'mod@example.com', role: StaffRole.moderator);

  group('overview data', () {
    test('quiet days become zeros, in order, ending today in UTC', () {
      final days = fillDays([{'day': '2026-03-01', 'signups': 4}, {'day': '2026-02-27', 'shares': 2, 'bytesUploaded': 900}, {'day': '2025-01-01', 'signups': 99}],
          now: DateTime.utc(2026, 3, 1, 0, 5), length: 4);
      expect([for (final d in days) d.day.toIso8601String().substring(0, 10)], ['2026-02-26', '2026-02-27', '2026-02-28', '2026-03-01']);
      expect([for (final d in days) d.signups], [0, 0, 0, 4]);
      expect([for (final d in days) d.bytesUploaded], [0, 900, 0, 0]);
      expect(fillDays(const [], now: DateTime(2026)).length, 30);
    });

    test('the axis always clears the tallest bar with a round number', () {
      expect(niceMax(0), 4);
      expect(niceMax(3), 4);
      expect(niceMax(17), 20);
      expect(niceMax(240), 400);
      expect(niceMax(1000), 1000);
      expect(niceMax(3 * 1024 * 1024, bytes: true), 4 * 1024 * 1024);
      for (var v = 1; v < 5000; v += 7) {
        expect(niceMax(v), greaterThanOrEqualTo(v));
      }
    });
  });

  test('only a known role claim makes someone staff', () {
    StaffState s(Map<String, dynamic>? c) => StaffState.from(uid: 'u', email: 'e', claims: c);
    expect(s(null), isA<NotStaff>());
    expect(s({'role': 'owner'}), isA<NotStaff>());
    expect(s({'admin': true}), isA<NotStaff>());
    expect((s({'role': 'moderator'}) as Staff).isAdmin, isFalse);
    expect((s({'role': 'admin'}) as Staff).isAdmin, isTrue);
  });

  testWidgets('someone without a role sees no console and nothing is requested', (t) async {
    await open(t, const NotStaff('eve@example.com'));
    expect(find.text("You don't have access"), findsOneWidget);
    expect(find.textContaining('eve@example.com'), findsOneWidget);
    expect(find.byType(AdminShell), findsNothing);
    expect(backend.calls, isEmpty);
  });

  testWidgets('says so when no Firebase project is connected', (t) async {
    await t.pumpWidget(const ProviderScope(child: AdminApp()));
    expect(find.text('No Firebase project connected'), findsOneWidget);
  });

  testWidgets('overview shows totals and charts; arrow keys read a day', (t) async {
    await open(t, admin);
    expect(find.text('1,204'), findsOneWidget);
    expect(find.byType(DayChart), findsNWidgets(3));
    Focus.of(t.element(find.descendant(of: find.byType(DayChart).first, matching: find.byType(MouseRegion)).first)).requestFocus();
    await t.pumpAndSettle();
    expect(find.text('0'), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    await t.tap(find.text('Show table'));
    await t.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
  });

  testWidgets('a refused request is explained, and can be retried', (t) async {
    backend.failWith = FirebaseFunctionsException(code: 'permission-denied', message: "You don't have access to this.");
    await open(t, admin);
    expect(find.text("You don't have access to this."), findsOneWidget);
    backend.failWith = null;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('1,204'), findsOneWidget);
  });

  Future<void> openUser(WidgetTester t, StaffState me, String name) async {
    await open(t, me);
    await t.tap(find.text('Users').first);
    await t.pumpAndSettle();
    await t.tap(find.text(name));
    await t.pumpAndSettle();
  }

  testWidgets('paging adds people without repeating anyone', (t) async {
    await open(t, admin);
    await t.tap(find.text('Users').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Show more'));
    await t.pumpAndSettle();
    expect(find.text('Person ben'), findsOneWidget);
    expect(find.text('Person cat'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('suspending needs a reason and updates the person in place', (t) async {
    await openUser(t, moderator, 'Person ana');
    expect(find.text('Delete account'), findsNothing); // Admins only.
    expect(find.text('Change role'), findsNothing);
    await t.tap(find.text('Suspend account'));
    await t.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Suspend');
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await t.enterText(find.byType(TextField).last, 'Spam');
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(backend.sent('adminSetUserStatus').single, {'uid': 'ana', 'status': 'suspended', 'note': 'Spam'});
    expect(find.text('Restore account'), findsOneWidget);
  });

  testWidgets("moderators can't act on staff", (t) async {
    await openUser(t, moderator, 'Person ben');
    expect(find.text('Only an admin can change another staff member.'), findsOneWidget);
    expect(find.text('Suspend account'), findsNothing);
  });

  testWidgets('deleting needs the exact username, and cancelling sends nothing', (t) async {
    await openUser(t, admin, 'Person ana');
    Future<void> start() async {
      await t.ensureVisible(find.text('Delete account'));
      await t.tap(find.text('Delete account'));
      await t.pumpAndSettle();
    }

    await start();
    final button = find.widgetWithText(FilledButton, 'Delete account');
    await t.enterText(find.byType(TextField).last, 'an');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(backend.sent('adminDeleteUser'), isEmpty);
    await start();
    await t.enterText(find.byType(TextField).last, 'ana');
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(backend.sent('adminDeleteUser').single, {'uid': 'ana'});
    expect(find.text('Person ben'), findsOneWidget);
    expect(find.widgetWithText(ListCard, 'Person ana'), findsNothing);
  });

  testWidgets('child safety reports come first and need the legal step confirmed before content is deleted', (t) async {
    Report report(String id, String reason) => Report(id: id, targetType: 'share', targetId: 's$id', reportedUid: 'x', reporterId: 'y', reason: reason, open: true);
    expect([for (final r in byUrgency([report('1', 'spam'), report('2', 'minor_safety'), report('3', 'other')])) r.id], ['2', '1', '3']);
    reports = [report('2', 'minor_safety')];
    addTearDown(() => reports = const []);
    await open(t, moderator);
    await t.tap(find.text('Reports').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Child safety'));
    await t.pumpAndSettle();
    expect(find.text('Report to the authorities first'), findsOneWidget);
    await t.tap(find.text('Remove content'));
    await t.pumpAndSettle();
    final button = find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await t.enterText(find.byType(TextField).last, 'REPORTED');
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(backend.sent('adminResolveReport').single, {'reportId': '2', 'action': 'remove_content'});
  });

  testWidgets('fits a phone', (t) async {
    await openUser(t, admin, 'Person ana');
    await open(t, admin, size: const Size(360, 740));
    expect(t.takeException(), isNull);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
