import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// قاعدة البيانات الوهمية المشتركة لتنفيذات Fake (وضع USE_FAKE_DATA).
/// نسخة واحدة (singleton) حتى ترى كل الريبو الوهمية نفس البيانات،
/// وحصص الجدول تُولّد من قواعد المجموعات (أيام/وقت) كالخادم تمامًا.
class FakeDatabase {
  FakeDatabase._() {
    _seed();
  }

  static final FakeDatabase instance = FakeDatabase._();

  static const String teacherId = 'fake-teacher';

  /// مرساة «الآن» لبذور القاعدة — ساعة النظام افتراضيًا فلا يتغير سلوك
  /// التشغيل؛ اللقطات الذهبية تثبّتها قبل أول وصول للمثيل حتى لا تتعفّن
  /// البذور المحسوبة من «الآن» (كالإجازة) مع مرور الأسابيع.
  static DateTime Function() nowFn = DateTime.now;

  final List<Group> groups = [];
  final List<Student> students = [];
  final List<Enrollment> enrollments = [];
  final List<GroupWaitlist> waitlist = [];
  final List<Session> extraSessions = [];
  final Set<String> cancelledSessionIds = {};
  final List<Holiday> holidays = [];
  final Map<String, double> balancesMap = {};

  // F2-T2 — التدريس الموسّع.
  final List<Assessment> assessments = [];
  final List<Score> scores = [];
  final Map<String, List<AssessmentQuestion>> assessmentQuestions = {};
  final List<AtRiskStudent> atRiskStudents = [];
  final List<ActivityLogItem> activityLog = [];

  // F2-T4 — الإعدادات الكاملة.
  /// بريد حساب المدرس الوهمي — يقابله `getUserEmail` في الويب؛
  /// حذف الحساب الوهمي يقبل تأكيدًا مطابقًا له فقط (بلا حساسية
  /// لحالة الأحرف — نفس مطابقة الخادم في `deleteAccount.ts`).
  static const String teacherEmail = 'teacher@mister.app';

  /// إعدادات المدرس الوهمية — بقيم افتراضية المهاجرات حرفيًا
  /// (قالب 0001 + ملخص Push مفعّل 07:30 + أقسام البوابات ظاهرة).
  late TeacherSettings teacherSettings;

  /// هل حُذف الحساب الوهمي (حذف ناعم — انظر `deleteMyAccount`)؟
  bool settingsAccountDeleted = false;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// يوم الأسبوع بترقيم الويب: 0 = الأحد … 6 = السبت (Date.getDay).
  static int jsDay(DateTime d) => d.weekday % 7;

