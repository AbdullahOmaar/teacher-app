import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/activity/data/fake_activity_repository.dart';
import 'package:mister/features/activity/ui/activity_view.dart';
import 'package:mister/features/atrisk/data/fake_at_risk_repository.dart';
import 'package:mister/features/atrisk/ui/atrisk_view.dart';
import 'package:mister/features/grades/data/fake_grades_repository.dart';
import 'package:mister/features/grades/ui/assessment_detail_view.dart';
import 'package:mister/features/grades/ui/grades_list_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/homework/data/fake_homework_repository.dart';
import 'package:mister/features/homework/ui/homework_view.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

/// اختبارات دخان لشاشات F2-T2 على بيانات Fake — كل شاشة تُبنى
/// وتحمّل بياناتها المزروعة بلا أخطاء وبلا نصوص خام.
List<Override> _fakeOverrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      homeworkRepositoryProvider.overrideWithValue(FakeHomeworkRepository()),
      gradesRepositoryProvider.overrideWithValue(FakeGradesRepository()),
      atRiskRepositoryProvider.overrideWithValue(FakeAtRiskRepository()),
      activityRepositoryProvider.overrideWithValue(FakeActivityRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
    ];

Widget _harness(Widget child) {
  return ProviderScope(
    overrides: _fakeOverrides(),
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
}

void main() {
  testWidgets('الواجبات: العنوان وأقسام التسليم تظهر', (tester) async {
    await tester.pumpWidget(_harness(const HomeworkView()));
    await _settle(tester);
    expect(find.text('متابعة الواجبات'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الدرجات: التقييمات المزروعة تظهر في القائمة', (tester) async {
    await tester.pumpWidget(_harness(const GradesListView()));
    await _settle(tester);
    expect(find.text('امتحان الجبر — الوحدة الأولى'), findsOneWidget);
    expect(find.text('واجب الديناميكا — الفصل الثالث'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('تفاصيل تقييم: العنوان وتلميح الحفظ يظهران', (tester) async {
    await tester.pumpWidget(
      _harness(const AssessmentDetailView(assessmentId: 'a1')),
    );
    await _settle(tester);
    expect(find.text('امتحان الجبر — الوحدة الأولى'), findsOneWidget);
    expect(find.text('الحفظ عند الخروج من الحقل'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('المعرّضون: الطلاب المزروعون وزر المتابعة يظهرون',
      (tester) async {
    await tester.pumpWidget(_harness(const AtRiskView()));
    await _settle(tester);
    expect(find.text('عمر سامي محمود'), findsOneWidget);
    expect(find.text('تمت المتابعة'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('النشاط: أحداث مزروعة بتسمياتها العربية تظهر', (tester) async {
    await tester.pumpWidget(_harness(const ActivityView()));
    await _settle(tester);
    expect(find.text('تسجيل دفعة'), findsWidgets);
    expect(find.text('سجل النشاط'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
