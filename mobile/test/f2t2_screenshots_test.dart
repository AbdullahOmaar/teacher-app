import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/activity/data/fake_activity_repository.dart';
import 'package:mister/features/activity/ui/activity_view.dart';
import 'package:mister/features/atrisk/data/fake_at_risk_repository.dart';
import 'package:mister/features/atrisk/ui/atrisk_view.dart';
import 'package:mister/features/grades/data/fake_grades_repository.dart';
import 'package:mister/features/grades/ui/grades_list_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/homework/data/fake_homework_repository.dart';
import 'package:mister/features/homework/ui/homework_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

/// لقطات F2-T2 الأربع من الودجت الحقيقية على بيانات Fake —
/// ‏375px × فاتح/داكن، عربي RTL (نفس هارنس لقطات فيز 1).
/// التوليد: `flutter test --update-goldens test/f2t2_screenshots_test.dart`
List<Override> _fakeOverrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      homeworkRepositoryProvider.overrideWithValue(FakeHomeworkRepository()),
      gradesRepositoryProvider.overrideWithValue(FakeGradesRepository()),
      atRiskRepositoryProvider.overrideWithValue(FakeAtRiskRepository()),
      activityRepositoryProvider.overrideWithValue(FakeActivityRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      // نفس مرساة FakeDatabase.nowFn المثبّتة في setUpAll — تقسيم
      // حصص الواجبات ماضيًا/قادمة يقرأ nowProvider فلا يتعفّن مع الأيام.
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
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
  // مرساة «الآن» — سبت 2026-11-28 18:30 (نفس مرساة لقطات F3-T2):
  // بذور التقييمات محسوبة من `FakeDatabase.nowFn` (التاريخ −1/−2/−6/−10
  // أيام) فبدون التثبيت تنزاح تواريخ النهاية يومًا كل يوم — في
  // 2026-11-30 انزاحت +يوم عن الذهبيتين الملتقطتين 2026-11-29
  // (فرق 0.09% ‏~261px في رقم اليوم فقط)؛ التثبيت يجعل اللقطة حتمية.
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

    testWidgets('لقطة الواجبات F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_homework_$suffix',
        const HomeworkView(),
        dark: dark,
        settleMs: 1800,
      );
    });

    testWidgets('لقطة الدرجات F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_grades_$suffix',
        const GradesListView(),
        dark: dark,
        settleMs: 1500,
      );
    });

    testWidgets('لقطة المعرّضون F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_atrisk_$suffix',
        const AtRiskView(),
        dark: dark,
        settleMs: 1200,
      );
    });

    testWidgets('لقطة النشاط F2 ($suffix)', (tester) async {
      await _shot(
        tester,
        'f2_activity_$suffix',
        const ActivityView(),
        dark: dark,
        settleMs: 1200,
      );
    });
  }
}
