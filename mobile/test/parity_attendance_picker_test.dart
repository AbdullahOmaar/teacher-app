import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/attendance/ui/attendance_picker_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/data/fake_schedule_repository.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';

/// منتقي حصة الحضور (`/attendance`) — مزامنة الويب: حصص اليوم بعد
/// التوليد، فراغ «لا توجد حصص في اليوم ده» مع زر حصة إضافية، فراغ
/// لا مجموعات، خطأ مصمم بإعادة محاولة، وانتقال لشاشة الحصة.
/// الساعة مثبّتة: السبت 2026-11-28 18:30 (سابقة الحتمية).
final _pinnedNow = DateTime(2026, 11, 28, 18, 30);

Group _group(String id, String name) => Group(
      id: id,
      teacherId: 't1',
      name: name,
      billingType: BillingType.monthlyFixed,
      price: 100,
      days: const [6],
      startTime: '16:00:00',
      durationMinutes: 90,
      createdAt: _pinnedNow,
      updatedAt: _pinnedNow,
    );

Session _session(
  String id,
  String groupId,
  String startTime, {
  SessionStatus status = SessionStatus.scheduled,
  DateTime? date,
}) =>
    Session(
      id: id,
      teacherId: 't1',
      groupId: groupId,
      sessionDate: date ?? DateTime(2026, 11, 28),
      startTime: startTime,
      durationMinutes: 90,
      kind: SessionKind.regular,
      status: status,
      createdAt: _pinnedNow,
      updatedAt: _pinnedNow,
    );

class _StubGroups implements GroupsRepository {
  _StubGroups(this.groups);
  final List<Group> groups;
  @override
  Future<List<Group>> list(String teacherId) async => groups;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _StubSchedule implements ScheduleRepository {
  _StubSchedule(this.byDate);
  final Map<String, List<Session>> byDate;
  final List<String> calls = [];
  bool failGenerate = false;

  @override
  Future<void> generateTeacherSessions(
    String teacherId, {
    List<String>? months,
  }) async {
    calls.add('generate');
    if (failGenerate) throw AppError.network();
  }

  @override
  Future<List<Session>> sessionsInRange(
    String teacherId,
    DateTime from,
    DateTime to,
  ) async {
    calls.add('read');
    return List.of(byDate[from.toIso8601String().substring(0, 10)] ?? []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

List<Override> _overrides({
  required GroupsRepository groups,
  required ScheduleRepository schedule,
}) =>
    [
      groupsRepositoryProvider.overrideWithValue(groups),
      scheduleRepositoryProvider.overrideWithValue(schedule),
      currentTeacherIdProvider.overrideWith((ref) async => 't1'),
      nowProvider.overrideWithValue(() => _pinnedNow),
    ];

Widget _harness(List<Override> overrides, {bool dark = false}) {
  return ProviderScope(
    overrides: overrides,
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
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: const AttendancePickerView(),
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
    FakeDatabase.nowFn = () => _pinnedNow;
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

  testWidgets('حصص اليوم بعد التوليد، مرتبة، والملغاة بشارتها', (tester) async {
    _phoneSize(tester);
    final schedule = _StubSchedule({
      '2026-11-28': [
        _session('s2', 'g2', '18:00:00', status: SessionStatus.cancelled),
        _session('s1', 'g1', '16:00:00'),
      ],
    });
    await tester.pumpWidget(_harness(_overrides(
      groups: _StubGroups([_group('g1', 'فيزياء'), _group('g2', 'رياضيات')]),
      schedule: schedule,
    ),),);
    await tester.pumpAndSettle();

    expect(find.text('الحضور'), findsOneWidget);
    expect(find.textContaining('28 نوفمبر 2026'), findsOneWidget);
    expect(find.text('فيزياء'), findsOneWidget);
    expect(find.text('رياضيات'), findsOneWidget);
    // التوليد قبل القراءة — سلسلة الويب حرفيًا.
    expect(schedule.calls, ['generate', 'read']);
    // الترتيب بوقت البدء: فيزياء 16:00 فوق رياضيات 18:00.
    expect(
      tester.getTopLeft(find.text('فيزياء')).dy,
      lessThan(tester.getTopLeft(find.text('رياضيات')).dy),
    );
  });

  testWidgets('يوم بلا حصص: فراغ مصمم + زر حصة إضافية', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(_overrides(
      groups: _StubGroups([_group('g1', 'فيزياء')]),
      schedule: _StubSchedule(const {}),
    ),),);
    await tester.pumpAndSettle();

    expect(find.text('لا توجد حصص في اليوم ده'), findsOneWidget);
    expect(find.text('إضافة حصة إضافية'), findsOneWidget);
  });

  testWidgets('لا مجموعات: فراغ المجموعات لا فراغ اليوم', (tester) async {
    _phoneSize(tester);
    final schedule = _StubSchedule(const {});
    await tester.pumpWidget(_harness(_overrides(
      groups: _StubGroups(const []),
      schedule: schedule,
    ),),);
    await tester.pumpAndSettle();

    expect(
      find.text('لا توجد مجموعات بعد — فلا حصص تُولّد'),
      findsOneWidget,
    );
    // بلا مجموعات لا نداء توليد.
    expect(schedule.calls, ['read']);
  });

  testWidgets('فشل التوليد: خطأ مصمم وإعادة المحاولة تنجح', (tester) async {
    _phoneSize(tester);
    final schedule = _StubSchedule({
      '2026-11-28': [_session('s1', 'g1', '16:00:00')],
    })
      ..failGenerate = true;
    await tester.pumpWidget(_harness(_overrides(
      groups: _StubGroups([_group('g1', 'فيزياء')]),
      schedule: schedule,
    ),),);
    await tester.pumpAndSettle();

    expect(find.text('فيزياء'), findsNothing);
    schedule.failGenerate = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('فيزياء'), findsOneWidget);
  });

  testWidgets('اختيار حصة ينتقل لشاشة حضورها', (tester) async {
    _phoneSize(tester);
    final router = GoRouter(
      initialLocation: '/attendance',
      routes: [
        GoRoute(
          path: '/attendance',
          builder: (context, state) => const AttendancePickerView(),
        ),
        GoRoute(
          path: '/attendance/:sessionId',
          builder: (context, state) => Scaffold(
            body: Text('حصة ${state.pathParameters['sessionId']}'),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(
          groups: _StubGroups([_group('g1', 'فيزياء')]),
          schedule: _StubSchedule({
            '2026-11-28': [_session('s1', 'g1', '16:00:00')],
          }),
        ),
        child: MaterialApp.router(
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
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('فيزياء'));
    await tester.pumpAndSettle();
    expect(find.text('حصة s1'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('ذهبية منتقي الحضور بحصص اليوم ($suffix)', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(_harness(
        _overrides(
          groups: FakeGroupsRepository(),
          schedule: FakeScheduleRepository(),
        ),
        dark: dark,
      ),);
      // تأخير الـFake ‏250ms لكل نداء: مجموعات ← توليد ← قراءة.
      await tester.pump(const Duration(milliseconds: 1200));
      await expectLater(
        find.byType(AttendancePickerView),
        matchesGoldenFile('goldens/attendance_picker_$suffix.png'),
      );
    });
  }

  testWidgets('ذهبية منتقي الحضور يوم فارغ (light)', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(_overrides(
      groups: _StubGroups([_group('g1', 'فيزياء 3 ثانوي — السبت')]),
      schedule: _StubSchedule(const {}),
    ),),);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AttendancePickerView),
      matchesGoldenFile('goldens/attendance_picker_empty_light.png'),
    );
  });
}
