import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/enrol/data/fake_enrol_repository.dart';
import 'package:mister/features/enrol/ui/enrol_view.dart';
import 'package:mister/features/feedback/data/fake_teacher_feedback_repository.dart';
import 'package:mister/features/feedback/ui/feedback_view.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'f3t9_test_fakes.dart';

/// لقطات F3-T9: الملاحظات الواردة + إدارة رابط التسجيل — من
/// الودجت الحقيقية على بيانات Fake — 375px × فاتح/داكن، عربي
/// RTL (نفس هارنس لقطات F3-T5).
/// التوليد: `flutter test --update-goldens test/f3t9_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) — فلا
/// تتعفّن اللقطات بانزياح التاريخ.
List<Override> _fakeOverrides({
  FakeTeacherFeedbackRepository? feedback,
  FakeEnrolRepository? enrol,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) =>
    [
      teacherFeedbackRepositoryProvider.overrideWithValue(
        feedback ?? FakeTeacherFeedbackRepository(),
      ),
      enrolRepositoryProvider.overrideWithValue(
        enrol ?? FakeEnrolRepository(),
      ),
      enrolShareServiceProvider.overrideWithValue(FakeEnrolShareService()),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  FakeTeacherFeedbackRepository? feedback,
  FakeEnrolRepository? enrol,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) {
  return ProviderScope(
    overrides: _fakeOverrides(
      feedback: feedback,
      enrol: enrol,
      teacher: teacher,
      auth: auth,
    ),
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

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required bool dark,
  FakeTeacherFeedbackRepository? feedback,
  FakeEnrolRepository? enrol,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
}) async {
  _phoneSize(tester);
  await tester.pumpWidget(
    _harness(
      screen,
      dark: dark,
      feedback: feedback,
      enrol: enrol,
      teacher: teacher,
      auth: auth,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    // أصل الويب في الاختبارات هو أصل الديمو الموثّق (بلا dart-define
    // في `flutter test` — يُثبَّت عبر `AppConfig.webOriginForTest`).
    AppConfig.webOriginForTest = 'https://teacher-app-prod.pages.dev';
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة
    // (نفس هارنس screenshots_test.dart — بدونه اللقطات توفو).
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    // أيقونات Material خط أيضًا — تُحمَّل من حزمة الأصول حتى لا تظهر
    // كمربعات بديلة في اللقطات.
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  tearDownAll(() {
    AppConfig.webOriginForTest = '';
  });

  group('F3-T9 — الملاحظات الواردة', () {
    testWidgets('قائمة الملاحظات — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t9_feedback_light',
        const FeedbackView(),
        dark: false,
      );
    });

    testWidgets('قائمة الملاحظات — داكن', (tester) async {
      await _shot(
        tester,
        'f3t9_feedback_dark',
        const FeedbackView(),
        dark: true,
      );
    });

    testWidgets('بلا ملاحظات — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t9_feedback_empty_light',
        const FeedbackView(),
        dark: false,
        feedback: FakeTeacherFeedbackRepository(rows: []),
      );
    });

    testWidgets('مساعد — بطاقة الإرسال + ملاحظة المالك فقط — فاتح',
        (tester) async {
      await _shot(
        tester,
        'f3t9_feedback_member_light',
        const FeedbackView(),
        dark: false,
        teacher: FakeTeacherRepository(ownerUserId: 'someone-else'),
      );
    });
  });

  group('F3-T9 — رابط التسجيل', () {
    testWidgets('رابط مفعّل — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t9_enrol_link_light',
        const EnrolView(),
        dark: false,
      );
    });

    testWidgets('رابط مفعّل — داكن', (tester) async {
      await _shot(
        tester,
        'f3t9_enrol_link_dark',
        const EnrolView(),
        dark: true,
      );
    });

    testWidgets('بلا رابط — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t9_enrol_no_link_light',
        const EnrolView(),
        dark: false,
        enrol: FakeEnrolRepository()..link = null,
      );
    });

    testWidgets('بعد الإنشاء — الرابط الكامل ظاهر مرة واحدة — فاتح',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const EnrolView(),
          dark: false,
          enrol: FakeEnrolRepository()..link = null,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      await tester.tap(find.text('إنشاء رابط الحجز'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      await expectLater(
        find.byType(EnrolView),
        matchesGoldenFile('goldens/f3t9_enrol_created_light.png'),
      );
    });
  });
}
