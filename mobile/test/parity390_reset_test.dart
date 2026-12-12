import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/router/app_router.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/domain/recovery_link.dart';
import 'package:mister/features/auth/ui/login_view.dart';
import 'package:mister/features/auth/ui/reset_password_view.dart';
import 'package:mister/features/notfound/ui/not_found_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'f1t5_login_attendance_fakes.dart';

/// مزامنة الويب 2026-12-10 — شاشة /reset-password (كود + رابط
/// ملصوق + تعيين كلمة جديدة) و404 المصممة، على الوهميات بنفس
/// واجهات العقد وبلا أي خادم. الذهبيات 375px عربي RTL.
Widget _harness(
  Widget child,
  FakeAuthRepository auth, {
  bool dark = false,
}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      supabaseConfiguredProvider.overrideWithValue(true),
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
      home: child,
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// تجاوز مهلة تجهيز الشاشة (2.5ث — نفس مهلة الويب لالتقاط الجلسة).
Future<void> _prepared(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 2600));
  await tester.pump();
}

void main() {
  setUpAll(() async {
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

  group('تحليل رابط الاستعادة الملصوق (نقي)', () {
    test('implicit: زوج التوكنات في المقطع', () {
      final target = parseRecoveryLink(
        'https://x.example/reset-password#access_token=aaa&refresh_token=bbb&type=recovery',
      );
      expect(target, isA<RecoveryLinkSession>());
      expect((target as RecoveryLinkSession).refreshToken, 'bbb');
    });

    test('PKCE: كود في الاستعلام، وبلا مخطط يُقبل', () {
      expect(
        parseRecoveryLink('x.example/reset-password?code=xyz'),
        isA<RecoveryLinkCode>(),
      );
    });

    test('خطأ صريح/فراغ/نص بلا مضيف = غير صالح', () {
      expect(
        parseRecoveryLink(
          'https://x.example/reset-password#error=access_denied&error_description=expired',
        ),
        isA<RecoveryLinkInvalid>(),
      );
      expect(parseRecoveryLink('   '), isA<RecoveryLinkInvalid>());
      expect(parseRecoveryLink('مش رابط'), isA<RecoveryLinkInvalid>());
      expect(
        parseRecoveryLink('https://x.example/reset-password'),
        isA<RecoveryLinkInvalid>(),
      );
    });

    test('فحص البريد بمفاتيح الويب', () {
      expect(validateEmailFieldKey(' '), 'auth_err_email_required');
      expect(validateEmailFieldKey('nope'), 'auth_auth_api_invalid_email');
      expect(validateEmailFieldKey('a@b.co'), isNull);
    });
  });

  group('حارس الجلسة', () {
    test('غير مسجّل: /reset-password سطح عام يبقى', () {
      final guard = SessionGuard()..update(false);
      expect(guard.redirect('/reset-password'), isNull);
      expect(guard.redirect('/reset-password?email=a%40b.co'), isNull);
    });
  });

  group('شاشة الاستعادة', () {
    late FakeAuthRepository auth;
    setUp(() => auth = FakeAuthRepository());

    testWidgets('بلا بريد محمول: طلب كود — بريد خاطئ ثم صحيح ← إدخال الكود',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(_harness(const ResetPasswordView(), auth));
      await tester.pump();
      expect(find.text('بنجهّز الصفحة…'), findsOneWidget);
      await _prepared(tester);
      expect(find.text('إرسال كود الاستعادة'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'nope');
      await tester.tap(find.text('إرسال كود الاستعادة'));
      await tester.pump();
      expect(find.text('صيغة البريد الإلكتروني غير صحيحة.'), findsOneWidget);
      expect(auth.lastResetEmail, isNull);

      await tester.enterText(find.byType(TextField).first, 'a@b.co');
      await tester.tap(find.text('إرسال كود الاستعادة'));
      await tester.pump();
      await tester.pump();
      expect(auth.lastResetEmail, 'a@b.co');
      expect(find.text('تأكيد الكود'), findsOneWidget);
      expect(find.text('a@b.co'), findsOneWidget);
    });

    testWidgets('بريد محمول: كود ← كلمة جديدة (قصيرة/مختلفة) ← نجاح',
        (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(const ResetPasswordView(carriedEmail: 'a@b.co'), auth),
      );
      await _prepared(tester);
      expect(find.text('تأكيد الكود'), findsOneWidget);

      // كود ناقص = خطأ طول مصمم بلا نداء.
      await tester.enterText(find.byType(TextField).first, '123');
      await tester.tap(find.text('تأكيد الكود'));
      await tester.pump();
      expect(find.text('اكتب الكود كاملاً (6 أرقام).'), findsOneWidget);
      expect(auth.lastRecoveryCode, isNull);

      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.tap(find.text('تأكيد الكود'));
      await tester.pump();
      await tester.pump();
      expect(auth.lastRecoveryCode, '123456');
      expect(find.text('حفظ كلمة المرور'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'short');
      await tester.enterText(find.byType(TextField).at(1), 'short');
      await tester.tap(find.text('حفظ كلمة المرور'));
      await tester.pump();
      expect(
        find.text('كلمة المرور قصيرة — لازم 8 أحرف على الأقل.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).at(0), 'long-enough-1');
      await tester.enterText(find.byType(TextField).at(1), 'long-enough-2');
      await tester.tap(find.text('حفظ كلمة المرور'));
      await tester.pump();
      expect(
        find.text('كلمة المرور وتأكيدها مش متطابقين.'),
        findsOneWidget,
      );
      expect(auth.lastNewPassword, isNull);

      await tester.enterText(find.byType(TextField).at(1), 'long-enough-1');
      await tester.tap(find.text('حفظ كلمة المرور'));
      await tester.pump();
      await tester.pump();
      expect(auth.lastNewPassword, 'long-enough-1');
      expect(find.text('تم تعيين كلمة المرور الجديدة بنجاح.'), findsOneWidget);
      expect(find.text('متابعة للتطبيق'), findsOneWidget);
    });

    testWidgets('كود خاطئ: خطأ مصمم ويبقى في خطوة الكود', (tester) async {
      _phoneSize(tester);
      auth.recoveryCodeError = const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'auth_err_otp_invalid',
      );
      await tester.pumpWidget(
        _harness(const ResetPasswordView(carriedEmail: 'a@b.co'), auth),
      );
      await _prepared(tester);
      await tester.enterText(find.byType(TextField).first, '000000');
      await tester.tap(find.text('تأكيد الكود'));
      await tester.pump();
      await tester.pump();
      expect(find.text('الكود غير صحيح — راجعه وحاول تاني.'), findsOneWidget);
      expect(find.text('تأكيد الكود'), findsOneWidget);
    });

    testWidgets('رابط ملصوق غير صالح: رسالة الرابط المصممة', (tester) async {
      _phoneSize(tester);
      auth.adoptLinkError = const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'auth_reset_link_invalid',
      );
      await tester.pumpWidget(
        _harness(const ResetPasswordView(carriedEmail: 'a@b.co'), auth),
      );
      await _prepared(tester);
      await tester.enterText(find.byType(TextField).at(1), 'https://x.example/');
      await tester.pump();
      await tester.tap(find.text('افتحه'));
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('اطلب رابط استعادة جديد من هنا'),
        findsOneWidget,
      );
    });

    testWidgets('جلسة قائمة أصلًا: نموذج كلمة جديدة مباشرة بعد التجهيز',
        (tester) async {
      _phoneSize(tester);
      auth.signedIn = true;
      await tester.pumpWidget(_harness(const ResetPasswordView(), auth));
      await _prepared(tester);
      expect(find.text('حفظ كلمة المرور'), findsOneWidget);
    });

    testWidgets('هبوط رابط منتهٍ: بانر مصمم فوق طلب الكود', (tester) async {
      _phoneSize(tester);
      await tester.pumpWidget(
        _harness(const ResetPasswordView(linkError: true), auth),
      );
      await _prepared(tester);
      expect(
        find.textContaining('اطلب رابط استعادة جديد من هنا'),
        findsOneWidget,
      );
      expect(find.text('إرسال كود الاستعادة'), findsOneWidget);
    });

    testWidgets('الدخول: نسيت كلمة المرور ← شاشة الاستعادة بالبريد محمولًا',
        (tester) async {
      _phoneSize(tester);
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(path: '/login', builder: (_, __) => const LoginView()),
          GoRoute(
            path: '/reset-password',
            builder: (_, state) => ResetPasswordView(
              carriedEmail: state.uri.queryParameters['email'] ?? '',
            ),
          ),
        ],
      );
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
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'a@b.co');
      await tester.tap(find.text('نسيت كلمة المرور؟'));
      await tester.pump();
      await tester.pump();
      expect(auth.lastResetEmail, 'a@b.co');
      expect(find.text('تعيين كلمة مرور جديدة'), findsOneWidget);
      await _prepared(tester);
      expect(find.text('تأكيد الكود'), findsOneWidget);
    });
  });

  group('404', () {
    testWidgets('مسار مجهول في الراوتر الحقيقي ← شاشة مصممة', (tester) async {
      _phoneSize(tester);
      final auth = FakeAuthRepository();
      final router = createAppRouter(SessionGuard());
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
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      router.go('/no-such-page');
      await tester.pump();
      await tester.pump();
      expect(find.byType(NotFoundView), findsOneWidget);
      expect(find.text('الصفحة دي مش في الدفتر'), findsOneWidget);
      expect(find.text('الرجوع للرئيسية'), findsOneWidget);
    });
  });

  group('ذهبيات 375px', () {
    for (final dark in [false, true]) {
      final suffix = dark ? 'dark' : 'light';

      testWidgets('استعادة — إدخال الكود ($suffix)', (tester) async {
        _phoneSize(tester);
        final auth = FakeAuthRepository();
        await tester.pumpWidget(
          _harness(
            const ResetPasswordView(carriedEmail: 'a@b.co'),
            auth,
            dark: dark,
          ),
        );
        await _prepared(tester);
        await expectLater(
          find.byType(ResetPasswordView),
          matchesGoldenFile('goldens/parity390_reset_code_$suffix.png'),
        );
      });

      testWidgets('404 ($suffix)', (tester) async {
        _phoneSize(tester);
        final auth = FakeAuthRepository();
        await tester.pumpWidget(
          _harness(const NotFoundView(), auth, dark: dark),
        );
        await tester.pump();
        await expectLater(
          find.byType(NotFoundView),
          matchesGoldenFile('goldens/parity390_not_found_$suffix.png'),
        );
      });
    }

    testWidgets('استعادة — كلمة جديدة (light)', (tester) async {
      _phoneSize(tester);
      final auth = FakeAuthRepository()..signedIn = true;
      await tester.pumpWidget(_harness(const ResetPasswordView(), auth));
      await _prepared(tester);
      await expectLater(
        find.byType(ResetPasswordView),
        matchesGoldenFile('goldens/parity390_reset_set_password_light.png'),
      );
    });
  });
}
