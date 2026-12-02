import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// لقطات F3-T7: لوحة أدمن المنصة + شاشة الرفض + مدير مساحة
/// العمل — من الودجت الحقيقية على بيانات Fake (حالة الديمو) —
/// 375px × فاتح/داكن، عربي RTL (نفس هارنس لقطات F3-T12).
/// التوليد: `flutter test --update-goldens test/f3t7_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) — فلا
/// تتعفّن اللقطات بانزياح التاريخ.
void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة
    // (نفس هارنس screenshots_test.dart — بدونه اللقطات توفو).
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

  Widget harness(
    Widget child, {
    required bool dark,
    FakePlatformAdminRepository? repo,
  }) {
    return ProviderScope(
      overrides: [
        platformAdminRepositoryProvider
            .overrideWithValue(repo ?? FakePlatformAdminRepository()),
        authGatewayProvider
            .overrideWithValue(FakeAuthGateway(currentUserId: 'admin-uid')),
        nowProvider.overrideWithValue(() => pinnedNow),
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

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen, {
    required bool dark,
    FakePlatformAdminRepository? repo,
  }) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(harness(screen, dark: dark, repo: repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump();
    await expectLater(
      find.byWidget(screen),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  group('F3-T7 — أدمن المنصة', () {
    testWidgets('اللوحة — فاتح', (tester) async {
      await shot(
        tester,
        'f3t7_admin_panel_light',
        const PlatformAdminView(),
        dark: false,
      );
    });

    testWidgets('اللوحة — داكن', (tester) async {
      await shot(
        tester,
        'f3t7_admin_panel_dark',
        const PlatformAdminView(),
        dark: true,
      );
    });

    testWidgets('الرفض — فاتح', (tester) async {
      await shot(
        tester,
        'f3t7_admin_denied_light',
        const PlatformAdminView(),
        dark: false,
        repo: FakePlatformAdminRepository(isAdmin: false),
      );
    });

    testWidgets('مدير مساحة العمل — فاتح', (tester) async {
      await shot(
        tester,
        'f3t7_workspace_manager_light',
        const WorkspaceManagerView(teacherId: 't1'),
        dark: false,
      );
    });

    testWidgets('مدير مساحة العمل — داكن', (tester) async {
      await shot(
        tester,
        'f3t7_workspace_manager_dark',
        const WorkspaceManagerView(teacherId: 't1'),
        dark: true,
      );
    });
  });
}
