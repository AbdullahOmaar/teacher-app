import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/grades/data/fake_grades_repository.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';
import 'package:mister/features/grades/ui/assessment_detail_view.dart';
import 'package:mister/features/grades/ui/exam_builder_sheet.dart';
import 'package:mister/features/grades/ui/exam_sheet_sheet.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مطابقة تفاصيل التقييم 2026-12-10: بنك الأسئلة وورقة الامتحان
/// ومزامنة المجموع وحفظ الكل ولوحة الشرف — وحدة + ويدجت + ذهبيات.
/// التوليد: `flutter test --update-goldens test/parity_assessment_detail_test.dart`
List<Override> _fakeOverrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      gradesRepositoryProvider.overrideWithValue(FakeGradesRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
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

Future<void> _pumpDetail(
  WidgetTester tester, {
  bool dark = false,
  double height = 812,
}) async {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _harness(const AssessmentDetailView(assessmentId: 'a1'), dark: dark),
  );
  // تأخيرات الوهمي 250ms × استدعاءات متسلسلة في load.
  await tester.pump(const Duration(seconds: 2));
  await tester.pump();
}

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

  group('منطق نقي — مرآة api.ts', () {
    test('parseScoreRaw: فارغ مسح صالح، عربي يُطبَّع، سالب/نص غير صالح', () {
      expect(parseScoreRaw(''), (score: null, valid: true));
      expect(parseScoreRaw('١٨'), (score: 18.0, valid: true));
      expect(parseScoreRaw('12.5'), (score: 12.5, valid: true));
      expect(parseScoreRaw('-3').valid, isFalse);
      expect(parseScoreRaw('abc').valid, isFalse);
    });

    test('validateQuestionInput: نص إلزامي ودرجة ≥ 0', () {
      expect(
        validateQuestionInput(text: ' ', points: 1).textKey,
        'grades_builder_text_required',
      );
      expect(
        validateQuestionInput(text: 'س', points: -1).pointsKey,
        'grades_builder_points_invalid',
      );
      expect(validateQuestionInput(text: 'س', points: 0).isValid, isTrue);
    });

    test('fmtScore بلا كسور زائدة كالويب', () {
      expect(fmtScore(20), '20');
      expect(fmtScore(12.5), '12.5');
      expect(fmtScore(0), '0');
    });

    test('وهمي: أسئلة a1 مجموعها 18 والمزامنة تضبط النهائية والنجاح',
        () async {
      final repo = FakeGradesRepository();
      final questions = await repo.questions(FakeDatabase.teacherId, 'a1');
      expect(questions, hasLength(5));
      expect(questions.fold<double>(0, (s, q) => s + q.points), 18);
      final added = await repo.addQuestion(
        FakeDatabase.teacherId,
        'a1',
        const QuestionInput(
          type: QuestionType.essay,
          text: 'سؤال إضافي للاختبار',
          points: 2,
        ),
        questions.length,
      );
      expect(added.position, 5);
      await repo.deleteQuestion(FakeDatabase.teacherId, added.id);
      final synced = await repo.syncMax(FakeDatabase.teacherId, 'a1', 18);
      expect(synced.maxScore, 18);
      expect(synced.passScore, 9);
      // إعادة النهائية لبذرة اللقطات.
      await repo.syncMax(FakeDatabase.teacherId, 'a1', 20);
    });
  });

  testWidgets('التفاصيل: بانر عدم تطابق ولوحة شرف وإرسال واتساب',
      (tester) async {
    await _pumpDetail(tester, height: 2600);
    expect(find.textContaining('لا يساوي الدرجة النهائية'), findsOneWidget);
    expect(find.text('تحديث الدرجة النهائية إلى 18'), findsOneWidget);
    expect(find.text('الأسئلة (5)'), findsOneWidget);
    expect(find.text('ورقة الامتحان'), findsOneWidget);
    // إرسال الدرجة يظهر لمن له درجة ورقم ولي أمر.
    expect(find.text('إرسال الدرجة لولي الأمر'), findsWidgets);
    expect(find.text('لوحة الشرف'), findsOneWidget);
    expect(find.textContaining('20 من 20'), findsOneWidget);
  });

  testWidgets('حفظ الكل: فوق النهائية يُرفض معلّمًا والصالح يُحفظ',
      (tester) async {
    await _pumpDetail(tester, height: 2600);
    final fields = find.byType(TextField);
    // أول صف s1 درجته 18 — نكتب 25 فوق النهائية 20.
    await tester.enterText(fields.first, '25');
    await tester.pump();
    expect(find.textContaining('حفظ كل الدرجات (1'), findsOneWidget);
    await tester.tap(find.textContaining('حفظ كل الدرجات (1').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('أكبر من النهائية'), findsWidgets);
    // تصحيح لقيمة صالحة ثم حفظ.
    await tester.enterText(fields.first, '19');
    await tester.pump();
    await tester.tap(find.textContaining('حفظ كل الدرجات (1').first);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('كل الدرجات محفوظة'), findsOneWidget);
    // إعادة بذرة s1=18 حتى لا تتلوث الذهبيات التالية (قاعدة مشتركة) —
    // مباشرة بلا تأخير الوهمي (زمن الاختبار الوهمي لا يتقدم بـawait).
    final db = FakeDatabase.instance;
    final idx = db.scores
        .indexWhere((s) => s.assessmentId == 'a1' && s.studentId == 's1');
    final old = db.scores[idx];
    db.scores[idx] = Score(
      teacherId: old.teacherId,
      assessmentId: old.assessmentId,
      studentId: old.studentId,
      score: 18,
      source: old.source,
      createdAt: old.createdAt,
      updatedAt: old.updatedAt,
    );
  });

  testWidgets('ذهبية التفاصيل 375px فاتح', (tester) async {
    await _pumpDetail(tester);
    await expectLater(
      find.byType(AssessmentDetailView),
      matchesGoldenFile('goldens/parity_assessment_detail_light.png'),
    );
  });

  testWidgets('ذهبية التفاصيل 375px داكن', (tester) async {
    await _pumpDetail(tester, dark: true);
    await expectLater(
      find.byType(AssessmentDetailView),
      matchesGoldenFile('goldens/parity_assessment_detail_dark.png'),
    );
  });

  testWidgets('ذهبية بانِي الأسئلة 375px', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final assessment = FakeDatabase.instance.assessments
        .firstWhere((a) => a.id == 'a1');
    await tester.pumpWidget(
      _harness(ExamBuilderSheet(assessment: assessment), dark: false),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.textContaining('أسئلة التقييم (5)'), findsOneWidget);
    await expectLater(
      find.byType(ExamBuilderSheet),
      matchesGoldenFile('goldens/parity_exam_builder_light.png'),
    );
  });

  testWidgets('ذهبية ورقة الامتحان 375px', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final assessment = FakeDatabase.instance.assessments
        .firstWhere((a) => a.id == 'a1');
    final questions = FakeDatabase.instance.assessmentQuestions['a1']!;
    await tester.pumpWidget(
      _harness(
        ExamSheetSheet(
          assessment: assessment,
          groupName: 'مجموعة تجريبية',
          questions: questions,
        ),
        dark: false,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('نسخة الطالب'), findsOneWidget);
    expect(find.text('طباعة الورقة'), findsOneWidget);
    await expectLater(
      find.byType(ExamSheetSheet),
      matchesGoldenFile('goldens/parity_exam_sheet_light.png'),
    );
  });
}
