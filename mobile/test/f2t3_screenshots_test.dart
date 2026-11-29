import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/analytics/data/fake_analytics_repository.dart';
import 'package:mister/features/analytics/ui/analytics_view.dart';
import 'package:mister/features/assistant/ui/assistant_view.dart';
import 'package:mister/features/feedback/ui/feedback_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/notifications/data/fake_notifications_repository.dart';
import 'package:mister/features/notifications/ui/notifications_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

/// لقطات F2-T3 الأربع من الودجت الحقيقية على بيانات Fake —
/// ‏375px × فاتح/داكن، عربي RTL (نفس هارنس لقطات فيز 1/F2-T2).
/// التوليد: `flutter test --update-goldens test/f2t3_screenshots_test.dart`
/// التحليلات بشهر مثبّت '2026-11-01'؛ والتنبيهات على مرساة
/// ‏`FakeDatabase.nowFn` (سبت 2026-11-28 18:30) فلا تتعفّن.
List<Override> _fakeOverrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      analyticsRepositoryProvider.overrideWithValue(FakeAnalyticsRepository()),
      notificationsRepositoryProvider
          .overrideWithValue(FakeNotificationsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child, {required bool dark}) {
  return ProviderScope(
    overrides: _fakeOverrides(),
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

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required bool dark,
  required int settleMs,
}) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(screen, dark: dark));
  await tester.pump(Duration(milliseconds: settleMs));
  await tester.pump();
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  setUpAll(() async {
    FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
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

    testWidgets('لقطة التحليلات F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_analytics_$suffix',
        const AnalyticsView(initialMonthStart: '2026-11-01'),
        dark: dark,
        settleMs: 1500,
      );
    });

    testWidgets('لقطة الإشعارات F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_notifications_$suffix',
        const NotificationsView(),
        dark: dark,
        settleMs: 1500,
      );
    });

    testWidgets('لقطة المساعد F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_assistant_$suffix',
        const AssistantView(),
        dark: dark,
        settleMs: 600,
      );
    });

    testWidgets('لقطة الملاحظات F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_feedback_$suffix',
        const FeedbackView(),
        dark: dark,
        settleMs: 600,
      );
    });
  }
}
