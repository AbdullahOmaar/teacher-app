import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/ui/plan_view.dart';
import 'package:mister/features/push/data/push_messaging_gateway.dart';
import 'package:mister/features/push/data/push_token_repository.dart';
import 'package:mister/features/push/ui/push_subscription_section.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// مطابقة سطحي الدفع الإلكتروني وإعدادات Push مع الويب:
/// - الدفع: لا بوابة دفع في الويب أصلًا (دراسة 3A-422 عند المالك،
///   «لا دفع داخل التطبيق في v1») — السطح الوحيد المجاور هو قسم
///   الترقية عبر الدعم في بطاقة الباقة، وكان غائبًا في فلاتر.
/// - Push: قسم اشتراك الجهاز مرآة بطاقة الويب، وبوابة التفعيل
///   مطفأة = حالة «غير مضبوط» المصممة بصفر نداءات.

class _RecordingService implements SupabaseService {
  final List<String> calls = [];

  @override
  String? get currentUserId => 'user-1';

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async => calls.add('upsert:$table');

  @override
  Future<void> deleteRow(
    String table, {
    required Map<String, Object> filters,
  }) async => calls.add('delete:$table');

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeGateway implements PushMessagingGateway {
  _FakeGateway({this.token, this.granted = true, this.throwOnToken = false});

  String? token;
  bool granted;
  bool throwOnToken;
  int tokenReads = 0;
  int permissionRequests = 0;

  @override
  Future<String?> currentToken() async {
    tokenReads++;
    if (throwOnToken) throw StateError('boom');
    return token;
  }

  @override
  Stream<String> get tokenRefreshes => const Stream.empty();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    if (granted) token ??= 'tok-1';
    return granted;
  }
}

