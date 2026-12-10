import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/schedule/data/fake_schedule_repository.dart';
import 'package:mister/features/schedule/data/schedule_repository_impl.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';
import 'package:mister/features/schedule/ui/holiday_sheet.dart';
import 'package:mister/features/schedule/ui/schedule_view.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';
import 'package:mister/features/schedule/ui/session_detail_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مزامنة إجراءات الجدول اليومية مع الويب (2026-12-10): نقل/استرجاع
/// الحصص، إدارة الإجازات، عرضا اليوم والشهر، نصوص الفراغ والملحوظات.
/// الساعة مثبّتة سبت 2026-11-28 18:30 كسابقة اللقطات الذهبية.
void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30); // سبت
  final today = DateTime(2026, 11, 28);

  Session session({
    SessionKind kind = SessionKind.regular,
    DateTime? date,
    String startTime = '16:00:00',
    SessionStatus status = SessionStatus.scheduled,
  }) =>
      Session(
        id: 's1',
        teacherId: 't1',
        groupId: 'g1',
        sessionDate: date ?? DateTime(2026, 11, 30),
        startTime: startTime,
        durationMinutes: 90,
        kind: kind,
        status: status,
        createdAt: today,
        updatedAt: today,
      );

  group('قواعد النقل (مرآة SessionDetailSheet)', () {
    test('النقل لماضٍ مرفوض أولًا ولو نفس الموعد', () {
      expect(
        validateMove(
          session: session(date: DateTime(2026, 11, 27)),
          newDate: DateTime(2026, 11, 27),
          newTime: '16:00',
          today: today,
        ),
        MoveValidationError.pastDate,
      );
    });

    test('منتظمة لنفس التاريخ مرفوضة ولو بميعاد مختلف', () {
      expect(
        validateMove(
          session: session(),
          newDate: DateTime(2026, 11, 30),
          newTime: '18:00',
          today: today,
        ),
        MoveValidationError.sameDate,
      );
    });

    test('إضافية لنفس الموعد تمامًا مرفوضة، ولميعاد آخر مقبولة', () {
      expect(
        validateMove(
          session: session(kind: SessionKind.extra),
          newDate: DateTime(2026, 11, 30),
          newTime: '16:00',
          today: today,
        ),
        MoveValidationError.sameSlot,
      );
      expect(
        validateMove(
          session: session(kind: SessionKind.extra),
          newDate: DateTime(2026, 11, 30),
          newTime: '18:00',
          today: today,
        ),
        isNull,
      );
    });

    test('منتظمة لتاريخ مستقبلي مختلف مقبولة، ولليوم مقبولة', () {
      expect(
        validateMove(
          session: session(),
          newDate: DateTime(2026, 12, 1),
          newTime: '16:00',
          today: today,
        ),
        isNull,
      );
      expect(
        validateMove(
          session: session(date: DateTime(2026, 11, 29)),
          newDate: today,
          newTime: '16:00',
          today: today,
        ),
        isNull,
      );
    });
  });

  group('قواعد الإجازات والشبكات', () {
    test('نطاق الإجازة: نهاية قبل بداية / أكبر من 62 يومًا', () {
      expect(
        validateHolidayRange(DateTime(2026, 12, 5), DateTime(2026, 12, 1)),
        HolidayValidationError.endBeforeStart,
      );
      expect(
        validateHolidayRange(DateTime(2026, 12, 1), DateTime(2027, 2, 5)),
        HolidayValidationError.tooLong,
      );
      expect(
        validateHolidayRange(DateTime(2026, 12, 1), DateTime(2026, 12, 1)),
        isNull,
      );
      expect(datesBetween(DateTime(2026, 12, 1), DateTime(2026, 12, 3)),
          hasLength(3),);
    });

    test('شبكة شهر نوفمبر 2026: أحد 1 نوفمبر – سبت 5 ديسمبر', () {
      final grid = monthGridRange(DateTime(2026, 11));
      expect(grid.from, DateTime(2026, 11, 1));
      expect(grid.to, DateTime(2026, 12, 5));
      expect(datesBetween(grid.from, grid.to), hasLength(35));
    });

    test('فاصل الآن قبل أول حصة لم تنتهِ، و-1 بعد انتهاء الكل', () {
      final sessions = [
        session(startTime: '13:00:00'),
        session(startTime: '16:00:00'),
        session(startTime: '20:00:00'),
      ];
      expect(nowDividerIndex(sessions, 18 * 60 + 30), 2);
      expect(nowDividerIndex(sessions, 12 * 60), 0);
      expect(nowDividerIndex(sessions, 22 * 60), -1);
    });

    test('الإجازات القريبة من قبل 30 يومًا فصاعدًا مرتبة', () {
      Holiday h(String id, DateTime d) => Holiday(
            id: id,
            teacherId: 't1',
            holidayDate: d,
            createdAt: today,
          );
      final list = upcomingHolidays(
        [
          h('old', DateTime(2026, 10, 1)),
          h('b', DateTime(2026, 12, 10)),
          h('a', DateTime(2026, 11, 20)),
        ],
        today,
      );
      expect(list.map((e) => e.id), ['a', 'b']);
    });
  });

  group('الريبو الوهمي — سلوك الويب', () {
    late FakeDatabase db;
    late FakeScheduleRepository repo;

    setUp(() {
      FakeDatabase.nowFn = () => pinnedNow;
      db = FakeDatabase.instance;
      // تصفير حالة الجدول القابلة للتعديل بين الاختبارات (المثيل وحيد).
      db.extraSessions.clear();
      db.cancelledSessionIds.clear();
      db.holidays.removeWhere((h) => h.id != 'h1');
      repo = FakeScheduleRepository(db);
    });

    test('نقل منتظمة: نسخة moved تشير للأصل والأصل ملغاة', () async {
      // g1 أيامها سبت/اثنين 16:00 — حصة الاثنين 30 نوفمبر.
      final monday = DateTime(2026, 11, 30);
      final original = (await repo.sessionsInRange('t', monday, monday))
          .firstWhere((s) => s.groupId == 'g1');
      await repo.moveSession('t', original, DateTime(2026, 12, 2), '18:00');
      final movedDay = await repo.sessionsInRange(
          't', DateTime(2026, 12, 2), DateTime(2026, 12, 2),);
      final moved =
          movedDay.firstWhere((s) => s.kind == SessionKind.moved);
      expect(moved.originSessionId, original.id);
      expect(moved.startTime, '18:00:00');
      expect(moved.status, SessionStatus.scheduled);
      final originDay = await repo.sessionsInRange('t', monday, monday);
      expect(
        originDay.firstWhere((s) => s.id == original.id).status,
        SessionStatus.cancelled,
      );
    });

    test('النقل لماضٍ يرمي خطأ التحقق المترجم', () async {
      await expectLater(
        repo.moveSession('t', session(), DateTime(2026, 11, 27), '16:00'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'schedule_move_past_date_error',
          ),
        ),
      );
    });

    test('استرجاع ملغاة يعيدها مجدولة', () async {
      final monday = DateTime(2026, 11, 30);
      final original = (await repo.sessionsInRange('t', monday, monday))
          .firstWhere((s) => s.groupId == 'g1');
      await repo.setSessionStatus(
          't', original.id, SessionStatus.cancelled,);
      await repo.setSessionStatus(
          't', original.id, SessionStatus.scheduled,);
      final after = await repo.sessionsInRange('t', monday, monday);
      expect(after.firstWhere((s) => s.id == original.id).status,
          SessionStatus.scheduled,);
    });

    test('إضافة إجازة تُلغي حصص اليوم وحذفها يسترجعها', () async {
      final monday = DateTime(2026, 11, 30);
      await repo.addHolidayDates('t', [monday], 'عيد');
      var sessions = await repo.sessionsInRange('t', monday, monday);
      expect(sessions, isNotEmpty);
      expect(
        sessions.every((s) => s.status == SessionStatus.cancelled),
        isTrue,
      );
      final holiday = (await repo.holidays('t'))
          .firstWhere((h) => dateOnly(h.holidayDate) == monday);
      await repo.deleteHoliday('t', holiday);
      sessions = await repo.sessionsInRange('t', monday, monday);
      expect(
        sessions.every((s) => s.status == SessionStatus.scheduled),
        isTrue,
      );
    });

    test('حصة إضافية في يوم إجازة تُنشأ ملغاة', () async {
      final holidayDay = db.holidays.first.holidayDate;
      final created = await repo.createExtraSession(
        't',
        ExtraSessionInput(
          groupId: 'g1',
          sessionDate: holidayDay,
          startTime: '15:00',
          durationMinutes: 60,
        ),
      );
      expect(created.status, SessionStatus.cancelled);
    });
  });

  group('تنفيذ الريبو — نداءات الخدمة', () {
    late _RecordingService service;
    late ScheduleRepositoryImpl repo;

    setUp(() {
      service = _RecordingService();
      repo = ScheduleRepositoryImpl(service);
    });

    test('نقل منتظمة ليوم إجازة: نسخة ملغاة ثم إلغاء الأصل', () async {
      service.holidayRows = [
        {'id': 'h1'},
      ];
      await repo.moveSession(
        't1',
        session(),
        DateTime.now().add(const Duration(days: 3)),
        '18:00',
      );
      final insert = service.calls.firstWhere((c) => c.startsWith('insert'));
      expect(insert, contains('kind=moved'));
      expect(insert, contains('status=cancelled'));
      expect(insert, contains('origin_session_id=s1'));
      expect(
        service.calls.last,
        contains('update sessions status=cancelled'),
      );
    });

    test('نقل إضافية يعدّل صفّها ولا يبدّل حالتها', () async {
      await repo.moveSession(
        't1',
        session(kind: SessionKind.extra),
        DateTime.now().add(const Duration(days: 3)),
        '18:00',
      );
      expect(service.calls, hasLength(1));
      expect(service.calls.single, startsWith('update sessions'));
      expect(service.calls.single, isNot(contains('status=')));
    });

    test('إضافة إجازة تتجاهل الموجود وتُلغي المجدولة فقط', () async {
      service.existingHolidayDates = ['2026-12-01'];
      service.sessionRows = [
        {'id': 'a', 'status': 'scheduled'},
        {'id': 'b', 'status': 'cancelled'},
      ];
      await repo.addHolidayDates(
        't1',
        [DateTime(2026, 12, 1), DateTime(2026, 12, 2)],
        '  عيد  ',
      );
      final inserts =
          service.calls.where((c) => c.startsWith('insert holidays'));
      expect(inserts, hasLength(1));
      expect(inserts.single, contains('holiday_date=2026-12-02'));
      expect(inserts.single, contains('name=عيد'));
      final updates =
          service.calls.where((c) => c.startsWith('update sessions'));
      expect(updates, hasLength(1));
      expect(updates.single, contains('id: a'));
    });

    test('حذف إجازة يسترجع الملغاة في يومها', () async {
      service.sessionRows = [
        {'id': 'a', 'status': 'cancelled'},
        {'id': 'b', 'status': 'scheduled'},
      ];
      await repo.deleteHoliday(
        't1',
        Holiday(
          id: 'h9',
          teacherId: 't1',
          holidayDate: DateTime(2026, 12, 1),
          createdAt: today,
        ),
      );
      expect(service.calls.first, startsWith('delete holidays'));
      final updates =
          service.calls.where((c) => c.startsWith('update sessions'));
      expect(updates, hasLength(1));
      expect(updates.single, contains('status=scheduled'));
      expect(updates.single, contains('id: a'));
    });
  });

  group('الواجهة 375px', () {
    setUpAll(() async {
      FakeDatabase.nowFn = () => pinnedNow;
      TestWidgetsFlutterBinding.ensureInitialized();
      final loader = FontLoader('IBM Plex Sans Arabic');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(
          rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
        );
      }
      await loader.load();
      final iconsLoader = FontLoader('MaterialIcons');
      iconsLoader
          .addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await iconsLoader.load();
    });

    Widget harness(Widget child, {bool dark = false}) {
      return ProviderScope(
        overrides: [
          groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
          scheduleRepositoryProvider
              .overrideWithValue(FakeScheduleRepository()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
          nowProvider.overrideWithValue(() => pinnedNow),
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
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: Scaffold(body: child),
        ),
      );
    }

    void phoneSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('العرض الأسبوعي: متاح بالكامل في الأيام الفاضية',
        (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(harness(const ScheduleView()));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();
      expect(find.text('الجدول اليومي'), findsOneWidget);
      expect(find.text('الجدول الأسبوعي'), findsOneWidget);
      expect(find.text('التقويم الشهري'), findsOneWidget);
      expect(find.text('متاح بالكامل'), findsWidgets);
    });

    testWidgets('لقطة العرض اليومي', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(harness(const ScheduleView()));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.tap(find.text('الجدول اليومي'));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();
      await expectLater(
        find.byType(ScheduleView),
        matchesGoldenFile('goldens/parity_schedule_day_light.png'),
      );
    });

    testWidgets('لقطة العرض الشهري', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(harness(const ScheduleView()));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.tap(find.text('التقويم الشهري'));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();
      await expectLater(
        find.byType(ScheduleView),
        matchesGoldenFile('goldens/parity_schedule_month_light.png'),
      );
    });

    testWidgets('لقطة ورقة تفاصيل حصة مع نموذج النقل', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showSessionDetailSheet(
                  context,
                  session: session(date: DateTime(2026, 11, 30)),
                  groupName: 'فيزياء 3 ثانوي — السبت',
                  room: 'قاعة 2',
                  originLabel: null,
                  isHoliday: false,
                  onOpenAttendance: () {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('نقل الحصة لموعد تاني'));
      await tester.pumpAndSettle();
      expect(find.text('تأكيد النقل'), findsOneWidget);
      await expectLater(
        find.byType(SessionDetailSheet),
        matchesGoldenFile('goldens/parity_session_detail_light.png'),
      );
    });

    testWidgets('لقطة ورقة إضافة إجازة', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showHolidaySheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('حفظ الإجازة'), findsOneWidget);
      await expectLater(
        find.byType(AppSheetScaffold),
        matchesGoldenFile('goldens/parity_holiday_sheet_light.png'),
      );
    });

    test('تبديل النمط من الفيوموديل يحمّل نطاق الشهر', () async {
      final container = ProviderContainer(
        overrides: [
          groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
          scheduleRepositoryProvider
              .overrideWithValue(FakeScheduleRepository()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
          nowProvider.overrideWithValue(() => pinnedNow),
        ],
      );
      addTearDown(container.dispose);
      final vm = container.read(scheduleViewModelProvider.notifier);
      await vm.load();
      await vm.setView(ScheduleViewMode.month);
      final state = container.read(scheduleViewModelProvider);
      expect(state, isA<UiData<ScheduleData>>());
      final data = (state as UiData<ScheduleData>).value;
      expect(data.view, ScheduleViewMode.month);
      expect(data.monthCursor, DateTime(2026, 11));
      expect(data.selectedDay, today);
    });
  });
}

