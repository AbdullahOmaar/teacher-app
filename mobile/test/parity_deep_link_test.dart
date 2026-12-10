// روابط عميقة + مدخل البوابة من الدخول (مزامنة فلاتر/ويب
// 2026-12-10): محلّل نقي بأشكال روابط الويب، حارس جلسة يترك
// الأسطح العامة، وورقة مدخل برابط ملصوق/حساب — وذهبيات 375px.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/router/deep_link.dart';
import 'package:mister/core/router/link_state_view.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/ui/portal_entry_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

void main() {
  group('parseDeepLink — أشكال روابط الويب', () {
    test('بوابة ولي أمر كاملة', () {
      final link = parseDeepLink(
        'https://teacher-app-prod.pages.dev/portal?student=abc-123&t=tok',
      );
      expect(link?.kind, DeepLinkKind.guardianPortal);
      expect(link?.location, '/portal-mode?role=guardian&student=abc-123&t=tok');
    });

    test('بوابة ولي أمر بمعرّف في المسار وtoken= بدل t=', () {
      final link = parseDeepLink('/portal/abc-123?token=tok');
      expect(link?.location, '/portal-mode?role=guardian&student=abc-123&t=tok');
    });

    test('بوابة طالب وامتحان وتعيين كلمة سر', () {
      expect(
        parseDeepLink('https://x.example/student-portal?t=tok')?.location,
        '/portal-mode?role=student&t=tok',
      );
      expect(
        parseDeepLink('https://x.example/exam?t=tok')?.location,
        '/exam/tok',
      );
      expect(
        parseDeepLink('https://x.example/reset-password?code=123456')
            ?.location,
        '/reset-password?code=123456',
      );
    });

    test('مخطط التطبيق ونص محيط حول الرابط', () {
      expect(
        parseDeepLink('mister://portal?student=s1&t=tok')?.kind,
        DeepLinkKind.guardianPortal,
      );
      expect(
        parseDeepLink('افتح بوابتك من هنا: https://x.example/exam?t=tok.')
            ?.location,
        '/exam/tok',
      );
    });

    test('مواقع داخلية مقبولة كما هي', () {
      expect(parseDeepLink('/exam/tok')?.location, '/exam/tok');
      expect(
        parseDeepLink('/portal-mode?role=student&t=tok')?.kind,
        DeepLinkKind.studentPortal,
      );
    });

    test('رابط ميت أو غريب = null (حالة مصممة عند المستدعي)', () {
      expect(parseDeepLink(''), isNull);
      expect(parseDeepLink('كلام بلا رابط'), isNull);
      expect(parseDeepLink('https://x.example/groups'), isNull);
      expect(parseDeepLink('javascript://portal?t=tok'), isNull);
    });

    test('امتحان بلا توكن يفتح حالته المصممة لا خطأ', () {
      expect(parseDeepLink('/exam')?.location, '/exam');
    });
  });

  group('SessionGuard — الأسطح العامة لا تُلمس', () {
    test('غير مسجّل: بوابات الويب العامة تمرّ، والخاص للدخول', () {
      final guard = SessionGuard()..update(false);
      expect(guard.redirect('/portal?student=s1&t=tok'), isNull);
      expect(guard.redirect('/portal/s1?t=tok'), isNull);
      expect(guard.redirect('/student-portal?t=tok'), isNull);
      expect(guard.redirect('/exam?t=tok'), isNull);
      expect(guard.redirect('/reset-password'), isNull);
      expect(guard.redirect('/home'), startsWith('/login'));
    });
  });

  group('ورقة مدخل البوابة', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // بلوك FontLoader منسوخ من test/screenshots_test.dart —
      // بلا خط حقيقي تمرّ الذهبيات بمربعات صامتة.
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

    Widget harness(Widget child, {bool dark = false}) {
      return ProviderScope(
        overrides: [
          // ساعة مثبّتة ضد تعفّن الذهبيات (سبت 2026-11-28 18:30).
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
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          routerConfig: GoRouter(
            initialLocation: '/login',
            routes: [
              GoRoute(path: '/login', builder: (_, __) => child),
              GoRoute(
                path: '/portal-mode',
                builder: (_, state) => Scaffold(
                  body: Text('portal:${state.uri.queryParameters['role']}'),
                ),
              ),
              GoRoute(
                path: '/exam/:token',
                builder: (_, state) => Scaffold(
                  body: Text('exam:${state.pathParameters['token']}'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    void phoneSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('رابط صالح ملصوق يفتح سطحه', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPortalEntrySheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'https://teacher-app-prod.pages.dev/exam?t=tok42',
      );
      await tester.tap(find.text('افتح الرابط'));
      await tester.pumpAndSettle();
      expect(find.text('exam:tok42'), findsOneWidget);
    });

    testWidgets('رابط غير صالح = رسالة مصممة في الحقل', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPortalEntrySheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'مش رابط خالص');
      await tester.tap(find.text('افتح الرابط'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('مش رابط بوابة أو امتحان صالح'),
        findsOneWidget,
      );
    });

    testWidgets('ذهبية ورقة المدخل 375px فاتح', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(
        harness(const Scaffold(body: PortalEntrySheet())),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await expectLater(
        find.byType(PortalEntrySheet),
        matchesGoldenFile('goldens/parity_portal_entry_light.png'),
      );
    });

    testWidgets('ذهبية 404 المصمم 375px فاتح', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(harness(const LinkNotFoundView()));
      await tester.pump(const Duration(milliseconds: 600));
      await expectLater(
        find.byType(LinkNotFoundView),
        matchesGoldenFile('goldens/parity_link_not_found_light.png'),
      );
    });
  });
}
