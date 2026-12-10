import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/ui/login_view.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';
import 'package:mister/features/plan/domain/page_features.dart';
import 'package:mister/features/plan/ui/plan_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'f1t5_login_attendance_fakes.dart';

/// مطابقة بطاقة الباقة + زر الديمو (2026-12-10): مزايا الفيتشرز
/// بحالاتها، أشرطة استخدام، غير محدود يعرض المستخدَم، أيام
/// تجربة، غياب الاشتراك يخفي البطاقة، دمج بطاقة الصفحة
/// الشخصية، وزر الدخول التجريبي — مرآة SubscriptionCard +
/// ProfileSettingsCard + LoginPage في الويب.

Subscription _sub({String slug = 'trial', String status = 'trial'}) =>
    Subscription(
      teacherId: 'fake-teacher',
      planSlug: slug,
      planName: 'تجريبي',
      isPilot: false,
      status: status,
      trialEndsAt: DateTime(2026, 12, 28, 18, 30),
      limits: const PlanLimits(
        maxStudents: 50,
        maxMessagesMonth: 500,
        maxStorageMb: 500,
        maxTeamMembers: 1,
        // بلا حد للذكاء — يثبت عرض المستخدَم مع «غير محدود».
      ),
    );

UsageSummary _usage() => UsageSummary(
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
        limit: null,
        used: 4,
        remaining: null,
        atLimit: false,
      ),
    );

Widget _planApp(FakePlanRepository plan) {
  return ProviderScope(
    overrides: [
      planRepositoryProvider.overrideWithValue(plan),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ],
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
      routerConfig: GoRouter(
        initialLocation: '/plan',
        routes: [
          GoRoute(path: '/plan', builder: (_, __) => const PlanView()),
          GoRoute(
            path: '/support',
            builder: (_, __) => const Scaffold(body: Text('support')),
          ),
          GoRoute(
            path: '/profile-page',
            builder: (_, __) => const Scaffold(body: Text('profile')),
          ),
        ],
      ),
    ),
  );
}

Future<void> _pumpPlan(WidgetTester tester, FakePlanRepository plan) async {
  tester.view.physicalSize = const Size(375, 5000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_planApp(plan));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

void main() {
  group('page_features — حالات نقية', () {
    test('مجهولة/غائبة ⇒ working، والمحسومة كما هي', () {
      expect(featureStateOf(const {}, 'home'), 'working');
      expect(featureStateOf(const {'home': 'weird'}, 'home'), 'working');
      expect(
        featureStateOf(const {'home': 'plan_locked'}, 'home'),
        'plan_locked',
      );
      expect(featureStateOf(const {'home': 'hidden'}, 'home'), 'hidden');
    });

    test('الصفحة الشخصية قبل 0100 تشتق من features', () {
      expect(
        personalPageState(
          statesAvailable: false,
          states: const {},
          personalPageFeature: false,
        ),
        'plan_locked',
      );
      expect(
        personalPageState(
          statesAvailable: false,
          states: const {},
          personalPageFeature: true,
        ),
        'working',
      );
      expect(
        personalPageState(
          statesAvailable: true,
          states: const {'personal_page': 'hidden'},
          personalPageFeature: true,
        ),
        'hidden',
      );
    });
  });

  group('بطاقة الباقة', () {
    testWidgets('استخدام بأشرطة + غير محدود يعرض المستخدَم + أيام تجربة',
        (tester) async {
      await _pumpPlan(
        tester,
        FakePlanRepository(subscription: _sub(), usage: _usage()),
      );
      expect(find.text('استخدامك وحدودك'), findsOneWidget);
      expect(find.text('12 / 50'), findsOneWidget);
      expect(find.text('4 / غير محدود'), findsOneWidget);
      // أشرطة للبنود ذات الحد فقط (4 من 5).
      expect(find.byType(LinearProgressIndicator), findsNWidgets(4));
      expect(find.textContaining('باقي 30 يوم'), findsOneWidget);
      expect(
        find.text('وصلت للحد في بند أو أكثر — للترقية تواصل مع إدارة المنصة.'),
        findsOneWidget,
      );
      // بلا حالات (قبل 0100) لا قسم مزايا.
      expect(find.text('مزايا باقتك'), findsNothing);
      // ترقية ظاهرة لباقة غير center + بطاقة صفحة شخصية مستحقة.
      expect(find.text('الترقية لباقة أعلى'), findsOneWidget);
      expect(find.text('صفحتي الشخصية العامة'), findsOneWidget);
      expect(find.text('برو'), findsNothing);
    });

    testWidgets('مزايا بحالاتها: شغالة/مقفولة بشارة/مخفية غائبة',
        (tester) async {
      await _pumpPlan(
        tester,
        FakePlanRepository(
          subscription: _sub(),
          usage: _usage(),
          states: const {
            'ai_assistant': 'plan_locked',
            'whatsapp_settings': 'hidden',
            'personal_page': 'plan_locked',
          },
          unlockPlans: const {'ai_assistant': 'pro'},
        ),
      );
      expect(find.text('مزايا باقتك'), findsOneWidget);
      expect(find.text('المساعد الذكي'), findsOneWidget);
      expect(find.text('احترافي'), findsOneWidget);
      expect(find.text('واتساب — الدخول بالهاتف (اختياري)'), findsNothing);
      // مقفولة بلا باقة فتح معروفة ⇒ «باقة أعلى» + شارة برو بالبطاقة.
      expect(find.text('باقة أعلى'), findsOneWidget);
      expect(find.text('برو'), findsOneWidget);
    });

    testWidgets('أعلى باقة center بلا قسم ترقية', (tester) async {
      await _pumpPlan(
        tester,
        FakePlanRepository(
          subscription: _sub(slug: 'center', status: 'active'),
          usage: _usage(),
        ),
      );
      expect(find.text('الترقية لباقة أعلى'), findsNothing);
    });

    testWidgets('غياب الاشتراك يخفي البطاقة وتبقى بطاقة الصفحة',
        (tester) async {
      await _pumpPlan(tester, FakePlanRepository());
      expect(find.text('بلا اشتراك'), findsNothing);
      expect(find.text('استخدامك وحدودك'), findsNothing);
      expect(find.text('صفحتي الشخصية العامة'), findsOneWidget);
    });

    testWidgets('صفحة شخصية مخفية ⇒ بطاقتها غائبة كليًا', (tester) async {
      await _pumpPlan(
        tester,
        FakePlanRepository(
          subscription: _sub(),
          usage: _usage(),
          states: const {'personal_page': 'hidden'},
        ),
      );
      expect(find.text('صفحتي الشخصية العامة'), findsNothing);
    });
  });

  group('زر الديمو', () {
    testWidgets('ظاهر بتحذيره والضغط يدخل تجريبيًا', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final auth = FakeAuthRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            supabaseConfiguredProvider.overrideWithValue(true),
          ],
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
            routerConfig: GoRouter(
              initialLocation: '/login',
              routes: [
                GoRoute(path: '/login', builder: (_, __) => const LoginView()),
                GoRoute(
                  path: '/home',
                  builder: (_, __) => const Scaffold(body: Text('home')),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('أو جرّب على طول'), findsOneWidget);
      expect(find.text('دخول تجريبي — جرّب التطبيق فوراً'), findsOneWidget);
      expect(
        find.text(
          'الحساب التجريبي مشترك ومفتوح للكل — ما تدخّلش فيه بيانات حقيقية.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('دخول تجريبي — جرّب التطبيق فوراً'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(auth.demoSignedIn, isTrue);
      expect(find.text('home'), findsOneWidget);
    });
  });
}
