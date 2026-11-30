import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/assistant/data/fake_assistant_service.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/ui/assistant_key_view.dart';
import 'package:mister/features/assistant/ui/assistant_view.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// لقطات F3-T2: شات فارغ + بطاقة اقتراح + شاشة المفتاح — من
/// الودجت الحقيقية على بيانات Fake — 375px × فاتح/داكن، عربي RTL
/// (نفس هارنس لقطات فيز 1/F2-T2/F2-T3/F2-T4/F2-T6).
/// التوليد: `flutter test --update-goldens test/f3t2_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) + تاريخ
/// انتهاء الاقتراح الثابت في الـfixture — فلا تتعفّن اللقطات.
/// لقطة الديمو (`f3t2_key_screen_demo_*`) أضيفت مع لمسة ما بعد
/// دمج #160 (ملاحظة «قراءة فقط» للديمو في شاشة المفتاح).
List<Override> _fakeOverrides(
  FakeAssistantService service, {
  AuthGateway? gateway,
}) => [
      assistantServiceProvider.overrideWithValue(service),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(gateway ?? FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  required FakeAssistantService service,
  AuthGateway? gateway,
}) {
  return ProviderScope(
    overrides: _fakeOverrides(service, gateway: gateway),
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
  required FakeAssistantService service,
  AuthGateway? gateway,
  Future<void> Function(WidgetTester tester)? interact,
}) async {
  _phoneSize(tester);
  await tester.pumpWidget(
    _harness(screen, dark: dark, service: service, gateway: gateway),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
  if (interact != null) {
    await interact(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump();
  }
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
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

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('f3t2 chat empty $suffix', (tester) async {
      await _shot(
        tester,
        'f3t2_chat_empty_$suffix',
        const AssistantView(),
        dark: dark,
        service: FakeAssistantService(),
      );
    });

    testWidgets('f3t2 chat proposal $suffix', (tester) async {
      await _shot(
        tester,
        'f3t2_chat_proposal_$suffix',
        const AssistantView(),
        dark: dark,
        service: FakeAssistantService(
          reply: const AssistantProposed(
            runId: 'run-golden',
            tool: 'add_student',
            payload: {
              'name': 'أحمد',
              'group_id': 'g1',
              'phone': '0100',
              'grade': '3',
            },
            payloadHash: 'hash-golden',
            expiresAt: '2026-11-29T10:00:00Z',
          ),
        ),
        interact: (tester) async {
          await tester.enterText(find.byType(TextField), 'أضف طالب أحمد');
          await tester.pump();
          await tester.tap(find.byIcon(Icons.send));
        },
      );
    });

    testWidgets('f3t2 key screen $suffix', (tester) async {
      await _shot(
        tester,
        'f3t2_key_screen_$suffix',
        const AssistantKeyView(),
        dark: dark,
        service: FakeAssistantService(),
      );
    });

    testWidgets('f3t2 key screen demo $suffix', (tester) async {
      await _shot(
        tester,
        'f3t2_key_screen_demo_$suffix',
        const AssistantKeyView(),
        dark: dark,
        service: FakeAssistantService(),
        gateway: FakeAuthGateway(
          currentUserEmail: 'demo@teacher-app.com',
        ),
      );
    });
  }
}
