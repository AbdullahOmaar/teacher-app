// لقطات F2-T5b الذهبية (الخط ب) — وضع البوابات + أداء الامتحان.
// ‏375px × فاتح/داكن، عربي RTL، على بيانات Fake بتواريخ ثابتة.
// التوليد: `flutter test --update-goldens test/f2t5b_screenshots_test.dart`
// ملاحظة: شاشة الأداء فيها مؤقّت دوري — الضخ بمُدد صريحة، بلا
// ‏pumpAndSettle (وإلا علّق الاختبار). deadlineAt null في الـFake
// فلا مؤقّت متغيّر في اللقطة.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/portal/data/exam_answers_store.dart';
import 'package:mister/features/portal/data/fake_exams_repository.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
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

List<Override> _portalOverrides(FakePortalRepository? portal, FakePortalAuthService? auth) => [
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
      portalAuthServiceProvider.overrideWithValue(auth ?? FakePortalAuthService()),
      portalRepositoryProvider.overrideWithValue(portal ?? FakePortalRepository()),
      examsRepositoryProvider.overrideWithValue(FakeExamsRepository()),
      examAnswersStoreProvider.overrideWithValue(
        ExamAnswersStore(_MemoryStore()),
      ),
      portalSessionStoreProvider
          .overrideWithValue(PortalSessionStore(_MemoryStore())),
    ];

