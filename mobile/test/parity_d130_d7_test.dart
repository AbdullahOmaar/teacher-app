import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/group_members_view.dart';
import 'package:mister/features/groups/ui/groups_list_view.dart';
import 'package:mister/features/notifications/data/notifications_repository.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';
import 'package:mister/features/notifications/ui/notifications_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// انحدار مزامنة الويب D130 + D7:
/// - D130: عنوان التنبيهات يعدّ غير الصامت فقط، وصامت فقط =
///   «مفيش تنبيهات عاجلة» (مرآة urgentCount/summaryQuiet في الويب).
/// - D7: عدّاد المجموعات والسعة للنشطين فقط («طالب نشط») —
///   الموقوف لا يشغل كرسيًا، وعنوان القائمة يبقى بكل التسجيلات.

class _StubNotifications implements NotificationsRepository {
  _StubNotifications(this.items);
  final List<AlertItem> items;

  @override
  Future<List<AlertItem>> alerts(String teacherId) async => items;
}

Group _group({required String id, int? capacity}) => Group(
      id: id,
      teacherId: 't1',
      name: 'مجموعة $id',
      billingType: BillingType.monthlyFixed,
      price: 300,
      days: const [0, 2],
      startTime: '16:00:00',
      durationMinutes: 60,
      capacity: capacity,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

GroupMember _member(String id, {bool paused = false}) => GroupMember(
      enrollmentId: 'e-$id',
      studentId: id,
      groupId: 'g1',
      studentName: 'طالب $id',
      studentCode: 'T-$id',
      studentPaused: paused,
      createdAt: DateTime(2026, 11, 1),
    );

class _StubGroups implements GroupsRepository {
  @override
  Future<List<Group>> list(String teacherId) async =>
      [_group(id: 'g1', capacity: 10), _group(id: 'g2')];

  @override
  Future<Map<String, int>> activeEnrollmentCounts(String teacherId) async =>
      // g1: نشطان + موقوف في البيانات الخام — العدّاد النشط 2.
      countActiveByGroup(const [
        (groupId: 'g1', studentPaused: false),
        (groupId: 'g1', studentPaused: false),
        (groupId: 'g1', studentPaused: true),
        (groupId: 'g2', studentPaused: false),
        (groupId: 'g2', studentPaused: false),
        (groupId: 'g2', studentPaused: true),
      ]);

  @override
  Future<Group?> get(String teacherId, String groupId) async =>
      _group(id: groupId, capacity: 10);

  @override
  Future<List<GroupMember>> listMembers(
    String teacherId,
    String groupId,
  ) async =>
      [_member('1'), _member('2'), _member('3', paused: true)];

  @override
  Future<List<GroupWaitlist>> listWaitlist(
    String teacherId,
    String groupId,
  ) async =>
      const [];

  @override
  Future<Group> create(String teacherId, GroupInput input) =>
      throw UnimplementedError();

  @override
  Future<Group> update(String teacherId, String groupId, GroupInput input) =>
      throw UnimplementedError();

  @override
  Future<void> archive(String teacherId, String groupId) =>
      throw UnimplementedError();

  @override
  Future<GroupWaitlist> addWaitlistEntry(
    String teacherId,
    String groupId,
    WaitlistInput input,
  ) =>
      throw UnimplementedError();
}

Widget _harness(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: [
      currentTeacherIdProvider.overrideWith((ref) async => 't1'),
      ...overrides,
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() async {
    // نفس بلوك FontLoader في screenshots_test.dart — بدونه الذهبيات tofu.
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  group('D7 — countActiveByGroup النقية', () {
    test('تستثني الموقوفين ومجموعة بلا نشطين لا تظهر', () {
      final counts = countActiveByGroup(const [
        (groupId: 'a', studentPaused: false),
        (groupId: 'a', studentPaused: true),
        (groupId: 'a', studentPaused: false),
        (groupId: 'b', studentPaused: true),
      ]);
      expect(counts, {'a': 2});
    });
  });

  group('D130 — عنوان التنبيهات', () {
    testWidgets('صامت فقط: «مفيش تنبيهات عاجلة» والعنصر ظاهر في قسمه',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(const NotificationsView(), [
          notificationsRepositoryProvider.overrideWithValue(
            _StubNotifications(const [
              AlertItem(
                kind: AlertKind.backup,
                text: 'عدّى وقت على آخر نسخة احتياطية',
                to: '/backup',
                silent: true,
              ),
            ]),
          ),
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('مفيش تنبيهات عاجلة'), findsOneWidget);
      expect(find.textContaining('عندك'), findsNothing);
      expect(find.text('عدّى وقت على آخر نسخة احتياطية'), findsOneWidget);
      await expectLater(
        find.byType(NotificationsView),
        matchesGoldenFile('goldens/parity_d130_notifications_quiet_light.png'),
      );
    });

    testWidgets('مختلط: العنوان يعدّ غير الصامت فقط', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(const NotificationsView(), [
          notificationsRepositoryProvider.overrideWithValue(
            _StubNotifications(const [
              AlertItem(
                kind: AlertKind.absence,
                text: 'طالب غاب حصتين',
                to: '/students/1',
              ),
              AlertItem(
                kind: AlertKind.fin,
                text: 'طالب عليه متأخرات',
                to: '/invoices',
              ),
              AlertItem(
                kind: AlertKind.backup,
                text: 'عدّى وقت على آخر نسخة احتياطية',
                to: '/backup',
                silent: true,
              ),
            ]),
          ),
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('عندك 2 تنبيه'), findsOneWidget);
      expect(find.text('مفيش تنبيهات عاجلة'), findsNothing);
    });
  });

  group('D7 — عدّاد النشطين في القائمة والتفاصيل', () {
    testWidgets('بطاقتا القائمة: «طالب نشط» بعدّ النشطين فقط',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(const GroupsListView(), [
          groupsRepositoryProvider.overrideWithValue(_StubGroups()),
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('2/10 طالب نشط'), findsOneWidget);
      expect(find.textContaining('2 طالب نشط'), findsOneWidget);
      expect(find.textContaining('طالب مسجل'), findsNothing);
    });

    testWidgets('التفاصيل: السعة بالنشطين وعنوان القائمة بكل التسجيلات',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(const GroupMembersView(groupId: 'g1'), [
          groupsRepositoryProvider.overrideWithValue(_StubGroups()),
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('السعة: 2/10 طالب نشط'), findsOneWidget);
      expect(find.textContaining('الطلاب المسجلون (3)'), findsOneWidget);
      await expectLater(
        find.byType(GroupMembersView),
        matchesGoldenFile('goldens/parity_d7_group_members_light.png'),
      );
    });
  });
}
