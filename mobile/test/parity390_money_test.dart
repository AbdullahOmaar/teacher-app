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
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/finance/ui/money_month_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// مرساة «الآن» الثابتة: اللقطة المالية اتُّخذت يوم 2026-12-12، وتثبيت
/// الساعة على نفس اليوم يمنع تعفّن «النهاردة» والتاريخ مع مرور الأيام
/// (نفس سابقة `FakeDatabase.nowFn` في لقطات F2-T2).
final DateTime _pinnedNow = DateTime(2026, 12, 12, 18, 30);

/// قياس شاشات المالية الأربع على ٣٩٠×٨٤٤ — مرآة مسارات الويب
/// `/money` · `/money/month` · `/money/day` · `/money/ledger`.
Widget _harness(Widget child) {
  return ProviderScope(
    overrides: [
      moneyRepositoryProvider.overrideWithValue(FakeMoneyRepository()),
      // «النهاردة» في money_day_view_model تُقرأ من nowProvider — ثبّتها.
      nowProvider.overrideWithValue(() => _pinnedNow),
      // بوابة المالك في money_shared.dart تحتاج مستودع المدرس وجلسة الدخول:
      // ownerUserId == currentUserId حتى تُفتح الشاشات للمالك بدل قفل/خطأ.
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      // دفتر السنتر يقرأ قائمة الطلبة ضمن التحميل.
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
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
      home: child,
    ),
  );
}

Future<void> _shoot(
  WidgetTester tester,
  Widget view,
  String golden,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_harness(view));
  // بعض الشاشات فيها مؤقتات/تحميل مستمر — pump محدود بدل انتظار الاستقرار.
  await tester.pump();
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await expectLater(find.byType(view.runtimeType), matchesGoldenFile(golden));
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
    // أيقونات lucide (شريحة مجموعة أيقونات الويب) — خط من الحزمة.
    final lucideLoader = FontLoader('packages/flutter_lucide/lucide')
      ..addFont(rootBundle.load('packages/flutter_lucide/lib/fonts/lucide.ttf'));
    await lucideLoader.load();
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  testWidgets('٣٩٠×٨٤٤ — /money', (tester) async {
    await _shoot(
      tester,
      const MoneyIndexView(),
      'goldens/parity390_money_index_light.png',
    );
  });

  testWidgets('٣٩٠×٨٤٤ — /money/month', (tester) async {
    await _shoot(
      tester,
      const MoneyMonthView(),
      'goldens/parity390_money_month_light.png',
    );
  });

  testWidgets('٣٩٠×٨٤٤ — /money/day', (tester) async {
    await _shoot(
      tester,
      const MoneyDayView(),
      'goldens/parity390_money_day_light.png',
    );
  });

  testWidgets('٣٩٠×٨٤٤ — /money/ledger', (tester) async {
    await _shoot(
      tester,
      const MoneyLedgerView(),
      'goldens/parity390_money_ledger_light.png',
    );
  });
}