  static String _dayKey(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  void _seed() {
    final now = nowFn();
    final created = DateTime(now.year, 1, 5, 9);

    // F2-T4 — بذرة الإعدادات (قيم افتراضية المهاجرات حرفيًا).
    teacherSettings = TeacherSettings(
      teacherId: teacherId,
      whatsappTemplate:
          'أهلاً {guardian}، إيصال الطالب {name} عن {period}: المدفوع {paid} من {total}، والمتبقي {balance}. شكراً لك.',
      centerSharePercent: 0,
      reminderMinutes: 30,
      theme: SettingsTheme.auto,
      brandName: 'سنتر النور التعليمي',
      brandLogoPath: null,
      brandAccent: '#6c5ce7',
      pushDailyDigestEnabled: true,
      pushDailyDigestTime: '07:30',
      pushDailyDigestLastSentOn: DateTime(now.year, now.month, now.day - 1, 7, 30),
      mascotAccessory: 'none',
      showMascot: true,
      portalLinkTtlDays: 30,
      portalGuardianShowAttendance: true,
      portalGuardianShowScores: true,
      portalGuardianShowNotes: true,
      portalGuardianShowMoney: true,
      portalGuardianShowGroups: true,
      portalStudentShowSchedule: true,
      portalStudentShowHomework: true,
      portalStudentShowGrades: true,
      portalStudentShowMoney: true,
      portalStudentShowContent: true,
      lastExportAt: null,
      printFont: null,
      createdAt: created,
      updatedAt: created,
    );

    groups.addAll([
      Group(
        id: 'g1',
        teacherId: teacherId,
        name: 'فيزياء 3 ثانوي — السبت',
        billingType: BillingType.monthlyFixed,
        price: 400,
        days: const [6, 1],
        startTime: '16:00:00',
        durationMinutes: 90,
        room: 'قاعة 2',
        capacity: 25,
        assistantName: 'أستاذ سامح',
        createdAt: created,
        updatedAt: created,
      ),
      Group(
        id: 'g2',
        teacherId: teacherId,
        name: 'رياضيات 2 ثانوي',
        billingType: BillingType.perSessionAttended,
        price: 60,
        days: const [0, 3],
        startTime: '18:00:00',
        durationMinutes: 120,
        room: 'قاعة 1',
        capacity: 30,
        createdAt: created,
        updatedAt: created,
      ),
      Group(
        id: 'g3',
        teacherId: teacherId,
        name: 'كيمياء 1 ثانوي',
        billingType: BillingType.monthlyFixed,
        price: 350,
        days: const [2, 4],
        startTime: '15:30:00',
        durationMinutes: 90,
        createdAt: created,
        updatedAt: created,
      ),
      Group(
        id: 'g4',
        teacherId: teacherId,
        name: 'لغة عربية 3 إعدادي',
        billingType: BillingType.weeklyPackage,
        price: 200,
        days: const [5],
        startTime: '13:00:00',
        durationMinutes: 60,
        archivedAt: DateTime(now.year, now.month, 1),
        createdAt: created,
        updatedAt: created,
      ),
    ]);

    const names = [
      'أحمد محمد علي',
      'يوسف إبراهيم حسن',
      'مريم خالد سمير',
      'فاطمة الزهراء أحمد',
      'عمر سامي محمود',
      'نور الدين وليد',
      'سارة عبدالله حسن',
      'كريم وليد مصطفى',
      'هنا مصطفى كامل',
      'علي حسان رضوان',
    ];
    for (var i = 0; i < names.length; i++) {
      students.add(
        Student(
          id: 's${i + 1}',
          teacherId: teacherId,
          publicCode: 'ST${1001 + i}XY',
          name: names[i],
          grade: i.isEven ? '3 ثانوي' : '2 ثانوي',
          school: 'مدرسة النور الثانوية',
          phone: '0100000000$i',
          guardianName: 'ولي أمر ${names[i].split(' ').first}',
          guardianPhone: '0111000000$i',
          createdAt: created.add(Duration(days: i)),
          updatedAt: created.add(Duration(days: i)),
        ),
      );
    }
    // أول 6 طلاب في g1، و4 في g2، و3 في g3.
    var seq = 0;
    void enroll(String studentId, String groupId) {
      seq++;
      enrollments.add(
        Enrollment(
          id: 'e$seq',
          teacherId: teacherId,
          studentId: studentId,
          groupId: groupId,
          createdAt: created,
        ),
      );
    }

    for (var i = 1; i <= 6; i++) {
      enroll('s$i', 'g1');
    }
    for (var i = 3; i <= 6; i++) {
      enroll('s$i', 'g2');
    }
    for (var i = 7; i <= 9; i++) {
      enroll('s$i', 'g3');
    }

    waitlist.addAll([
      GroupWaitlist(
        id: 'w1',
        teacherId: teacherId,
        groupId: 'g1',
        name: 'محمود طارق السيد',
        phone: '01022223333',
        source: 'manual',
        wantsTrial: true,
        createdAt: created.add(const Duration(days: 2)),
      ),
      GroupWaitlist(
        id: 'w2',
        teacherId: teacherId,
        groupId: 'g1',
        name: 'ليان أحمد فؤاد',
        phone: '01044445555',
        source: 'booking_page',
        createdAt: created.add(const Duration(days: 3)),
      ),
      GroupWaitlist(
        id: 'w3',
        teacherId: teacherId,
        groupId: 'g1',
        name: 'زياد عمرو نبيل',
        source: 'manual',
        createdAt: created.add(const Duration(days: 4)),
      ),
    ]);

    balancesMap.addAll({
      's1': 0,
      's2': -400,
      's3': -60,
      's4': 0,
      's5': -400,
      's6': 120,
      's7': 0,
      's8': -350,
      's9': 0,
      's10': 0,
    });

    // ---- F2-T2: تقييمات ودرجات ----
    String dateStr(int daysAgo) => _dateOnly(now)
        .subtract(Duration(days: daysAgo))
        .toIso8601String()
        .substring(0, 10);
    assessments.addAll([
      Assessment(
        id: 'a1',
        teacherId: teacherId,
        groupId: 'g1',
        title: 'امتحان الجبر — الوحدة الأولى',
        type: AssessmentType.exam,
        assessDate: dateStr(6),
        maxScore: 20,
        passScore: 10,
        createdAt: created.add(const Duration(days: 30)),
        updatedAt: created.add(const Duration(days: 30)),
      ),
      Assessment(
        id: 'a2',
        teacherId: teacherId,
        groupId: 'g1',
        title: 'واجب الديناميكا — الفصل الثالث',
        type: AssessmentType.homework,
        assessDate: dateStr(2),
        maxScore: 10,
        passScore: 5,
        createdAt: created.add(const Duration(days: 34)),
        updatedAt: created.add(const Duration(days: 34)),
      ),
      Assessment(
        id: 'a3',
        teacherId: teacherId,
        groupId: 'g2',
        title: 'امتحان الهندسة الفراغية',
        type: AssessmentType.exam,
        assessDate: dateStr(10),
        maxScore: 30,
        passScore: 15,
        createdAt: created.add(const Duration(days: 26)),
        updatedAt: created.add(const Duration(days: 26)),
      ),
      Assessment(
        id: 'a4',
        teacherId: teacherId,
        groupId: 'g3',
        title: 'اختبار الكيمياء العضوية',
        type: AssessmentType.exam,
        assessDate: dateStr(1),
        maxScore: 50,
        passScore: 25,
        createdAt: created.add(const Duration(days: 35)),
        updatedAt: created.add(const Duration(days: 35)),
      ),
    ]);
    // بنك أسئلة a1: مجموعها 18 ≠ النهائية 20 — بانر عدم التطابق
    // وزر المزامنة يظهران في التفاصيل كما الويب (§5.7).
    AssessmentQuestion seedQuestion(
      String assessmentId,
      int position,
      QuestionType type,
      String text,
      double points, {
      List<String>? options,
      String? correctAnswer,
    }) =>
        AssessmentQuestion(
          id: 'q-$assessmentId-$position',
          teacherId: teacherId,
          assessmentId: assessmentId,
          position: position,
          type: type,
          text: text,
          options: options,
          correctAnswer: correctAnswer,
          points: points,
          createdAt: created.add(Duration(days: 30, minutes: position)),
        );
    assessmentQuestions.addAll({
      'a1': [
        seedQuestion('a1', 0, QuestionType.mcq, 'ما قيمة س إذا كان ٢س + ٤ = ١٠؟', 4,
            options: ['٢', '٣', '٤', '٥'],
            correctAnswer: '٣',
        ),
        seedQuestion('a1', 1, QuestionType.mcq, 'حاصل ضرب (س + ٢)(س − ٢) يساوي؟', 4,
            options: ['س² − ٤', 'س² + ٤', 'س² − ٢', '٢س − ٤'],
            correctAnswer: 'س² − ٤',
        ),
        seedQuestion('a1', 2, QuestionType.essay, 'حل المعادلة س² − ٥س + ٦ = ٠ بالتحليل.', 5,
            correctAnswer: 'س = ٢ أو س = ٣',
        ),
        seedQuestion('a1', 3, QuestionType.mcq, 'ميل المستقيم ص = ٣س − ١ هو؟', 2,
            options: ['٣', '−١', '١', '−٣'],
            correctAnswer: '٣',
        ),
        seedQuestion('a1', 4, QuestionType.essay, 'ارسم بيان الدالة ص = س² وحدد رأس القطع.', 3),
      ],
      'a3': [
        for (var i = 0; i < 8; i++)
          seedQuestion(
            'a3',
            i,
            i.isEven ? QuestionType.mcq : QuestionType.essay,
            'سؤال هندسة فراغية رقم ${i + 1}',
            i < 6 ? 4 : 3,
            options: i.isEven ? ['أ', 'ب', 'ج', 'د'] : null,
            correctAnswer: i.isEven ? 'أ' : null,
          ),
      ],
    });
    void seedScore(
      String assessmentId,
      String studentId,
      double score, {
      ScoreSource source = ScoreSource.manual,
    }) {
      scores.add(
        Score(
          teacherId: teacherId,
          assessmentId: assessmentId,
          studentId: studentId,
          score: score,
          source: source,
          createdAt: created.add(const Duration(days: 31)),
          updatedAt: created.add(const Duration(days: 31)),
        ),
      );
    }

    seedScore('a1', 's1', 18);
    seedScore('a1', 's2', 12);
    seedScore('a1', 's3', 20);
    seedScore('a1', 's5', 7);
    seedScore('a2', 's1', 9);
    seedScore('a2', 's2', 10);
    seedScore('a2', 's4', 6);
    seedScore('a2', 's6', 8, source: ScoreSource.onlineExam);
    seedScore('a3', 's3', 25);
    seedScore('a3', 's4', 14);

    // ---- F2-T2: معرّضون للفقد ----
    final recent = _dateOnly(now).subtract(const Duration(days: 2));
    atRiskStudents.addAll([
      AtRiskStudent(
        studentId: 's5',
        studentName: 'عمر سامي محمود',
        studentCode: 'ST1005XY',
        phone: '01000000004',
        guardianName: 'ولي أمر عمر',
        guardianPhone: '01110000004',
        absenceStreak: 4,
        overdueAmount: 800,
        reasons: [
          AtRiskReason(
            kind: AtRiskReasonKind.absence,
            streak: 4,
            groupName: 'فيزياء 3 ثانوي — السبت',
            eventAt: recent,
          ),
          AtRiskReason(
            kind: AtRiskReasonKind.overdue,
            monthsSpan: 2,
            amount: 800,
            eventAt: recent,
          ),
        ],
      ),
      AtRiskStudent(
        studentId: 's2',
        studentName: 'يوسف إبراهيم حسن',
        studentCode: 'ST1002XY',
        phone: '01000000001',
        guardianName: 'ولي أمر يوسف',
        guardianPhone: '01110000001',
        absenceStreak: 3,
        overdueAmount: 0,
        reasons: [
          AtRiskReason(
            kind: AtRiskReasonKind.absence,
            streak: 3,
            groupName: 'رياضيات 2 ثانوي',
            eventAt: recent,
          ),
        ],
      ),
      AtRiskStudent(
        studentId: 's8',
        studentName: 'كريم وليد مصطفى',
        studentCode: 'ST1008XY',
        phone: '01000000007',
        guardianName: 'ولي أمر كريم',
        guardianPhone: '01110000007',
        absenceStreak: 0,
        overdueAmount: 1050,
        reasons: [
          AtRiskReason(
            kind: AtRiskReasonKind.overdue,
            monthsSpan: 3,
            amount: 1050,
            eventAt: recent,
          ),
        ],
      ),
    ]);

    // ---- F2-T2: سجل النشاط ----
    ActivityLogItem log(
      String id,
      int hoursAgo,
      String eventType, {
      String actorId = 'fake-teacher',
      ActivityActorRole role = ActivityActorRole.owner,
      String actorName = 'أ. عبدالله',
      String? entityType,
      String? entityLabel,
      Map<String, dynamic> details = const {},
    }) =>
        ActivityLogItem(
          id: id,
          teacherId: teacherId,
          actorId: actorId,
          actorRole: role,
          actorName: actorName,
          eventType: eventType,
          entityType: entityType,
          entityLabel: entityLabel,
          details: details,
          // توقيت ثابت (لا now) — لقطات النشاط الذهبية حتمية.
          createdAt: DateTime(2026, 11, 28, 18, 30)
              .subtract(Duration(hours: hoursAgo)),
        );
    activityLog.addAll([
      log(
        'log1',
        1,
        'payment_created',
        entityType: 'invoice',
        entityLabel: 'فاتورة أحمد محمد علي',
        details: {'amount': 400, 'receipt': '2026-0101'},
      ),
      log(
        'log2',
        3,
        'attendance_saved',
        entityType: 'session',
        entityLabel: 'فيزياء 3 ثانوي — السبت',
        details: {'student_count': 6},
      ),
      log(
        'log3',
        5,
        'invoices_generated',
        details: {'count': 10, 'skipped': 2},
      ),
      log(
        'log4',
        8,
        'student_archived',
        actorId: 'fake-assistant',
        role: ActivityActorRole.assistant,
        actorName: 'أستاذ سامح',
        entityType: 'student',
        entityLabel: 'زياد عمرو نبيل',
      ),
      log(
        'log5',
        26,
        'proof_approved',
        entityType: 'payment_proof',
        entityLabel: 'إثبات مريم خالد سمير',
        details: {'amount': 350},
      ),
      log(
        'log6',
        30,
        'member_invited',
        entityType: 'member',
        entityLabel: 'أستاذ سامح',
      ),
      log(
        'log7',
        50,
        'cashbox_closed',
        details: {'expected': 1250, 'counted': 1250},
      ),
    ]);

    final nextFriday = _dateOnly(now).add(
      Duration(days: (DateTime.friday - now.weekday + 7) % 7 + 7),
    );
    holidays.add(
      Holiday(
        id: 'h1',
        teacherId: teacherId,
        holidayDate: nextFriday,
        name: 'إجازة رسمية',
        createdAt: created,
      ),
    );
  }

  /// حصص النطاق: توليد حتمي من قواعد المجموعات النشطة + الحصص الإضافية،
  /// مع تطبيق الإلغاءات المسجلة.
  List<Session> sessionsInRange(DateTime from, DateTime to) {
    final start = _dateOnly(from);
    final end = _dateOnly(to);
    final result = <Session>[];
    for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      for (final g in groups) {
        if (g.archivedAt != null) continue;
        if (!g.days.contains(jsDay(d))) continue;
        final id = 'sess-${g.id}-${_dayKey(d)}';
        result.add(
          Session(
            id: id,
            teacherId: teacherId,
            groupId: g.id,
            sessionDate: d,
            startTime: g.startTime,
            durationMinutes: g.durationMinutes,
            kind: SessionKind.regular,
            status: cancelledSessionIds.contains(id)
                ? SessionStatus.cancelled
                : SessionStatus.scheduled,
            createdAt: d,
            updatedAt: d,
          ),
        );
      }
    }
    for (final s in extraSessions) {
      final d = _dateOnly(s.sessionDate);
      if (!d.isBefore(start) && !d.isAfter(end)) {
        result.add(
          cancelledSessionIds.contains(s.id)
              ? Session(
                  id: s.id,
                  teacherId: s.teacherId,
                  groupId: s.groupId,
                  sessionDate: s.sessionDate,
                  startTime: s.startTime,
                  durationMinutes: s.durationMinutes,
                  kind: s.kind,
                  status: SessionStatus.cancelled,
                  note: s.note,
                  createdAt: s.createdAt,
                  updatedAt: s.updatedAt,
                )
              : s,
        );
      }
    }
    result.sort((a, b) {
      final byDate = a.sessionDate.compareTo(b.sessionDate);
      return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
    });
    return result;
  }
}
