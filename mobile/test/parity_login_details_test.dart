import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/core/theme/appearance_providers.dart';
import 'package:mister/features/auth/data/auth_repository_impl.dart';
import 'package:mister/features/auth/data/google_provider_gate.dart';
import 'package:mister/features/auth/data/login_throttle_store.dart';
import 'package:mister/features/auth/domain/login_throttle.dart';
import 'package:mister/features/auth/ui/login_view.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'f1t5_login_attendance_fakes.dart';
import 'f3t14_whatsapp_client_test.dart' show RecordingAuthGateway;

/// تفاصيل شاشة الدخول — مطابقة الويب: تحقق بريد، خنق محاولات،
/// تبديل مظهر، زر كود التأكيد، وبوابة جوجل المصممة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('تحقق البريد (validateEmailField في الويب)', () {
    test('فارغ/مساحات = مطلوب، صيغة باطلة = غير صالح، سليم = null', () {
      expect(validateLoginEmail(''), LoginEmailError.required);
      expect(validateLoginEmail('   '), LoginEmailError.required);
      expect(validateLoginEmail('abc'), LoginEmailError.invalid);
      expect(validateLoginEmail('a@b'), LoginEmailError.invalid);
      expect(validateLoginEmail('a b@c.d'), LoginEmailError.invalid);
      expect(validateLoginEmail('teacher@example.com'), isNull);
      expect(validateLoginEmail('  teacher@example.com  '), isNull);
    });
  });

  group('خنق المحاولات (loginThrottle في الويب)', () {
    test('أول فشلين بلا قفل ثم تصاعد 15→30→60→120→240 سقف', () {
      expect(loginLockSecondsForFailures(1), 0);
      expect(loginLockSecondsForFailures(2), 0);
      expect(loginLockSecondsForFailures(3), 15);
      expect(loginLockSecondsForFailures(4), 30);
      expect(loginLockSecondsForFailures(5), 60);
      expect(loginLockSecondsForFailures(6), 120);
      expect(loginLockSecondsForFailures(7), 240);
      expect(loginLockSecondsForFailures(20), 240);
    });

    test('تسجيل فشل وانتظار متبقٍّ ونسيان بعد 24 ساعة', () {
      var state = LoginThrottleState.empty;
      const now = 1000000;
      state = recordLoginFailure(state, now);
      state = recordLoginFailure(state, now);
      expect(loginThrottleWaitSeconds(state, now), 0);
      state = recordLoginFailure(state, now);
      expect(loginThrottleWaitSeconds(state, now), 15);
      expect(loginThrottleWaitSeconds(state, now + 14000), 1);
      expect(loginThrottleWaitSeconds(state, now + 15000), 0);
      expect(
        forgetStaleThrottle(state, now + loginThrottleForgetMs + 1),
        LoginThrottleState.empty,
      );
    });

    test('المخزن: لكل بريد مُطبَّع، والنجاح يصفّر، والفاسد = لا خنق',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = LoginThrottleStore(SharedPreferences.getInstance());
      const now = 2000000;
      await store.saveFailure(' Teacher@Example.com ', now);
      await store.saveFailure('teacher@example.com', now);
      final third = await store.saveFailure('TEACHER@example.com', now);
      expect(third.failures, 3);
      expect(
        loginThrottleWaitSeconds(
          await store.stateFor('teacher@example.com', now),
          now,
        ),
        15,
      );
      await store.clear('teacher@example.com');
      expect(
        await store.stateFor('teacher@example.com', now),
        LoginThrottleState.empty,
      );

      SharedPreferences.setMockInitialValues({
        LoginThrottleStore.storageKey: 'not-json',
      });
      final corrupt = LoginThrottleStore(SharedPreferences.getInstance());
      expect(
        await corrupt.stateFor('a@b.co', now),
        LoginThrottleState.empty,
      );
    });
  });

  group('بوابة جوجل (fail-closed كما في الويب)', () {
    GoogleProviderGate gateWith(http.Response response) {
      return GoogleProviderGate(
        httpClient: MockClient((_) async => response),
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'anon',
      );
    }

    test('مفعّل صراحةً فقط يفتح الباب', () async {
      final on = gateWith(
        http.Response(
          jsonEncode({
            'external': {'google': true},
          }),
          200,
        ),
      );
      expect(await on.enabled(), isTrue);

      final off = gateWith(
        http.Response(
          jsonEncode({
            'external': {'google': false},
          }),
          200,
        ),
      );
      expect(await off.enabled(), isFalse);
    });

    test('رد غير سليم/جسم فاسد/بلا إعداد = مقفول', () async {
      expect(await gateWith(http.Response('{}', 500)).enabled(), isFalse);
      expect(await gateWith(http.Response('nope', 200)).enabled(), isFalse);
      final unconfigured = GoogleProviderGate(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        supabaseUrl: '',
        anonKey: '',
      );
      expect(await unconfigured.enabled(), isFalse);
    });

    test('الريبو: مزود مطفأ = خطأ مصمم بلا أي نداء بوابة', () async {
      final gateway = RecordingAuthGateway();
      final repo = AuthRepositoryImpl(
        gateway,
        _UnusedService(),
        googleGate: gateWith(
          http.Response(
            jsonEncode({
              'external': {'google': false},
            }),
            200,
          ),
        ),
      );
      expect(await repo.googleGateState(), GoogleGateState.unavailable);
      await expectLater(
        repo.signInWithGoogle(),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'auth_err_google_not_enabled',
          ),
        ),
      );
      expect(gateway.calls, isEmpty);
    });
  });

  group('شاشة الدخول', () {
    late FakeAuthRepository auth;
    final pinnedNow = DateTime(2026, 11, 28, 18, 30);

    setUpAll(() async {
      // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
      // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة
      // (بلوك FontLoader من test/screenshots_test.dart).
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
      auth = FakeAuthRepository();
      SharedPreferences.setMockInitialValues({});
    });

    Widget loginApp({bool dark = false}) {
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(path: '/login', builder: (_, __) => const LoginView()),
          GoRoute(
            path: '/home',
            builder: (_, __) => const Scaffold(body: Text('HOME-MARKER')),
          ),
        ],
      );
      return ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          supabaseConfiguredProvider.overrideWithValue(true),
          nowProvider.overrideWithValue(() => pinnedNow),
          themeModeProvider.overrideWith(
            (ref) => dark ? ThemeMode.dark : ThemeMode.light,
          ),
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
          darkTheme: AppTheme.dark(),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          routerConfig: router,
        ),
      );
    }

    testWidgets('بريد بصيغة باطلة: خطأ عربي بلا أي نداء للريبو',
        (tester) async {
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), 'abc');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.tap(find.text('دخول'));
      await tester.pump();
      expect(find.text('صيغة البريد الإلكتروني غير صحيحة.'), findsOneWidget);
      expect(auth.lastEmail, isNull);
    });

    testWidgets('جوجل غير مفعّل: زر معطّل + رسالة مصممة، لا خطأ خام',
        (tester) async {
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('الدخول بجوجل'), findsOneWidget);
      expect(
        find.textContaining('الدخول بجوجل مش مفعّل على المنصة لسه'),
        findsOneWidget,
      );
      await tester.tap(find.text('الدخول بجوجل'));
      await tester.pump();
      expect(auth.googleCalls, 0);
    });

    testWidgets('زر تبديل المظهر أعلى الشاشة يقلب الثيم', (tester) async {
      await tester.pumpWidget(loginApp());
      await tester.pump();
      expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.dark_mode_outlined));
      await tester.pump();
      // MaterialApp.router في الاختبار بثيم ثابت؛ الإشارة هي تغيّر
      // المزوّد — يُقرأ من عنصر الشاشة نفسه.
      final context = tester.element(find.byType(LoginView));
      final container = ProviderScope.containerOf(context);
      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    testWidgets('بريد غير مؤكد: زر إدخال كود التأكيد يظهر بعد الخطأ فقط',
        (tester) async {
      auth.signInError = const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'auth_email_not_confirmed',
      );
      await tester.pumpWidget(loginApp());
      await tester.pump();
      expect(find.text('إدخال كود التأكيد'), findsNothing);
      await tester.enterText(find.byType(TextField).at(0), 't@mister.app');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.tap(find.text('دخول'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('إدخال كود التأكيد'), findsOneWidget);
      expect(find.textContaining('اكتب كود التأكيد'), findsOneWidget);
    });

    testWidgets('خنق: بعد 3 فشل تُحجب المحاولة قبل الشبكة بعدّاد',
        (tester) async {
      auth.signInError = const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'auth_invalid_credentials',
      );
      await tester.pumpWidget(loginApp());
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), 't@mister.app');
      await tester.enterText(find.byType(TextField).at(1), 'wrong-pass');
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('دخول'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      // المحاولة الرابعة محجوبة محليًا: رسالة الخنق بعدّاد 15 ثانية
      // والريبو لم يُستدعَ من جديد (lastEmail لا يُضبط إلا عند نجاح؛
      // الإشارة الحاسمة هي رسالة الخنق نفسها).
      await tester.tap(find.text('دخول'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('محاولات دخول فاشلة كتير'), findsOneWidget);
      expect(find.textContaining('15'), findsWidgets);
    });

    for (final dark in [false, true]) {
      final suffix = dark ? 'dark' : 'light';
      testWidgets('ذهبية شاشة الدخول 375px ($suffix)', (tester) async {
        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(loginApp(dark: dark));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await expectLater(
          find.byType(LoginView),
          matchesGoldenFile('goldens/parity_login_$suffix.png'),
        );
      });
    }
  });
}

/// خدمة لا تُستدعى في اختبار بوابة جوجل.
class _UnusedService implements SupabaseService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('لا تُستدعى هنا');
}
