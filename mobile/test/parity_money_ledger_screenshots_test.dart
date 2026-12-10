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
import 'package:mister/features/finance/data/fake_money_repository.dart';
import 'package:mister/features/finance/ui/ledger_audit_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// لقطة دفتر السنتر والخزنة — 375px × فاتح/داكن، عربي RTL،
/// الساعة مثبّتة (سبت 2026-11-28 18:30).
/// التوليد: `flutter test --update-goldens
/// test/parity_money_ledger_screenshots_test.dart`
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
    testWidgets('لقطة دفتر السنتر والخزنة ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentTeacherIdProvider
                .overrideWith((ref) async => FakeDatabase.teacherId),
            teacherRepositoryProvider
                .overrideWithValue(FakeTeacherRepository()),
            authGatewayProvider.overrideWithValue(FakeAuthGateway()),
            moneyRepositoryProvider.overrideWithValue(FakeMoneyRepository()),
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
            home: const LedgerAuditView(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      // تشغيل التدقيق حتى تظهر نتيجته في اللقطة.
      await tester.tap(find.text('دقّق اليوم'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      await expectLater(
        find.byType(LedgerAuditView),
        matchesGoldenFile('goldens/parity_money_ledger_$suffix.png'),
      );
    });
  }
}
