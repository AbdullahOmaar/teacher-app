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
import 'package:mister/features/new_features/data/fake_new_features_service.dart';
import 'package:mister/features/new_features/data/new_features_service.dart';
import 'package:mister/features/support/data/fake_support_repository.dart';
import 'package:mister/features/support/data/support_repository.dart';
import 'package:mister/features/support/ui/announcements_view.dart';
import 'package:mister/features/support/ui/support_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// لقطات F3-T8: إعلانات المنصة + الدعم (نموذج/قائمة/قريبًا) — من
/// الودجت الحقيقية على بيانات Fake — 375px × فاتح/داكن، عربي RTL
/// (نفس هارنس لقطات F3-T5 — بلوك FontLoader حرفيًا؛ بدونه
/// اللقطات توفو).
/// التوليد: `flutter test --update-goldens test/f3t8_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) — فلا
/// تتعفّن اللقطات بانزياح التاريخ.
List<Override> _fakeOverrides({
  SupportRepository? support,
  NewFeaturesService? features,
}) =>
    [
      supportRepositoryProvider.overrideWithValue(
        support ?? FakeSupportRepository(),
      ),
      newFeaturesServiceProvider.overrideWithValue(
        features ?? FakeNewFeaturesService(),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(
  Widget child, {
  required bool dark,
  SupportRepository? support,
  NewFeaturesService? features,
}) {
  return ProviderScope(
    overrides: _fakeOverrides(support: support, features: features),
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
  SupportRepository? support,
  NewFeaturesService? features,
}) async {
  _phoneSize(tester);
  await tester.pumpWidget(
    _harness(screen, dark: dark, support: support, features: features),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
  await expectLater(
    find.byWidget(screen),
    matchesGoldenFile('goldens/$name.png'),
  );
}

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

  group('F3-T8 — إعلانات المنصة والدعم', () {
    testWidgets('قائمة الإعلانات — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t8_announcements_light',
        const AnnouncementsView(),
        dark: false,
      );
    });

    testWidgets('قائمة الإعلانات — داكن', (tester) async {
      await _shot(
        tester,
        'f3t8_announcements_dark',
        const AnnouncementsView(),
        dark: true,
      );
    });

    testWidgets('قائمة الإعلانات — قريبًا (0065 غائبة) — فاتح',
        (tester) async {
      await _shot(
        tester,
        'f3t8_announcements_coming_soon_light',
        const AnnouncementsView(),
        dark: false,
        support: FakeSupportRepository(comingSoon: true),
      );
    });

    testWidgets('صفحة الدعم — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t8_support_light',
        const SupportView(),
        dark: false,
      );
    });

    testWidgets('صفحة الدعم — داكن', (tester) async {
      await _shot(
        tester,
        'f3t8_support_dark',
        const SupportView(),
        dark: true,
      );
    });

    testWidgets('صفحة الدعم — قريبًا (0065 غائبة) — فاتح', (tester) async {
      await _shot(
        tester,
        'f3t8_support_coming_soon_light',
        const SupportView(),
        dark: false,
        support: FakeSupportRepository(comingSoon: true),
      );
    });
  });
}
