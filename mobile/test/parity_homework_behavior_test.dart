import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/homework/data/homework_repository.dart';
import 'package:mister/features/homework/domain/homework_picker.dart';
import 'package:mister/features/homework/domain/models/homework.dart';
import 'package:mister/features/homework/ui/homework_view.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مطابقة سلوك الواجبات مع الويب (فحص 2026-12-10): الافتراضي آخر
/// حصة فاتت/النهاردة وإلا أقرب قادمة، الماضي بحد 12 وسطر فيض
/// والقادمة قسم مطوي بشارة «قادمة»، قفل تعليم القادمة (MR-D92)
/// والملغاة مع ملحوظة/بانر وزر فتح الحضور، وشارة «سلّم {rate}%».
/// ساعة مثبّتة: السبت 2026-11-28 18:30 (مرساة اللقطات المعتمدة).
final _pinnedNow = DateTime(2026, 11, 28, 18, 30);
final _today = homeworkToday(_pinnedNow);

Session _session(
  String id,
  DateTime date, {
  SessionStatus status = SessionStatus.scheduled,
  SessionKind kind = SessionKind.regular,
}) =>
    Session(
      id: id,
      teacherId: 't1',
      groupId: 'g1',
      sessionDate: date,
      startTime: '16:00:00',
      durationMinutes: 90,
      kind: kind,
      status: status,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

/// حصص بترتيب الـ API التنازلي كما تصل من الريبو: أبعد قادمة أولًا.
List<Session> _sessions() => [
      _session('future-far', DateTime(2026, 12, 19)),
      _session('future-near', DateTime(2026, 12, 5)),
      _session('today', DateTime(2026, 11, 28)),
      _session(
        'past-cancelled',
        DateTime(2026, 11, 21),
        status: SessionStatus.cancelled,
      ),
      _session('past', DateTime(2026, 11, 14)),
    ];

class _StubHomework implements HomeworkRepository {
  _StubHomework(this.sessions);

  final List<Session> sessions;
  int saveCalls = 0;

  @override
  Future<List<Session>> groupSessions(String teacherId, String groupId) async =>
      sessions;

  @override
  Future<List<HomeworkMark>> marks(
    String teacherId,
    List<String> sessionIds,
  ) async =>
      [
        for (final id in sessionIds) ...[
          HomeworkMark(
            sessionId: id,
            studentId: 's1',
            status: AttendanceStatus.present,
            homeworkDone: true,
          ),
          HomeworkMark(
            sessionId: id,
            studentId: 's2',
            status: AttendanceStatus.present,
            homeworkDone: false,
          ),
          HomeworkMark(
            sessionId: id,
            studentId: 's3',
            status: AttendanceStatus.absent,
            homeworkDone: false,
          ),
        ],
      ];

  @override
  Future<void> saveMark(String teacherId, HomeworkMarkInput input) async {
    saveCalls++;
  }

  @override
  HomeworkSummary summarize(List<HomeworkMark> marks) {
    var attended = 0;
    var submitted = 0;
    for (final m in marks) {
      final isAttended = m.status == AttendanceStatus.present ||
          m.status == AttendanceStatus.late ||
          m.status == AttendanceStatus.makeup;
      if (!isAttended) continue;
      attended++;
      if (m.homeworkDone) submitted++;
    }
    return HomeworkSummary(
      attended: attended,
      submitted: submitted,
      pending: attended - submitted,
      rate: attended > 0 ? (submitted / attended * 100).round() : null,
    );
  }
}

class _StubGroups implements GroupsRepository {
  @override
  Future<List<Group>> list(String teacherId) async => [
        Group(
          id: 'g1',
          teacherId: 't1',
          name: 'مجموعة تجريبية',
          billingType: BillingType.monthlyFixed,
          price: 500,
          days: const [6],
          startTime: '16:00:00',
          durationMinutes: 90,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubStudents implements StudentsRepository {
  @override
  Future<List<Student>> list(String teacherId) async => [
        for (final (id, name) in [
          ('s1', 'طالب أول'),
          ('s2', 'طالب ثانٍ'),
          ('s3', 'طالب ثالث'),
        ])
          Student(
            id: id,
            teacherId: 't1',
            publicCode: 'CODE$id',
            name: name,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _harness(_StubHomework homework, {bool dark = false}) {
  return ProviderScope(
    overrides: [
      homeworkRepositoryProvider.overrideWithValue(homework),
      groupsRepositoryProvider.overrideWithValue(_StubGroups()),
      studentsRepositoryProvider.overrideWithValue(_StubStudents()),
      currentTeacherIdProvider.overrideWith((ref) async => 't1'),
      nowProvider.overrideWithValue(() => _pinnedNow),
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
      home: const Scaffold(body: HomeworkView()),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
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

  group('منطق المنتقي النقي', () {
    test('التقسيم: الماضي تنازلي كما وصل والقادمة أقرب أولًا', () {
      final sessions = _sessions();
      expect(
        homeworkPastSessions(sessions, _today).map((s) => s.id),
        ['today', 'past-cancelled', 'past'],
      );
      expect(
        homeworkFutureSessions(sessions, _today).map((s) => s.id),
        ['future-near', 'future-far'],
      );
    });

    test('الافتراضي: آخر فاتت/النهاردة، وإلا أقرب قادمة', () {
      expect(homeworkDefaultSessionId(_sessions(), _today), 'today');
      final onlyFuture = [
        _session('far', DateTime(2026, 12, 19)),
        _session('near', DateTime(2026, 12, 5)),
      ];
      expect(homeworkDefaultSessionId(onlyFuture, _today), 'near');
      expect(homeworkDefaultSessionId(const [], _today), isNull);
    });

    test('حد العرض 12 والفيض بعده، والقفل للقادمة فقط', () {
      final many = [
        for (var i = 0; i < 14; i++)
          _session('p$i', DateTime(2026, 11, 28).subtract(Duration(days: i))),
      ];
      expect(homeworkShownSessions(many), hasLength(homeworkPickerLimit));
      expect(homeworkSectionOverflows(many), isTrue);
      expect(homeworkSectionOverflows(many.take(12).toList()), isFalse);
      expect(
        homeworkFutureLocked(_session('f', DateTime(2026, 11, 29)), _today),
        isTrue,
      );
      expect(
        homeworkFutureLocked(_session('t', DateTime(2026, 11, 28)), _today),
        isFalse,
      );
    });
  });

  testWidgets('الافتراضي حصة النهاردة والقادمة مطوية بشارة نسبة',
      (tester) async {
    tester.view.physicalSize = const Size(375, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(_StubHomework(_sessions())));
    await _settle(tester);

    // قسم القادمة مطوي: عنوانه وعدّاده ظاهران وحصصه لا.
    expect(find.text('الحصص القادمة'), findsOneWidget);
    expect(find.textContaining('5 ديسمبر'), findsNothing);
    // شارة نسبة التسليم على صف الحصة (1 من 2 حاضرين = 50%).
    expect(find.text('سلّم 50%'), findsWidgets);
    // ملخص الحصة المختارة = حصة النهاردة وزر فتح الحضور ظاهر.
    expect(find.textContaining('28 نوفمبر 2026'), findsWidgets);
    expect(find.text('فتح الحضور'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('فتح القادمة واختيارها: شارة قادمة وملحوظة قفل وتبديل معطّل',
      (tester) async {
    tester.view.physicalSize = const Size(375, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final homework = _StubHomework(_sessions());
    await tester.pumpWidget(_harness(homework));
    await _settle(tester);

    await tester.tap(find.text('الحصص القادمة'));
    await _settle(tester);
    expect(find.text('قادمة'), findsWidgets);
    // أقرب قادمة قبل الأبعد.
    final nearY = tester.getTopLeft(find.textContaining('5 ديسمبر')).dy;
    final farY = tester.getTopLeft(find.textContaining('19 ديسمبر')).dy;
    expect(nearY, lessThan(farY));

    await tester.tap(find.textContaining('5 ديسمبر'));
    await _settle(tester);
    expect(
      find.text('الحصة دي لسه ما جاتش — تعليم «سلّم» بيفتح يوم الحصة.'),
      findsOneWidget,
    );
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    final markChips = chips.where(
      (c) =>
          (c.label as Text).data == 'سلّم' ||
          (c.label as Text).data == 'لم يسلّم',
    );
    expect(markChips, isNotEmpty);
    expect(markChips.every((c) => c.onSelected == null), isTrue);
    expect(homework.saveCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('حصة ملغاة: بانر الإلغاء وتبديل معطّل', (tester) async {
    tester.view.physicalSize = const Size(375, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(_StubHomework(_sessions())));
    await _settle(tester);

    await tester.tap(find.textContaining('21 نوفمبر'));
    await _settle(tester);
    expect(
      find.textContaining('الحصة دي ملغاة — متابعة الواجب مقفولة'),
      findsOneWidget,
    );
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    final markChips = chips.where(
      (c) =>
          (c.label as Text).data == 'سلّم' ||
          (c.label as Text).data == 'لم يسلّم',
    );
    expect(markChips.every((c) => c.onSelected == null), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('فيض الماضي: 12 صفًا وسطر الفيض', (tester) async {
    tester.view.physicalSize = const Size(375, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final many = [
      for (var i = 0; i < 14; i++)
        _session('p$i', DateTime(2026, 11, 28).subtract(Duration(days: i * 7))),
    ];
    await tester.pumpWidget(_harness(_StubHomework(many)));
    await _settle(tester);
    expect(
      find.textContaining('بنعرض أحدث 12 حصة فاتت'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('ذهبية سلوك الواجبات 375px ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(_StubHomework(_sessions()), dark: dark),
      );
      await _settle(tester);
      await expectLater(
        find.byType(HomeworkView),
        matchesGoldenFile('goldens/parity_homework_behavior_$suffix.png'),
      );
    });
  }
}