/// خدمة تسجيل نداءات لاختبار تنفيذ الريبو بلا شبكة.
class _RecordingService implements SupabaseService {
  final List<String> calls = [];
  List<Map<String, dynamic>> holidayRows = [];
  List<String> existingHolidayDates = [];
  List<Map<String, dynamic>> sessionRows = [];

  String _fmt(String op, String table, Map<String, dynamic> values) {
    final parts = values.entries.map((e) => '${e.key}=${e.value}').join(' ');
    return '$op $table $parts';
  }

  @override
  String? get currentUserId => 't1';

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async {
    calls.add(_fmt('select', table, filters));
    if (table == 'holidays') return holidayRows;
    return sessionRows;
  }

  @override
  Future<List<Map<String, dynamic>>> selectIn(
    String table, {
    required String columns,
    required Map<String, Object> filters,
    required String inColumn,
    required List<Object> inValues,
  }) async {
    calls.add('selectIn $table $inColumn=$inValues');
    if (table == 'holidays') {
      return [
        for (final d in existingHolidayDates) {'holiday_date': d},
      ];
    }
    return sessionRows;
  }

  @override
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> values,
  ) async {
    calls.add(_fmt('insert', table, values));
    return {'id': 'new-id', ...values};
  }

  @override
  Future<Map<String, dynamic>> updateRow(
    String table,
    Map<String, dynamic> values, {
    required Map<String, Object> filters,
  }) async {
    calls.add('${_fmt('update', table, values)} filters=$filters');
    return values;
  }

  @override
  Future<void> deleteRow(
    String table, {
    required Map<String, Object> filters,
  }) async {
    calls.add('delete $table filters=$filters');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