Widget _harness(Widget child, {required bool dark, FakePortalRepository? portal, FakePortalAuthService? auth}) {
  return ProviderScope(
    overrides: _portalOverrides(portal, auth),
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

void _phoneSize(WidgetTester tester, {double height = 812}) {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump();
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required bool dark,
  double height = 812,
}) async {
  _phoneSize(tester, height: height);
  await tester.pumpWidget(_harness(screen, dark: dark));
  await _settle(tester);
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  setUpAll(() async {
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic + أيقونات Material صراحة (نمط screenshots_test.dart)
    // حتى تُرسَم الحروف العربية لا مربعات بديلة.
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
    final lucide = FontLoader('packages/flutter_lucide/lucide')
      ..addFont(rootBundle.load('packages/flutter_lucide/lib/fonts/lucide.ttf'));
    await lucide.load();
  });

  testWidgets('Portal login asks for a centre and continues only after choice',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakePortalAuthService(choices: const [
      PortalLoginChoice(accountId: 'one', teacherName: 'سنتر النور'),
      PortalLoginChoice(accountId: 'two', teacherName: 'سنتر الأمل', studentName: 'طالب تجريبي'),
    ],);
    await tester.pumpWidget(_harness(
      const PortalModeView(role: PortalAccountRole.guardian), dark: false, auth: auth,
    ),);
    await _settle(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(PortalModeView)));
    await tester.enterText(find.byType(TextField).at(0), 'guardian-demo');
    await tester.enterText(find.byType(TextField).at(1), 'fixture-only');
    await tester.pump();
    final login = find.text(l10n.portal_login_submit);
    await tester.ensureVisible(login);
    await tester.tap(login);
    await _settle(tester);
    expect(find.text(l10n.portal_login_choose_centre_title), findsOneWidget);
    expect(auth.chosenAccountId, isNull);
    await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_portal_centre_light.png'),);
    await tester.tap(find.byKey(const ValueKey('two')));
    await _settle(tester);
    expect(auth.chosenAccountId, 'two');
    expect(find.text(l10n.portal_login_choose_centre_title), findsNothing);
  });

  testWidgets('لقطة نظرة ولي الأمر — فاتح', (tester) async {
    await _shot(
      tester,
      'f2_portal_guardian_light',
      const PortalModeView(
        role: PortalAccountRole.guardian,
        studentId: 'st-1',
        rawToken: 'fake-token',
      ),
      dark: false,
      height: 1600,
    );
  });

  testWidgets('لقطة نظرة ولي الأمر — داكن', (tester) async {
    await _shot(
      tester,
      'f2_portal_guardian_dark',
      const PortalModeView(
        role: PortalAccountRole.guardian,
        studentId: 'st-1',
        rawToken: 'fake-token',
      ),
      dark: true,
      height: 1600,
    );
  });

  testWidgets('لقطة نظرة الطالب — فاتح', (tester) async {
    await _shot(
      tester,
      'f2_portal_student_light',
      const PortalModeView(
        role: PortalAccountRole.student,
        rawToken: 'fake-token',
      ),
      dark: false,
      height: 1600,
    );
  });

  testWidgets('Student calendar selects a day without sessions at 390×844',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const screen = PortalModeView(
      role: PortalAccountRole.student,
      rawToken: 'fake-token',
    );
    await tester.pumpWidget(_harness(screen, dark: false));
    await _settle(tester);
    final date = find.byKey(const ValueKey('portal-calendar-2026-11-29'));
    await tester.ensureVisible(date);
    await tester.tap(date);
    await _settle(tester);
    expect(find.text('مفيش حصص في اليوم ده'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 400));
    await _settle(tester);
    await expectLater(
      find.byWidget(screen),
      matchesGoldenFile('goldens/parity390_portal_calendar_light.png'),
    );
  });

  testWidgets('Published portal lessons open and hidden content stays hidden',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const screen = PortalModeView(
      role: PortalAccountRole.student,
      rawToken: 'fake-token',
    );
    final fixture = StudentPortalContent.fromJson({
      'courses': [
        {
          'id': 'course',
          'title': 'كورس تجريبي',
          'external_url': 'https://example.com/course',
          'lessons': [
            {
              'id': 'lesson',
              'title': 'درس منشور',
              'lesson_kind': 'article',
              'body': 'محتوى الدرس التجريبي',
            },
          ],
        },
      ],
    });
    await tester.pumpWidget(_harness(
      screen,
      dark: false,
      portal: FakePortalRepository(studentContent: fixture),
    ),);
    await _settle(tester);
    final open = find.text('افتح الكورس');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('محتوى الدرس التجريبي'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_portal_content_light.png'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_harness(
      screen,
      dark: false,
      portal: FakePortalRepository(studentContent: fixture, showStudentContent: false),
    ),);
    await _settle(tester);
    expect(find.text('كورس تجريبي'), findsNothing);
  });

  testWidgets('لقطة نظرة الطالب — داكن', (tester) async {
    await _shot(
      tester,
      'f2_portal_student_dark',
      const PortalModeView(
        role: PortalAccountRole.student,
        rawToken: 'fake-token',
      ),
      dark: true,
      height: 1600,
    );
  });

  testWidgets('لقطة بطاقة الدخول — فاتح', (tester) async {
    await _shot(
      tester,
      'f2_portal_login_light',
      const PortalModeView(role: PortalAccountRole.guardian),
      dark: false,
    );
  });

  testWidgets('Exam entry options at 390×844', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const view = ExamView(rawToken: 'fake-exam-token');
    await tester.pumpWidget(_harness(view, dark: false));
    await _settle(tester);
    await expectLater(find.byWidget(view),
        matchesGoldenFile('goldens/parity390_exam_account_light.png'),);
  });

  testWidgets('لقطة مقدمة الامتحان — فاتح', (tester) async {
    await _shot(
      tester,
      'f2_exam_intro_light',
      const ExamView(rawToken: 'fake-exam-token'),
      dark: false,
    );
  });

  testWidgets('لقطة أسئلة الامتحان — فاتح', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _harness(const ExamView(rawToken: 'fake-exam-token'), dark: false),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'T-001');
    await tester.pump();
    await tester.tap(find.text('ابدأ الامتحان'));
    await _settle(tester);
    await expectLater(
      find.byType(ExamView),
      matchesGoldenFile('goldens/f2_exam_answering_light.png'),
    );
  });
}
