// اختبارات مزامنة أقسام البوابة والامتحان (فحص مطابقة 2026-12-10):
// منتقي السنتر 0099، بطاقة حساب ولي الأمر بعد البانر، عزل فشل
// الأقسام، محتوى الطالب، دخول الامتحان بالحساب وحفظ الإجابات،
// وتقويم الحصص الشهري — وذهبيات 375px بساعة مثبّتة.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/portal/data/exam_answers_store.dart';
import 'package:mister/features/portal/data/fake_exams_repository.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_calendar.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/ui/exam_view.dart';
import 'package:mister/features/portal/ui/portal_mode_view.dart';
import 'package:mister/l10n/app_localizations.dart';

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// ريبو بوابة يفشل قسم التنبيهات وحده — لإثبات عزل فشل الأقسام.
class _FailingNotificationsRepository extends FakePortalRepository {
  @override
  Future<PortalNotificationsResult> notifications(
    String credential,
    String studentId,
  ) async {
    throw AppError.unknown();
  }
}

const _choices = [
  PortalLoginChoice(
    accountId: 'acc-1',
    teacherId: 't-1',
    teacherName: 'سنتر النور',
    role: PortalAccountRole.guardian,
    studentName: null,
  ),
  PortalLoginChoice(
    accountId: 'acc-2',
    teacherId: 't-2',
    teacherName: 'سنتر الأمل',
    role: PortalAccountRole.guardian,
    studentName: null,
  ),
];

