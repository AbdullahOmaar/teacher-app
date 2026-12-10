// لقطات شاشات المال الأربع عند 375px × فاتح/داكن — بيانات Fake
// مثبّتة على سبت 2026-11-28 18:30 حتى لا تتعفن الذهبيات.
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
import 'package:mister/features/finance/ui/money_day_view.dart';
import 'package:mister/features/finance/ui/money_index_view.dart';
import 'package:mister/features/finance/ui/money_ledger_view.dart';
import 'package:mister/features/finance/ui/money_month_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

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

  Widget harness(Widget child, {required bool dark}) {
    return ProviderScope(
      overrides: [
        currentTeacherIdProvider
            .overrideWith((ref) async => FakeDatabase.teacherId),
        teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
        authGatewayProvider.overrideWithValue(FakeAuthGateway()),
        moneyRepositoryProvider.overrideWithValue(FakeMoneyRepository()),
        studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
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
  }) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(harness(screen, dark: dark));
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump();
    await expectLater(
      find.byWidget(screen),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('لقطة فهرس المال ($suffix)', (tester) async {
      await shot(
        tester,
        'money_index_$suffix',
        const MoneyIndexView(),
        dark: dark,
      );
    });

    testWidgets('لقطة مال الشهر ($suffix)', (tester) async {
      await shot(
        tester,
        'money_month_$suffix',
        const MoneyMonthView(),
        dark: dark,
      );
    });

    testWidgets('لقطة مال اليوم ($suffix)', (tester) async {
      await shot(
        tester,
        'money_day_$suffix',
        const MoneyDayView(),
        dark: dark,
      );
    });

    testWidgets('لقطة دفتر السنتر ($suffix)', (tester) async {
      await shot(
        tester,
        'money_ledger_$suffix',
        const MoneyLedgerView(),
        dark: dark,
      );
    });
  }
}
