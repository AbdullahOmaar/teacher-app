import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/router/app_router.dart';
import 'package:mister/core/router/session_guard.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/core/widgets/mascot_image.dart';
import 'package:mister/features/settings/ui/settings_brand_view.dart';
import 'package:mister/features/settings/ui/settings_mascot_view.dart';
import 'package:mister/features/settings/ui/settings_delete_account_view.dart';
import 'package:mister/features/settings/ui/settings_print_font_view.dart';
import 'package:mister/features/settings/ui/advanced_settings_view.dart'
    show deleteEntryVisibleProvider;
import 'package:mister/l10n/app_localizations.dart';

/// `/settings/print-font` جوّه قشرة التطبيق، على ٣٩٠×٨٤٤ وبالثيم
/// الغامق — نفس حالة الويب المقاس عليه.
Widget _app(
  WidgetTester tester,
  String location, {
  List<Override> overrides = const [],
}) {
  final guard = SessionGuard()..update(true);
  final router = createAppRouter(guard, initialLocation: location);
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      ...overrides,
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
      theme: AppTheme.dark(),
      routerConfig: router,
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

  testWidgets('هوية السنتر على ٣٩٠×٨٤٤ جوّه الشل', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(tester, '/settings/brand'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SettingsBrandView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_settings_brand_dark.png'),
    );
  });

  testWidgets('الماسكوت دُفّي على ٣٩٠×٨٤٤ جوّه الشل', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(tester, '/settings/mascot'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SettingsMascotView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    // صور دُفّي أصول webp — لازم تُفكّ داخل runAsync قبل اللقطة،
    // وإلا الخلايا تطلع فاضية في بيئة الاختبار.
    await tester.runAsync(() async {
      final context = tester.element(find.byType(SettingsMascotView));
      await precacheImage(const AssetImage('assets/mascot/welcome.webp'), context);
      for (final pose in MascotPose.values) {
        await precacheImage(AssetImage('assets/mascot/${pose.name}.webp'), context);
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_settings_mascot_dark.png'),
    );
  });

  testWidgets('خط طباعة المستندات على ٣٩٠×٨٤٤ جوّه الشل', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(tester, '/settings/print-font'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SettingsPrintFontView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_settings_print_font_dark.png'),
    );
  });

  testWidgets('حذف الحساب على ٣٩٠×٨٤٤ جوّه الشل', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        tester,
        '/settings/delete-account',
        overrides: [deleteEntryVisibleProvider.overrideWith((ref) async => true)],
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SettingsDeleteAccountView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/parity390_settings_delete_account_dark.png'),
    );
  });
}
