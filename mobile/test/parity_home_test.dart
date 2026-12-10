import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/atrisk/data/fake_at_risk_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/domain/home_calc.dart';
import 'package:mister/features/home/ui/home_view.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'assistant_test_fakes.dart';

/// مزامنة الرئيسية مع الويب (2026-12-10): حسابات نقية مرآة
/// `home/api.ts` + ويدجت مالك/مساعد + شيبات حصص اليوم + ذهبية
/// 375px. الساعة مثبّتة السبت 2026-11-28 18:30 كسابقة اللقطات.
final _pinnedNow = DateTime(2026, 11, 28, 18, 30);

class _StubHomeRepository implements HomeRepository {
  _StubHomeRepository(this.snapshot);

  final HomeSnapshot snapshot;
  HomeProgress? progressOnRetry;

  @override
  Future<HomeSnapshot> load(
    String teacherId, {
    required bool isOwner,
    required bool includeChannels,
    required DateTime now,
  }) async =>
      snapshot;

  @override
  Future<HomeProgress> loadProgress(
    String teacherId, {
    required List<String> sessionIds,
    required List<String> groupIds,
  }) async =>
      progressOnRetry ?? snapshot.progress!;
}

Session _session({
  required String id,
  required String groupId,
  required DateTime date,
  String startTime = '16:00:00',
  int durationMinutes = 90,
  SessionKind kind = SessionKind.regular,
  SessionStatus status = SessionStatus.scheduled,
}) =>
    Session(
      id: id,
      teacherId: 'fake-teacher',
      groupId: groupId,
      sessionDate: date,
      startTime: startTime,
      durationMinutes: durationMinutes,
      kind: kind,
      status: status,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

Group _group(String id, String name) => Group(
      id: id,
      teacherId: 'fake-teacher',
      name: name,
      billingType: BillingType.monthlyFixed,
      price: 400,
      days: const [6],
      startTime: '16:00:00',
      durationMinutes: 90,
      room: 'قاعة 2',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

HomeSnapshot _snapshot({
  bool owner = true,
  bool progressError = false,
  HomeProgress? progress,
  List<HomeSession>? sessions,
}) {
  final today = DateTime(2026, 11, 28);
  return HomeSnapshot(
    activeStudentsCount: 42,
    monthAttendance: const HomeAttendance(marked: 40, attended: 35),
    anyAttendanceCount: 0,
    deltas: HomeDeltas(
      attPrev: const HomeAttendance(marked: 40, attended: 32),
      joinsCur: 5,
      joinsPrev: 2,
      collectedPrev: owner ? 8000 : null,
    ),
    collectedMonth: owner ? 12100 : null,
    collectedToday: owner ? 600 : null,
    invoiceBalances: owner
        ? const [
            HomeInvoiceBalance(
              periodMonth: '2026-11-01',
              total: 16000,
              balance: 3900,
            ),
            HomeInvoiceBalance(
              periodMonth: '2026-10-01',
              total: 400,
              balance: 400,
            ),
            HomeInvoiceBalance(
              periodMonth: '2026-11-01',
              total: 400,
              balance: 0,
            ),
          ]
        : const [],
    sessions: sessions ??
        [
          HomeSession(
            session: _session(id: 's-today', groupId: 'g1', date: today),
            groupName: 'فيزياء',
            groupRoom: 'قاعة 2',
          ),
          HomeSession(
            session: _session(
              id: 's-tomorrow',
              groupId: 'g2',
              date: today.add(const Duration(days: 1)),
              startTime: '18:00:00',
            ),
            groupName: 'رياضيات',
            groupRoom: null,
          ),
        ],
    groups: [_group('g1', 'فيزياء')],
    progress: progressError
        ? null
        : progress ??
            const HomeProgress(
              activeCountsByGroup: {'g1': 6, 'g2': 4},
              markedBySession: {'s-today': 4},
            ),
    progressError: progressError,
    channels: owner
        ? const TeacherChannels(
            whatsappAvailable: true,
            assistantKeyAvailable: true,
            whatsappConfigured: false,
            assistantKeySet: false,
          )
        : null,
  );
}

Widget _harness(_StubHomeRepository repo, {bool owner = true}) {
  return ProviderScope(
    overrides: [
      homeRepositoryProvider.overrideWithValue(repo),
      atRiskRepositoryProvider.overrideWithValue(FakeAtRiskRepository()),
      currentTeacherIdProvider.overrideWith((ref) async => 'fake-teacher'),
      nowProvider.overrideWithValue(() => _pinnedNow),
      teacherRepositoryProvider.overrideWithValue(
        FakeTeacherRepository(ownerUserId: owner ? 'owner-uid' : 'other-uid'),
      ),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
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
      home: const Scaffold(body: HomeView()),
    ),
  );
}

Future<void> _pumpHome(
  WidgetTester tester,
  _StubHomeRepository repo, {
  bool owner = true,
  double height = 2400,
}) async {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(repo, owner: owner));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

void main() {
  setUpAll(() async {
    FakeDatabase.nowFn = () => _pinnedNow;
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('حسابات نقية — مرآة home/api.ts', () {
    test('kpiDelta: تقريب منزلة، نسبة، قاعدة صفرية، ثبات', () {
      final up = kpiDelta(87.5, 84.2);
      expect(up.abs, 3.3);
      expect(up.direction, KpiDeltaDirection.up);
      expect(up.pct, 4);
      expect(kpiDelta(5, 0).pct, isNull);
      expect(kpiDelta(5, 5).direction, KpiDeltaDirection.flat);
      expect(kpiDelta(2, 5).abs, -3);
    });

    test('prevMonthSameDaysWindow يقص عند نهاية الشهر الأقصر', () {
      expect(
        prevMonthSameDaysWindow('2026-03-31'),
        (start: '2026-02-01', end: '2026-02-28'),
      );
      expect(
        prevMonthSameDaysWindow('2026-11-28'),
        (start: '2026-10-01', end: '2026-10-28'),
      );
    });

    test('splitArrears: مستحق/متأخر وبلا غير موجب', () {
      final split = splitArrears(
        const [
          HomeInvoiceBalance(
            periodMonth: '2026-11-01',
            total: 400,
            balance: 400,
          ),
          HomeInvoiceBalance(
            periodMonth: '2026-10-01',
            total: 400,
            balance: 250,
          ),
          HomeInvoiceBalance(
            periodMonth: '2026-11-01',
            total: 400,
            balance: 0,
          ),
          HomeInvoiceBalance(
            periodMonth: '2026-12-01',
            total: 400,
            balance: 100,
          ),
        ],
        '2026-11-01',
      );
      expect(split.unpaidCount, 3);
      expect(split.arrearsTotal, 750);
      expect(split.dueThisMonthCount, 1);
      expect(split.overdueCount, 1);
      expect(split.overdueTotal, 250);
    });

    test('attendanceRatePct وcollectionGoalPct', () {
      expect(attendanceRatePct(35, 40), 87.5);
      expect(attendanceRatePct(0, 0), isNull);
      expect(collectionGoalPct(12100, 16400), 74);
      expect(collectionGoalPct(200, 100), 100);
      expect(collectionGoalPct(0, 0), isNull);
    });

    test('relativeSessionLabel: بعد/بدأت/خلصت', () {
      final after = relativeSessionLabel(
        sessionDate: DateTime(2026, 11, 28),
        startTime: '20:00:00',
        durationMinutes: 90,
        now: _pinnedNow,
      );
      expect(after, isA<RelAfter>());
      expect((after as RelAfter).duration, isA<DurationHours>());
      final started = relativeSessionLabel(
        sessionDate: DateTime(2026, 11, 28),
        startTime: '18:00:00',
        durationMinutes: 90,
        now: _pinnedNow,
      );
      expect(started, isA<RelStartedAgo>());
      final finished = relativeSessionLabel(
        sessionDate: DateTime(2026, 11, 28),
        startTime: '16:00:00',
        durationMinutes: 90,
        now: _pinnedNow,
      );
      expect(finished, isA<RelFinished>());
    });

    test('channelsStepVisible/Done', () {
      const none = TeacherChannels(
        whatsappAvailable: false,
        assistantKeyAvailable: false,
        whatsappConfigured: true,
        assistantKeySet: true,
      );
      expect(channelsStepVisible(none), isFalse);
      expect(channelsStepDone(none), isFalse);
      const wa = TeacherChannels(
        whatsappAvailable: true,
        assistantKeyAvailable: false,
        whatsappConfigured: true,
        assistantKeySet: false,
      );
      expect(channelsStepVisible(wa), isTrue);
      expect(channelsStepDone(wa), isTrue);
    });
  });

  testWidgets('المالك: KPIs كاملة بالدلتا والهدف والترحيب وابدأ هنا',
      (tester) async {
    await _pumpHome(tester, _StubHomeRepository(_snapshot()));
    // ترحيب مسائي (18:30) باسم المدرس من مساحة العمل.
    expect(find.text('مساء الخير! نشوف حصاد اليوم؟'), findsOneWidget);
    expect(find.textContaining('مدرّس تجريبي'), findsOneWidget);
    // إجراءات المالك الأربعة.
    expect(find.text('طالب جديد'), findsOneWidget);
    expect(find.text('الفواتير'), findsWidgets);
    // ابدأ هنا بأربع خطوات (القنوات ظاهرة غير مكتملة).
    expect(find.text('ابدأ هنا — خطوات وتشتغل'), findsOneWidget);
    expect(find.textContaining('فعّل قنواتك الاختيارية'), findsOneWidget);
    // هيرو غدًا (حصة اليوم انتهت 17:30).
    expect(find.text('رياضيات'), findsOneWidget);
    expect(find.text('سجّل الحضور'), findsOneWidget);
    // KPIs: نشطون كلهم لا طلاب اليوم، حضور، مالك فقط ماليًا.
    expect(find.text('42'), findsOneWidget);
    expect(find.text('طالب نشط'), findsOneWidget);
    expect(find.textContaining('3 طالب جديد'), findsOneWidget);
    expect(find.text('87.5%'), findsOneWidget);
    expect(find.text('حضر 35 من 40 مسجلة'), findsOneWidget);
    expect(find.text('12,100 ج'), findsOneWidget);
    expect(find.text('اليوم: 600 ج'), findsOneWidget);
    expect(find.text('فواتير غير مسددة'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(
      find.text('مستحق هذا الشهر: 1 (3,900 ج) · متأخر: 1 (400 ج)'),
      findsOneWidget,
    );
    // هدف التحصيل.
    expect(find.text('هدف تحصيل الشهر'), findsOneWidget);
    expect(find.text('74%'), findsOneWidget);
    // حصص اليوم: قاعة + شيب تحضير.
    expect(find.textContaining('قاعة 2'), findsWidgets);
    expect(find.text('تحضير (4/6)'), findsOneWidget);
  });

  testWidgets('المساعد: لا بطاقات مالية ولا هدف ولا ابدأ هنا', (tester) async {
    await _pumpHome(
      tester,
      _StubHomeRepository(_snapshot(owner: false)),
      owner: false,
    );
    expect(find.text('طالب نشط'), findsOneWidget);
    expect(find.text('87.5%'), findsOneWidget);
    expect(find.text('محصّل الشهر'), findsNothing);
    expect(find.text('فواتير غير مسددة'), findsNothing);
    expect(find.text('هدف تحصيل الشهر'), findsNothing);
    expect(find.text('ابدأ هنا — خطوات وتشتغل'), findsNothing);
    // إجراء المساعد الرابع: الجدول لا الفواتير (رابط المالية
    // أسفل الشاشة يبقى كمدخل تنقّل).
    expect(find.text('الجدول'), findsOneWidget);
  });

  testWidgets('إخفاء الترحيب وابدأ هنا يطويهما فورًا', (tester) async {
    await _pumpHome(tester, _StubHomeRepository(_snapshot()));
    await tester.tap(find.byTooltip('إخفاء ترحيب دُفّي النهاردة'));
    await tester.pump();
    expect(find.text('مساء الخير! نشوف حصاد اليوم؟'), findsNothing);
    await tester.tap(find.byTooltip('إخفاء بطاقة البدء نهائياً'));
    await tester.pump();
    expect(find.text('ابدأ هنا — خطوات وتشتغل'), findsNothing);
  });

  testWidgets('شيبات اليوم: تم/مفيش طلاب/ملغاة بلا شيب', (tester) async {
    final today = DateTime(2026, 11, 28);
    final repo = _StubHomeRepository(
      _snapshot(
        progress: const HomeProgress(
          activeCountsByGroup: {'g1': 6, 'g2': 0, 'g3': 3},
          markedBySession: {'s-done': 6},
        ),
        sessions: [
          HomeSession(
            session: _session(id: 's-done', groupId: 'g1', date: today),
            groupName: 'فيزياء',
            groupRoom: 'قاعة 2',
          ),
          HomeSession(
            session: _session(
              id: 's-empty',
              groupId: 'g2',
              date: today,
              startTime: '18:00:00',
            ),
            groupName: 'رياضيات',
            groupRoom: null,
          ),
          HomeSession(
            session: _session(
              id: 's-cancelled',
              groupId: 'g3',
              date: today,
              startTime: '20:00:00',
              status: SessionStatus.cancelled,
            ),
            groupName: 'كيمياء',
            groupRoom: null,
          ),
        ],
      ),
    );
    await _pumpHome(tester, repo);
    expect(find.text('تم (6)'), findsOneWidget);
    expect(find.text('مفيش طلاب مسجلين'), findsOneWidget);
    expect(find.text('ملغاة'), findsOneWidget);
    expect(find.textContaining('تحضير'), findsNothing);
  });

  testWidgets('خطأ تقدم التحضير: شيب إعادة محاولة يصلحها', (tester) async {
    final repo = _StubHomeRepository(_snapshot(progressError: true))
      ..progressOnRetry = const HomeProgress(
        activeCountsByGroup: {'g1': 6, 'g2': 4},
        markedBySession: {'s-today': 6},
      );
    await _pumpHome(tester, repo);
    expect(find.text('تعذّر التحميل — إعادة المحاولة'), findsOneWidget);
    await tester.tap(find.text('تعذّر التحميل — إعادة المحاولة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('تم (6)'), findsOneWidget);
  });

  testWidgets('ذهبية الرئيسية 375px — مالك', (tester) async {
    await _pumpHome(tester, _StubHomeRepository(_snapshot()), height: 812);
    await expectLater(
      find.byType(HomeView),
      matchesGoldenFile('goldens/parity_home_owner_light.png'),
    );
  });
}
