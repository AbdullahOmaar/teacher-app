import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/settings/ui/settings_about_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قياس «حول التطبيق» على ٣٩٠×٨٤٤ — مرآة `AboutPage` في الويب
/// (`CardPages.tsx`): عنوان الشاشة + اسم التطبيق `shell.appName`
/// + سطر الختم `common.versionStamp`.
/// قيم ختم البناء كما في نشر الويب المقاس عليه (`الإصدار 2.0.0 —
/// نُشر ١٣/١٢/٢٠٢٦، ١٠:٥٠ م`) — الشاشة تقرأ قيم البناء من نفس
/// المصدر (‏`--dart-define`)، وهنا نثبّتها للمقارنة.
const _webVersion = '2.0.0';
const _webBuiltAt = '2026-12-13T22:50:00+02:00';

Widget _harness({bool dark = false}) {
  return ProviderScope(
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
      // الشاشة الحقيقية لمسار `/settings/about` (مش القسم لوحده).
      home: const SettingsAboutView(version: _webVersion, builtAt: _webBuiltAt),
    ),
  );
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

  testWidgets('٣٩٠×٨٤٤ — حول التطبيق (غامق = نفس حالة الويب)', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_harness(dark: true));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/parity390_about_dark.png'),
    );
  });

  testWidgets('٣٩٠×٨٤٤ — حول التطبيق', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/parity390_about_light.png'),
    );
  });
}