Widget _harness(Widget child, {List<Override> overrides = const []}) {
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
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Subscription _subscription(String slug) => Subscription(
  teacherId: 'fake-teacher',
  planSlug: slug,
  planName: slug == 'center' ? 'سنتر' : 'تجريبي',
  isPilot: false,
  status: 'active',
  limits: const PlanLimits(
    maxStudents: 50,
    maxMessagesMonth: 500,
    maxStorageMb: 500,
    maxTeamMembers: 1,
    maxAiMessagesMonth: 100,
  ),
);

List<Override> _planOverrides(String slug) => [
  planRepositoryProvider.overrideWithValue(
    FakePlanRepository(subscription: _subscription(slug)),
  ),
  teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
  authGatewayProvider.overrideWithValue(FakeAuthGateway()),
];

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

  group('قسم اشتراك Push — مرآة بطاقة الويب', () {
    testWidgets('العلم مطفأ: حالة «غير مضبوط» المصممة بصفر نداءات', (
      tester,
    ) async {
      _phoneSize(tester);
      final gateway = _FakeGateway(token: 'tok-1');
      final service = _RecordingService();
      await tester.pumpWidget(
        _harness(
          PushSubscriptionSection(
            gateway: gateway,
            repository: PushTokenRepository(service, gateway, enabled: true, platformOverride: 'android'),
            enabled: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('إشعارات Push'), findsOneWidget);
      expect(
        find.text('إشعارات Push لسه مش مضبوطة في نسخة التطبيق دي.'),
        findsOneWidget,
      );
      expect(find.text('تفعيل إشعارات Push على الجهاز ده'), findsNothing);
      expect(gateway.tokenReads, 0);
      expect(gateway.permissionRequests, 0);
      expect(service.calls, isEmpty);
      await expectLater(
        find.byType(PushSubscriptionSection),
        matchesGoldenFile('goldens/parity_push_dormant_light.png'),
      );
    });

    testWidgets('مفعّل بلا توكن: زر التفعيل يطلب الإذن ويسجّل الجهاز', (
      tester,
    ) async {
      _phoneSize(tester);
      final gateway = _FakeGateway();
      final service = _RecordingService();
      await tester.pumpWidget(
        _harness(
          PushSubscriptionSection(
            gateway: gateway,
            repository: PushTokenRepository(service, gateway, enabled: true, platformOverride: 'android'),
            enabled: true,
            supportedPlatform: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('تفعيل إشعارات Push على الجهاز ده'), findsOneWidget);
      expect(gateway.permissionRequests, 0);
      await tester.tap(find.text('تفعيل إشعارات Push على الجهاز ده'));
      await tester.pump();
      await tester.pump();
      expect(gateway.permissionRequests, 1);
      expect(service.calls, ['upsert:device_push_tokens']);
      expect(find.text('إشعارات Push مفعّلة على المتصفح ده.'), findsWidgets);
      expect(find.text('إيقاف إشعارات Push على الجهاز ده'), findsOneWidget);
    });

    testWidgets('مشترك: بانر التفعيل وزر الإيقاف يلغي التسجيل', (
      tester,
    ) async {
      _phoneSize(tester);
      final gateway = _FakeGateway(token: 'tok-1');
      final service = _RecordingService();
      await tester.pumpWidget(
        _harness(
          PushSubscriptionSection(
            gateway: gateway,
            repository: PushTokenRepository(service, gateway, enabled: true, platformOverride: 'android'),
            enabled: true,
            supportedPlatform: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('إشعارات Push مفعّلة على المتصفح ده.'), findsOneWidget);
      await tester.tap(find.text('إيقاف إشعارات Push على الجهاز ده'));
      await tester.pump();
      await tester.pump();
      expect(service.calls, ['delete:device_push_tokens']);
      expect(find.text('تفعيل إشعارات Push على الجهاز ده'), findsOneWidget);
    });

    testWidgets('إذن مرفوض: حالة الرفض المصممة بلا تسجيل', (tester) async {
      _phoneSize(tester);
      final gateway = _FakeGateway(granted: false);
      final service = _RecordingService();
      await tester.pumpWidget(
        _harness(
          PushSubscriptionSection(
            gateway: gateway,
            repository: PushTokenRepository(service, gateway, enabled: true, platformOverride: 'android'),
            enabled: true,
            supportedPlatform: true,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('تفعيل إشعارات Push على الجهاز ده'));
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('إذن الإشعارات مرفوض'),
        findsOneWidget,
      );
      expect(service.calls, isEmpty);
    });

    testWidgets('خطأ قراءة التوكن: حالة خطأ بإعادة محاولة لا «غير مشترك»', (
      tester,
    ) async {
      _phoneSize(tester);
      final gateway = _FakeGateway(throwOnToken: true);
      final service = _RecordingService();
      await tester.pumpWidget(
        _harness(
          PushSubscriptionSection(
            gateway: gateway,
            repository: PushTokenRepository(service, gateway, enabled: true, platformOverride: 'android'),
            enabled: true,
            supportedPlatform: true,
          ),
        ),
      );
      await tester.pump();
      expect(
        find.textContaining('حصلت مشكلة في قراءة حالة الإشعارات'),
        findsOneWidget,
      );
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('تفعيل إشعارات Push على الجهاز ده'), findsNothing);
      gateway.throwOnToken = false;
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pump();
      await tester.pump();
      expect(find.text('تفعيل إشعارات Push على الجهاز ده'), findsOneWidget);
    });
  });

  group('قسم الترقية في بطاقة الباقة — مرآة الويب', () {
    testWidgets('باقة غير الأعلى: شرح الترقية وزر الدعم ظاهران', (
      tester,
    ) async {
      _phoneSize(tester);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const PlanView()),
          GoRoute(
            path: '/support',
            builder: (context, state) => const Scaffold(body: Text('support-page')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: _planOverrides('trial'),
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
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('الترقية لباقة أعلى'), findsOneWidget);
      expect(find.text('تواصل مع الدعم للترقية'), findsOneWidget);
      await expectLater(
        find.byType(PlanView),
        matchesGoldenFile('goldens/parity_plan_upgrade_light.png'),
      );
      await tester.ensureVisible(find.text('تواصل مع الدعم للترقية'));
      await tester.tap(find.text('تواصل مع الدعم للترقية'));
      await tester.pumpAndSettle();
      expect(find.text('support-page'), findsOneWidget);
    });

    testWidgets('أعلى باقة (center): لا قسم ترقية كما الويب', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: _planOverrides('center'),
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
            home: const PlanView(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('الترقية لباقة أعلى'), findsNothing);
      expect(find.text('تواصل مع الدعم للترقية'), findsNothing);
    });
  });
}
