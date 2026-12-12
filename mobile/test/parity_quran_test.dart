import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/quran/ui/quran_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// «الحفظ والقرآن» (مزامنة الويب 2026-12-10): السطح كله صفحة
/// تشويق «قريبًا» مصممة من القاموس — شارة ولمحة عمّا يأتي
/// (حفظ/تسميع/متابعة) — لا خطأ خام ولا عناصر تحكم ميتة (قاعدة
/// الأسطح النايمة 2026-11-26)، مرآة اختبارات `QuranPage.test.tsx`.
Widget _harness({required bool dark}) {
  return MaterialApp(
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
    home: const QuranView(),
  );
}

void main() {
  setUpAll(() async {
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة
    // (بلوك FontLoader منسوخ من test/screenshots_test.dart).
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

  testWidgets('يعرض حالة «قريبًا» المصممة من القاموس', (tester) async {
    tester.view.physicalSize = const Size(375, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(dark: false));
    await tester.pump();
    expect(find.text('الحفظ والقرآن قريباً'), findsOneWidget);
    expect(
      find.text(
        'قسم مخصص لمتابعة حفظ القرآن الكريم لطلابك — الحفظ والمراجعة والتسميع.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('جاي قريب'), findsOneWidget);
  });

  testWidgets('يعرض التشويق: الشارة واللمحات الثلاث (عرض فقط)', (tester) async {
    tester.view.physicalSize = const Size(375, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(dark: false));
    await tester.pump();
    expect(find.text('قريباً'), findsOneWidget);
    expect(find.text('اللي جاي في القسم'), findsOneWidget);
    expect(find.text('خطط الحفظ'), findsOneWidget);
    expect(find.text('التسميع والتلاوة'), findsOneWidget);
    expect(find.text('متابعة التقدّم'), findsOneWidget);
  });

  testWidgets('بلا عناصر تحكم — سطح نايم لا يعد بشيء', (tester) async {
    await tester.pumpWidget(_harness(dark: false));
    await tester.pump();
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.byType(IconButton), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(InkWell), findsNothing);
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('لقطة الحفظ والقرآن 375px ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(dark: dark));
      await tester.pump();
      await expectLater(
        find.byType(QuranView),
        matchesGoldenFile('goldens/parity_quran_$suffix.png'),
      );
    });
  }
}
