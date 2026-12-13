import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/home/ui/home_view.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';
import 'package:mister/features/plan/ui/plan_view.dart';
import 'package:mister/features/settings/ui/centres_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// لقطات F3-T12: شاشة الباقة + شاشة المراكز + الرئيسية
/// «بلا مدرّس» — من الودجت الحقيقية على بيانات Fake —
/// 375px × فاتح/داكن، عربي RTL (نفس هارنس لقطات F3-T5).
/// التوليد: `flutter test --update-goldens test/f3t12_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) — فلا
/// تتعفّن اللقطات بانزياح التاريخ.

/// اشتراك تجريبي حيّ البنية (حدود الديمو 50/500/500/1/100) +
/// استخدام فيه بند عند حده (الفريق 1/1) لإظهار سطر التنبيه.
FakePlanRepository _trialPlanRepository({bool withFeatures = false}) =>
    FakePlanRepository(
      featureStates: withFeatures
          ? const {'attendance': 'plan_locked', 'analytics': 'hidden'}
          : null,
      unlockPlans: withFeatures ? const {'attendance': 'pro'} : const {},
      subscription: Subscription(
        teacherId: 'fake-teacher',
        planSlug: 'trial',
        planName: 'تجريبي',
        isPilot: false,
        status: 'trial',
        trialEndsAt: DateTime(2026, 12, 28, 18, 30),
        limits: const PlanLimits(
          maxStudents: 50,
          maxMessagesMonth: 500,
          maxStorageMb: 500,
          maxTeamMembers: 1,
          maxAiMessagesMonth: 100,
        ),
      ),
      usage: UsageSummary(
        teacherId: 'fake-teacher',
        periodMonth: DateTime(2026, 11, 1),
        students: const UsageEntry(
          limit: 50,
          used: 12,
          remaining: 38,
          atLimit: false,
        ),
        messagesMonth: const UsageEntry(
          limit: 500,
          used: 120,
          remaining: 380,
          atLimit: false,
        ),
        storageMb: const UsageEntry(
          limit: 500,
          used: 80,
          remaining: 420,
          atLimit: false,
        ),
        teamMembers: const UsageEntry(
          limit: 1,
          used: 1,
          remaining: 0,
          atLimit: true,
        ),
        aiMessagesMonth: const UsageEntry(
          limit: 100,
          used: 4,
          remaining: 96,
          atLimit: false,
        ),
      ),
      overridesApplied: const ['demo-override'],
    );

Teacher _membershipTeacher() => Teacher(
      id: 'member-teacher-a1b2c3d4e5f6',
      ownerUserId: 'other-uid',
      displayName: 'سنتر آخر',
      createdAt: DateTime(2026, 11, 28),
      updatedAt: DateTime(2026, 11, 28),
    );

List<Override> _fakeOverrides({
  FakePlanRepository? plan,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
  bool realTeacherId = false,
}) =>
    [
      planRepositoryProvider.overrideWithValue(
        plan ?? FakePlanRepository(),
      ),
      teacherRepositoryProvider.overrideWithValue(
        teacher ?? FakeTeacherRepository(),
      ),
      authGatewayProvider.overrideWithValue(auth ?? FakeAuthGateway()),
      // الرئيسية «بلا مدرّس» تحتاج المزوّد الحقيقي (يقرأ الريبو
      // الرامي `noTeacher`)؛ باقي اللقطات تثبّت المعرّف.
      if (!realTeacherId)
        currentTeacherIdProvider
            .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  FakePlanRepository? plan,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
  bool realTeacherId = false,
}) {
  return ProviderScope(
    overrides: _fakeOverrides(
      plan: plan,
      teacher: teacher,
      auth: auth,
      realTeacherId: realTeacherId,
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
  FakePlanRepository? plan,
  FakeTeacherRepository? teacher,
  FakeAuthGateway? auth,
  bool realTeacherId = false,
}) async {
  _phoneSize(tester);
  await tester.pumpWidget(
    _harness(
      screen,
      dark: dark,
      plan: plan,
      teacher: teacher,
      auth: auth,
      realTeacherId: realTeacherId,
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

  group('F3-T12 — الباقة', () {
    testWidgets('Plan features with resolved entitlement states at 390×844',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          const PlanView(),
          dark: false,
          plan: _trialPlanRepository(withFeatures: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('مزايا باقتك'), findsOneWidget);
      await expectLater(
        find.byType(PlanView),
        matchesGoldenFile('goldens/parity390_plan_features_light.png'),
      );
    });

    testWidgets('شاشة الباقة — تجريبي — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t12_plan_light',
        const PlanView(),
        dark: false,
        plan: _trialPlanRepository(),
      );
    });

    testWidgets('شاشة الباقة — تجريبي — داكن', (tester) async {
      await _shot(
        tester,
        'f3t12_plan_dark',
        const PlanView(),
        dark: true,
        plan: _trialPlanRepository(),
      );
    });

    testWidgets('شاشة الباقة — بلا باقة — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t12_plan_no_plan_light',
        const PlanView(),
        dark: false,
      );
    });

    testWidgets('غير المالك: «للمالك فقط» بزوج الويب (QA #186 حاجب 2)',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(
          const PlanView(),
          dark: false,
          plan: _trialPlanRepository(),
          auth: FakeAuthGateway(currentUserId: 'other-uid'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      expect(find.text('للمالك فقط'), findsOneWidget);
      expect(
        find.text('الصفحة دي من إعدادات المالك، وبتظهر لمالك السنتر بس.'),
        findsOneWidget,
      );
      // بلا أي إشارة لصفحة الملف الشخصي (مفاتيحها مرجع غلط هنا).
      expect(find.textContaining('صفحة المدرّس الشخصية'), findsNothing);
    });
  });

  group('F3-T12 — المراكز', () {
    testWidgets('شاشة المراكز — مملوكة + عضوية — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t12_centres_light',
        const CentresView(),
        dark: false,
        teacher: FakeTeacherRepository(
          extraWorkspaces: [_membershipTeacher()],
        ),
      );
    });

    testWidgets('شاشة المراكز — مملوكة + عضوية — داكن', (tester) async {
      await _shot(
        tester,
        'f3t12_centres_dark',
        const CentresView(),
        dark: true,
        teacher: FakeTeacherRepository(
          extraWorkspaces: [_membershipTeacher()],
        ),
      );
    });
  });

  group('F3-T12 — بلا مدرّس', () {
    testWidgets('الرئيسية — بلا مدرّس — فاتح', (tester) async {
      // نافذة السماح منقضية (createdAt null) ⇒ `noTeacher`
      // فورًا؛ والرئيسية تعرض الحالة المصممة.
      await _shot(
        tester,
        'f3t12_home_no_teacher_light',
        const HomeView(),
        dark: false,
        teacher: FakeTeacherRepository(
          errorToThrow: AppError.noTeacher(),
        ),
        realTeacherId: true,
      );
    });
  });
}
