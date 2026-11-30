// لقطات F3-T10 — إدارة الفريق (عقود v3.6 §9-8).
//
// ‏375px × فاتح/داكن، عربي RTL، على الوهمي `FakeTeamRepository`
// (عضو + معلّقة، حدود 2 من 5). بلوك FontLoader منسوخ حرفيًا من
// `test/screenshots_test.dart` — من دونه تطلع الذهبيات توفو
// والاختبارات تعدي بصمت.
// التوليد: `flutter test --update-goldens test/f3t10_screenshots_test.dart`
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
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/ui/team_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

List<Override> _overrides({FakeTeamRepository? team}) => [
      teamRepositoryProvider.overrideWithValue(team ?? FakeTeamRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  List<Override> extraOverrides = const [],
}) {
  return ProviderScope(
    overrides: [..._overrides(), ...extraOverrides],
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

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required bool dark,
  required int settleMs,
  double height = 812,
  List<Override> extraOverrides = const [],
}) async {
  _phoneSize(tester, height: height);
  await tester.pumpWidget(
    _harness(screen, dark: dark, extraOverrides: extraOverrides),
  );
  await tester.pump(Duration(milliseconds: settleMs));
  await tester.pump();
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  // مرساة زمنية ثابتة للقطات (سبت 2026-11-28 18:30 — نفس
  // مرساة `test/screenshots_test.dart`).
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة.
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

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    // الشاشة المحمّلة أطول من منفذ 812 — لقطة بارتفاع 1500 حتى
    // تظهر كل الأقسام (دعوتان + معلّقة + عضو) في لقطة واحدة.
    testWidgets('لقطة الفريق ($suffix)', (tester) async {
      await _shot(
        tester,
        'f3t10_team_$suffix',
        const TeamView(),
        dark: dark,
        settleMs: 600,
        height: 1500,
        extraOverrides: [nowProvider.overrideWithValue(() => pinnedNow)],
      );
    });

    testWidgets('لقطة الفريق — فراغ ($suffix)', (tester) async {
      await _shot(
        tester,
        'f3t10_team_empty_$suffix',
        const TeamView(),
        dark: dark,
        settleMs: 600,
        extraOverrides: [
          teamRepositoryProvider
              .overrideWithValue(FakeTeamRepository.empty()),
          nowProvider.overrideWithValue(() => pinnedNow),
        ],
      );
    });
  }
}