List<Override> _overrides({
  FakePortalAuthService? auth,
  PortalRepository? repo,
  FakeExamAnswersStore? answers,
}) =>
    [
      portalAuthServiceProvider
          .overrideWithValue(auth ?? FakePortalAuthService()),
      portalRepositoryProvider
          .overrideWithValue(repo ?? FakePortalRepository()),
      examsRepositoryProvider.overrideWithValue(FakeExamsRepository()),
      examAnswersStoreProvider
          .overrideWithValue(answers ?? FakeExamAnswersStore()),
      portalSessionStoreProvider
          .overrideWithValue(PortalSessionStore(_MemoryStore())),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(Widget child, {List<Override>? overrides}) {
  return ProviderScope(
    overrides: overrides ?? _overrides(),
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

void _phoneSize(WidgetTester tester, {double height = 812}) {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump();
}

void main() {
  setUpAll(() async {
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

  group('منطق نقي', () {
    test('resolveLoginOutcome: اختيارات/جلسة/خطأ/قائمة ناقصة', () {
      final choices = LoginOutcome.resolve({
        'needs_choice': true,
        'choices': [
          {
            'account_id': 'a1',
            'teacher_id': 't1',
            'teacher_name': 'سنتر أ',
            'role': 'guardian',
            'student_name': null,
          },
          {
            'account_id': 'a2',
            'teacher_id': 't2',
            'teacher_name': 'سنتر ب',
            'role': 'student',
            'student_name': 'طالب',
          },
          {'account_id': '', 'teacher_id': 't3'},
        ],
      });
      expect(choices.kind, LoginOutcomeKind.choices);
      expect(choices.choices, hasLength(2));

      final short = LoginOutcome.resolve({
        'needs_choice': true,
        'choices': [
          {
            'account_id': 'a1',
            'teacher_id': 't1',
            'teacher_name': 'سنتر أ',
            'role': 'guardian',
            'student_name': null,
          },
        ],
      });
      expect(short.kind, LoginOutcomeKind.error);
      expect(short.message, 'multiple accounts match');

      final error = LoginOutcome.resolve({'error': 'invalid credentials'});
      expect(error.kind, LoginOutcomeKind.error);
    });

    test('تقويم: شبكة 42 تبدأ الأحد وتجميع بالتاريخ مرتبًا', () {
      // نوفمبر 2026 يبدأ الأحد 1 نوفمبر.
      final grid = monthGridDates('2026-11');
      expect(grid, hasLength(42));
      expect(grid.first, '2026-11-01');
      expect(grid.last, '2026-12-12');
      expect(shiftMonthKey('2026-11', 1), '2026-12');
      expect(shiftMonthKey('2026-01', -1), '2025-12');
      expect(monthKeyOf('2026-11-28'), '2026-11');

      final byDate = groupSessionsByDate(const [
        StudentPortalSession(
          date: '2026-11-30',
          startTime: '18:00:00',
          durationMinutes: 60,
          kind: 'regular',
          groupName: 'ب',
          room: null,
        ),
        StudentPortalSession(
          date: '2026-11-30',
          startTime: '16:00:00',
          durationMinutes: 60,
          kind: 'regular',
          groupName: 'أ',
          room: null,
        ),
      ]);
      expect(byDate['2026-11-30']!.first.groupName, 'أ');
    });

    test('رابط آمن وإجمالي مدة ومحتوى متسامح', () {
      expect(
        safeExternalUrl(' https://example.com/x '),
        'https://example.com/x',
      );
      expect(safeExternalUrl('javascript:alert(1)'), isNull);
      expect(safeExternalUrl('example.com'), isNull);
      expect(parseDurationLabelSeconds('12:30'), 750);
      expect(parseDurationLabelSeconds('١٥:٠٠'), 900);
      expect(parseDurationLabelSeconds('15 دقيقة'), isNull);
      expect(
        totalDurationLabel(const [
          PortalContentLesson(
            id: 'l1',
            title: 'أ',
            kind: 'video',
            externalUrl: 'https://example.com',
            body: null,
            durationLabel: '12:30',
          ),
          PortalContentLesson(
            id: 'l2',
            title: 'ب',
            kind: 'video',
            externalUrl: 'https://example.com',
            body: null,
            durationLabel: '7:30',
          ),
        ]),
        '20:00',
      );

      final content = StudentPortalContent.fromJson({
        'courses': [
          {
            'id': 'c1',
            'title': 'كورس',
            'external_url': 'https://example.com/c',
            'lessons': [
              {
                'id': 'l1',
                'title': 'درس',
                'lesson_kind': 'video',
                'external_url': 'https://example.com/l',
              },
              {'id': 'l2', 'title': 'مشوّه', 'lesson_kind': 'video'},
            ],
          },
          {'id': 'c2', 'title': 'بلا رابط'},
        ],
      });
      expect(content.courses, hasLength(1));
      expect(content.courses.single.lessons, hasLength(1));
      expect(StudentPortalContent.fromJson(null).isEmpty, isTrue);
    });
  });

  testWidgets('منتقي السنتر يظهر ويكمل الدخول بالاختيار', (tester) async {
    _phoneSize(tester);
    final auth = FakePortalAuthService(choices: _choices);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(role: PortalAccountRole.guardian),
        overrides: _overrides(auth: auth),
      ),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, '01000000000');
    await tester.enterText(find.byType(TextField).last, 'secret12');
    await tester.pump();
    await tester.tap(find.text('دخول'));
    await _settle(tester);
    expect(find.text('أنت مسجل في أكتر من سنتر'), findsOneWidget);
    expect(find.text('سنتر النور'), findsOneWidget);
    expect(find.text('سنتر الأمل'), findsOneWidget);
    await expectLater(
      find.byType(PortalModeView),
      matchesGoldenFile('goldens/parity_portal_centre_picker_light.png'),
    );
    await tester.tap(find.text('سنتر الأمل'));
    await _settle(tester);
    expect(auth.lastChosenAccountId, 'acc-2');
    expect(find.text('طالب تجريبي'), findsWidgets);
  });

  testWidgets('بطاقة حساب ولي الأمر بعد البانر وهوية المركز ظاهرة',
      (tester) async {
    _phoneSize(tester, height: 1400);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.guardian,
          studentId: 'st-1',
          rawToken: 'fake-token',
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('منصة تجريبية'), findsOneWidget);
    expect(find.text('بوابة ولي الأمر'), findsNWidgets(2));
    // بطاقة تعيين كلمة السر فوق قسم التنبيهات (لا مدفونة آخر الصفحة).
    final claimY = tester.getTopLeft(find.text('عيّن كلمة سر لدخولك الجاي')).dy;
    final notifY = tester.getTopLeft(find.text('تنبيهات الوصول والمغادرة')).dy;
    expect(claimY, lessThan(notifY));
    // روابط ملازم المجموعة قابلة للعرض كشريحة.
    expect(find.text('https://example.com/materials'), findsOneWidget);
    await expectLater(
      find.byType(PortalModeView),
      matchesGoldenFile('goldens/parity_portal_guardian_sections_light.png'),
    );
  });

  testWidgets('فشل التنبيهات وحده لا يُسقط نظرة ولي الأمر', (tester) async {
    _phoneSize(tester, height: 1400);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.guardian,
          studentId: 'st-1',
          rawToken: 'fake-token',
        ),
        overrides: _overrides(repo: _FailingNotificationsRepository()),
      ),
    );
    await _settle(tester);
    expect(find.text('طالب تجريبي'), findsWidgets);
    expect(
      find.text('ماقدرناش نحمّل التنبيهات دلوقتي — حدّث الصفحة وحاول تاني.'),
      findsOneWidget,
    );
    expect(find.text('مواعيد الحصص'), findsOneWidget);
  });

  testWidgets('بوابة الطالب: تقويم شهري وقسم محتوى', (tester) async {
    _phoneSize(tester, height: 2400);
    await tester.pumpWidget(
      _harness(
        const PortalModeView(
          role: PortalAccountRole.student,
          rawToken: 'fake-token',
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('نوفمبر 2026'), findsOneWidget);
    expect(find.text('30'), findsWidgets);
    // اليوم المختار افتراضيًا أول حصة قادمة.
    expect(find.text('2026-11-30'), findsOneWidget);
    await tester.tap(find.text('2').last);
    await tester.pump();
    expect(find.text('حصة إضافية'), findsOneWidget);
    expect(find.text('محتوى مدرسي'), findsOneWidget);
    expect(find.text('كورس تأسيسي تجريبي'), findsOneWidget);
    expect(find.text('افتح الكورس'), findsOneWidget);
    await expectLater(
      find.byType(PortalModeView),
      matchesGoldenFile('goldens/parity_portal_student_sections_light.png'),
    );
  });

  testWidgets('الامتحان: بطاقة حساب + حفظ إجابة محليًا عند الاختيار',
      (tester) async {
    _phoneSize(tester, height: 1400);
    final answers = FakeExamAnswersStore();
    await tester.pumpWidget(
      _harness(
        const ExamView(rawToken: 'fake-exam-token'),
        overrides: _overrides(answers: answers),
      ),
    );
    await _settle(tester);
    expect(find.text('أو ادخل بحساب الطالب بتاعك'), findsOneWidget);
    await expectLater(
      find.byType(ExamView),
      matchesGoldenFile('goldens/parity_exam_account_light.png'),
    );
    // بدء بالكود ثم اختيار إجابة — تُحفظ تحت مفتاح المحاولة.
    await tester.enterText(find.byType(TextField).first, 'T-001');
    await tester.pump();
    await tester.tap(find.text('ابدأ الامتحان'));
    await _settle(tester);
    await tester.tap(find.text('٤'));
    await tester.pump();
    expect(answers.values['att-fake-new'], {'q-1': '٤'});
  });
}
