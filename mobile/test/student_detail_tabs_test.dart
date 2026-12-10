import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/finance/data/fake_invoices_repository.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/grades/data/fake_grades_repository.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/ui/student_detail_tabs.dart';
import 'package:mister/features/students/ui/student_detail_tabs_view_model.dart';
import 'package:mister/features/students/ui/student_payments_tab.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'f1t5_login_attendance_fakes.dart';

// تبويبات ملف الطالب (مطابقة الويب §3.4): حضور/مدفوعات/درجات ببيانات
// وفراغ، مدفوعات للمالك فقط، ملاحظات «قريبًا» كما الويب، وذهبيات
// 375px. الحسابات النقية (باقة/ملخص/زيادة/متوسط) مختبرة وحدويًا.

Group _group({
  String id = 'g1',
  BillingType billing = BillingType.perSessionPrepaid,
}) =>
    Group(
      id: id,
      teacherId: 'fake-teacher',
      name: 'مجموعة تجريبية',
      billingType: billing,
      price: 500,
      days: const [6],
      startTime: '16:00:00',
      durationMinutes: 60,
      archivedAt: null,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

Enrollment _enrollment({int? prepaid = 8}) => Enrollment(
      id: 'e1',
      teacherId: 'fake-teacher',
      studentId: 's1',
      groupId: 'g1',
      prepaidSessions: prepaid,
      createdAt: DateTime(2026, 11, 1),
    );

StudentAttendanceRecord _record({
  String sessionId = 'ses1',
  String date = '2026-11-28',
  AttendanceStatus? status = AttendanceStatus.present,
  bool homework = true,
  bool starred = true,
}) =>
    StudentAttendanceRecord(
      sessionId: sessionId,
      sessionDate: date,
      startTime: '16:00:00',
      groupId: 'g1',
      groupName: 'مجموعة تجريبية',
      status: status,
      homeworkDone: homework,
      starred: starred,
    );

Widget _harness(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: [
      currentTeacherIdProvider.overrideWith((ref) async => 'fake-teacher'),
      ...overrides,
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
      home: Scaffold(
        body: Container(
          color: const Color(0xFFF7F8FC),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [child],
          ),
        ),
      ),
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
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

  group('حسابات نقية مرآة الويب', () {
    test('باقة مدفوعة مسبقًا: المستهلك p/l/m والمتبقي لا ينزل تحت صفر', () {
      final packages = prepaidPackages(
        enrollments: [_enrollment(prepaid: 2)],
        groups: [_group()],
        records: [
          _record(sessionId: 'a'),
          _record(sessionId: 'b', status: AttendanceStatus.late),
          _record(sessionId: 'c', status: AttendanceStatus.absent),
          _record(sessionId: 'd', status: null),
        ],
      );
      expect(packages, hasLength(1));
      expect(packages.single.used, 2);
      expect(packages.single.left, 0);
      // بلا باقة: نظام شهري أو بلا عدد حصص = لا بطاقة.
      expect(
        prepaidPackages(
          enrollments: [_enrollment()],
          groups: [_group(billing: BillingType.monthlyFixed)],
          records: const [],
        ),
        isEmpty,
      );
      expect(
        prepaidPackages(
          enrollments: [_enrollment(prepaid: null)],
          groups: [_group()],
          records: const [],
        ),
        isEmpty,
      );
    });

    test('ملخص فواتير الطالب والزيادة المدفوعة', () {
      InvoiceBalance inv(double total, double paid) => InvoiceBalance(
            invoiceId: 'i$total-$paid',
            teacherId: 't',
            studentId: 's1',
            periodMonth: '2026-11-01',
            total: total,
            paid: paid,
            balance: total - paid,
            isPaid: total - paid <= 0,
          );
      final summary = summarizeStudentInvoices([
        inv(500, 200),
        inv(500, 500),
        inv(300, 400),
      ]);
      expect(summary.dueTotal, 300);
      expect(summary.dueCount, 1);
      expect(summary.totalPaid, 1100);
      expect(overpaidOf(inv(300, 400)), 100);
      expect(overpaidOf(inv(500, 500)), 0);
    });

    test('متوسط الدرجات والترتيب الزمني', () {
      StudentScoreItem row(String date, int pct) => StudentScoreItem(
            assessmentId: 'a$date',
            title: 'امتحان',
            type: AssessmentType.exam,
            assessDate: date,
            groupId: 'g1',
            groupName: 'مجموعة',
            maxScore: 20,
            passScore: 10,
            score: pct / 5,
            source: ScoreSource.manual,
            pct: pct,
          );
      final rows = [row('2026-11-20', 90), row('2026-11-06', 50)];
      expect(studentScoresAverage(rows), 70);
      expect(studentScoresAverage(const []), isNull);
      expect(
        studentScoresChronological(rows).first.assessDate,
        '2026-11-06',
      );
    });
  });

  testWidgets('تبويب الحضور: نسبة وباقة وسجل', (tester) async {
    _phoneSize(tester);
    final repo = FakeAttendanceRepository()
      ..historyRows = [
        _record(),
        _record(
          sessionId: 'ses2',
          date: '2026-11-21',
          status: AttendanceStatus.absent,
          homework: false,
          starred: false,
        ),
      ]
      ..stats = const StudentAttendanceStats(
        marked: 2,
        attended: 1,
        rate: 50,
      );
    await tester.pumpWidget(_harness(
      StudentAttendanceTab(
        studentId: 's1',
        enrollments: [_enrollment()],
        groups: [_group()],
      ),
      [attendanceRepositoryProvider.overrideWithValue(repo)],
    ),);
    await tester.pump();
    await tester.pump();
    expect(find.text('نسبة الالتزام'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('حضر 1 من 2 حصة مسجلة'), findsOneWidget);
    expect(find.text('باقة مجموعة تجريبية'), findsOneWidget);
    expect(find.text('متبقي 7'), findsOneWidget);
    expect(find.text('سجل الحصص'), findsOneWidget);
    expect(find.text('حاضر'), findsOneWidget);
    expect(find.text('غائب'), findsOneWidget);
    expect(find.text('سلّم الواجب'), findsOneWidget);
    expect(find.text('لم يسلّم'), findsOneWidget);
    await expectLater(
      find.byType(ListView),
      matchesGoldenFile('goldens/student_tab_attendance_light.png'),
    );
  });

  testWidgets('تبويب الحضور فارغ: حالة مصممة بلا سجل', (tester) async {
    _phoneSize(tester);
    final repo = FakeAttendanceRepository();
    await tester.pumpWidget(_harness(
      const StudentAttendanceTab(
        studentId: 's1',
        enrollments: [],
        groups: [],
      ),
      [attendanceRepositoryProvider.overrideWithValue(repo)],
    ),);
    await tester.pump();
    await tester.pump();
    expect(find.text('لسه مفيش حصص مسجلة للطالب ده'), findsOneWidget);
    expect(find.text('لا يوجد سجل حضور بعد'), findsOneWidget);
  });

  testWidgets('تبويب الدرجات: متوسط وتطور وقائمة', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(
      const StudentGradesTab(studentId: 's1'),
      [gradesRepositoryProvider.overrideWithValue(FakeGradesRepository())],
    ),);
    // وهمي الدرجات بتأخير 250ms.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('متوسط الدرجات'), findsOneWidget);
    expect(find.text('تطور المستوى عبر الامتحانات'), findsOneWidget);
    expect(find.text('الدرجات'), findsOneWidget);
    await expectLater(
      find.byType(ListView),
      matchesGoldenFile('goldens/student_tab_grades_light.png'),
    );
  });

  testWidgets('تبويب الدرجات فارغ', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(
      const StudentGradesTab(studentId: 'no-such-student'),
      [gradesRepositoryProvider.overrideWithValue(FakeGradesRepository())],
    ),);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('لا يوجد درجات مسجلة بعد'), findsOneWidget);
  });

  List<Override> paymentsOverrides({required bool owner}) => [
        teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
        authGatewayProvider.overrideWithValue(
          FakeAuthGateway(currentUserId: owner ? 'owner-uid' : 'assistant-uid'),
        ),
        invoicesRepositoryProvider.overrideWithValue(
          FakeInvoicesRepository(),
        ),
      ];

  testWidgets('تبويب المدفوعات للمالك: ملخص وفواتير ودفعات', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(
      const StudentPaymentsTab(studentId: 'st-1', studentName: 'طالب تجريبي'),
      paymentsOverrides(owner: true),
    ),);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.textContaining('مستحق'), findsWidgets);
    expect(find.text('فواتير الطالب'), findsOneWidget);
    expect(find.textContaining('جزئي — باقي'), findsOneWidget);
    expect(find.text('دفعات الطالب'), findsOneWidget);
    expect(find.textContaining('إيصال 2026-0001'), findsOneWidget);
    await expectLater(
      find.byType(ListView),
      matchesGoldenFile('goldens/student_tab_payments_light.png'),
    );
  });

  testWidgets('تبويب المدفوعات للمساعد: للمالك فقط', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(
      const StudentPaymentsTab(studentId: 'st-1', studentName: 'طالب تجريبي'),
      paymentsOverrides(owner: false),
    ),);
    await tester.pump();
    await tester.pump();
    expect(find.text('المدفوعات للمالك فقط'), findsOneWidget);
    expect(find.text('فواتير الطالب'), findsNothing);
  });

  testWidgets('تبويب المدفوعات فارغ + شيت الإصدار ونتيجته', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(
      const StudentPaymentsTab(
        studentId: 'no-invoices',
        studentName: 'طالب تجريبي',
      ),
      paymentsOverrides(owner: true),
    ),);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('لا توجد مستحقات'), findsOneWidget);
    expect(find.text('لسه مفيش فواتير للطالب ده'), findsOneWidget);
    expect(find.text('لسه مفيش دفعات مسجلة'), findsOneWidget);
    // فتح شيت الإصدار والإرسال — الوهمي يعيد created=0/skipped=2.
    await tester.tap(find.textContaining('إصدار فواتير'));
    await tester.pumpAndSettle();
    expect(find.textContaining('هيتصدر للطالب ده'), findsOneWidget);
    await tester.tap(find.textContaining('إصدار فواتير').last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.textContaining('صادرة بالفعل'), findsOneWidget);
  });

  testWidgets('تبويب الملاحظات: قريبًا كما الويب', (tester) async {
    _phoneSize(tester);
    await tester.pumpWidget(_harness(const StudentNotesTab(), const []));
    await tester.pump();
    expect(find.text('قريباً'), findsOneWidget);
    expect(
      find.text('ملاحظات الطالب المؤرخة هتتبني في خطوة لاحقة.'),
      findsOneWidget,
    );
  });
}
