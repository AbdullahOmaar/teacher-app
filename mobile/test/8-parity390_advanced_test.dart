import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/settings/ui/advanced_settings_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قياس «إعدادات متقدمة» على ٣٩٠×٨٤٤ بحسابين: مالك (منطقة الخطر)
/// وغير مالك (كارت «للمالك فقط») — مرآة `AdvancedPage` ownerOnly
/// في الويب.
Widget _harness({required bool owner}) {
  return ProviderScope(
    overrides: [
      deleteEntryVisibleProvider.overrideWith((ref) async => owner),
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
      theme: AppTheme.light(),
      home: const AdvancedSettingsView(),
    ),
  );
}

Future<void> _setSize(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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

  testWidgets('٣٩٠×٨٤٤ — إعدادات متقدمة، مالك', (tester) async {
    await _setSize(tester);
    await tester.pumpWidget(_harness(owner: true));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdvancedSettingsView),
      matchesGoldenFile('goldens/parity390_advanced_owner_light.png'),
    );
  });

  testWidgets('٣٩٠×٨٤٤ — إعدادات متقدمة، غير مالك', (tester) async {
    await _setSize(tester);
    await tester.pumpWidget(_harness(owner: false));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdvancedSettingsView),
      matchesGoldenFile('goldens/parity390_advanced_owner_only_light.png'),
    );
  });
}
