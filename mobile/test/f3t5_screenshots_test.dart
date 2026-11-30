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
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/profile/data/fake_profile_repository.dart';
import 'package:mister/features/profile/ui/profile_content_view.dart';
import 'package:mister/features/profile/ui/profile_manage_view.dart';
import 'package:mister/features/profile/ui/profile_posts_view.dart';
import 'package:mister/features/profile/ui/profile_ratings_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'profile_test_fakes.dart';

/// لقطات F3-T5: شاشة إدارة الصفحة (هيدر SliverAppBar متمدّد +
/// BouncingScrollPhysics) + المنشورات + المحتوى + التقييمات —
/// من الودجت الحقيقية على بيانات Fake — 375px × فاتح/داكن،
/// عربي RTL (نفس هارنس لقطات F3-T2).
/// التوليد: `flutter test --update-goldens test/f3t5_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) — فلا
/// تتعفّن اللقطات بانزياح التاريخ.
List<Override> _fakeOverrides({
  FakeProfileRepository? profile,
  FakePlanRepository? plan,
}) =>
    [
      profileRepositoryProvider.overrideWithValue(
        profile ?? demoProfileRepository(),
      ),
      handleServiceProvider.overrideWithValue(demoHandleService()),
      planRepositoryProvider.overrideWithValue(plan ?? FakePlanRepository()),
      teacherRepositoryProvider.overrideWithValue(
        FakeTeacherRepository(handle: 'me_tagryby'),
      ),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  FakeProfileRepository? profile,
  FakePlanRepository? plan,
}) {
  return ProviderScope(
    overrides: _fakeOverrides(profile: profile, plan: plan),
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
  FakeProfileRepository? profile,
  FakePlanRepository? plan,
}) async {
  _phoneSize(tester);
  await tester.pumpWidget(
    _harness(screen, dark: dark, profile: profile, plan: plan),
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
    // في `flutter test` — يُثبَّت عبر `AppConfig.webOriginForTest`)
    // حتى يرسم تلميح السلاج الرابط الكامل كما في بناء dev.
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

  group('F3-T5 — إدارة الصفحة العامة', () {
    testWidgets('شاشة الإدارة — مستحق — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t5_manage_light',
        const ProfileManageView(),
        dark: false,
      );
    });

    testWidgets('شاشة الإدارة — مستحق — داكن', (tester) async {
      await _shot(
        tester,
        'f3t5_manage_dark',
        const ProfileManageView(),
        dark: true,
      );
    });

    testWidgets('شاشة الإدارة — بانر القفل — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t5_manage_locked_light',
        const ProfileManageView(),
        dark: false,
        plan: FakePlanRepository(personalPage: false),
      );
    });

    testWidgets('قائمة المنشورات — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t5_posts_light',
        const ProfilePostsView(),
        dark: false,
      );
    });

    testWidgets('قائمة المنشورات — داكن', (tester) async {
      await _shot(
        tester,
        'f3t5_posts_dark',
        const ProfilePostsView(),
        dark: true,
      );
    });

    testWidgets('قائمة المحتوى — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t5_content_light',
        const ProfileContentView(),
        dark: false,
        profile: demoProfileRepository(withSampleContent: true),
      );
    });

    testWidgets('قائمة التقييمات — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t5_ratings_light',
        const ProfileRatingsView(),
        dark: false,
        profile: demoProfileRepository(withSampleRatings: true),
      );
    });
  });
}
