import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// لقطة F2-T4 لشاشة الإعدادات الكاملة من الودجت الحقيقية على
/// بيانات Fake — 375px × فاتح/داكن، عربي RTL (نفس هارنس لقطات
/// فيز 1/F2-T2/F2-T3).
/// التوليد: `flutter test --update-goldens test/f2t4_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) تثبّت
/// «آخر ملخص» في البذرة فلا تتعفّن اللقطة مع مرور الأيام.
List<Override> _fakeOverrides() => [
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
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

    testWidgets('لقطة الإعدادات الكاملة F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_settings_$suffix',
        const SettingsView(),
        dark: dark,
        settleMs: 1500,
      );
    });
  }
}
