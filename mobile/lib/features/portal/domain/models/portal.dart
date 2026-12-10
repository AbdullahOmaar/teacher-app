// موديلات البوابات — عقود v2.1 §8-5 (من portal/accounts.ts + portal/api.ts +
// student-portal/api.ts حرفيًا). توكن الجلسة والروابط الخام لا تُحفظ
// في أي موديل — القاعدة تخزن الهاش فقط، والخام يظهر مرة واحدة.
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';

/// دور ولي الأمر / الطالب في حسابات البوابة.
enum PortalAccountRole {
  guardian,
  student;

  String toDb() => name;

  static PortalAccountRole fromDb(String value) => value == 'student'
      ? PortalAccountRole.student
      : PortalAccountRole.guardian;
}

/// حالة رابط للعرض (tokenStatusOf في الويب).
enum TokenStatus { active, expired, revoked }

/// طالب داخل جلسة بوابة (portal_session_students).
class PortalSessionStudent {
  const PortalSessionStudent({
    required this.id,
    required this.name,
    required this.code,
  });

  factory PortalSessionStudent.fromJson(Map<String, dynamic> json) =>
      PortalSessionStudent(
        id: json['id'] as String,
        name: json['name'] as String,
        code: json['code'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'code': code};

  final String id;
  final String name;
  final String code;
}

/// نتيجة دخول البوابة (portal_login) — الجلسة + الطلاب المرتبطون.
class PortalLoginResult {
  const PortalLoginResult({
    required this.sessionToken,
    required this.role,
    required this.username,
    required this.teacherId,
    required this.studentId,
    required this.students,
  });

  factory PortalLoginResult.fromJson(Map<String, dynamic> json) =>
      PortalLoginResult(
        sessionToken: json['session_token'] as String?,
        role: PortalAccountRole.fromDb(json['role'] as String),
        username: json['username'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String?,
        students: (json['students'] as List? ?? const [])
            .map(
              (e) => PortalSessionStudent.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
      );

  /// توكن الجلسة الخام (90 يومًا) — null في شكل معلومات الجلسة.
  final String? sessionToken;
  final PortalAccountRole role;
  final String username;
  final String teacherId;
  final String? studentId;
  final List<PortalSessionStudent> students;
}

/// معلومات جلسة قائمة — نفس حقول الدخول بلا توكن الجلسة.
typedef PortalSessionInfo = PortalLoginResult;

/// اختيار سنتر واحد في حمولة 0099 — بيانات عرض فقط، لا تحمل أي سر،
/// ولا تظهر إلا بعد تحقق كلمة السر خادميًا (PortalLoginChoice).
class PortalLoginChoice {
  const PortalLoginChoice({
    required this.accountId,
    required this.teacherId,
    required this.teacherName,
    required this.role,
    required this.studentName,
  });

  /// تحقق شكل صارم (isPortalLoginChoice) — المشوّه يرجع null فيُسقط.
  static PortalLoginChoice? tryFromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final accountId = value['account_id'];
    final teacherId = value['teacher_id'];
    final teacherName = value['teacher_name'];
    final role = value['role'];
    final studentName = value['student_name'];
    if (accountId is! String || accountId.isEmpty) return null;
    if (teacherId is! String || teacherId.isEmpty) return null;
    if (teacherName is! String) return null;
    if (role != 'student' && role != 'guardian') return null;
    if (studentName != null && studentName is! String) return null;
    return PortalLoginChoice(
      accountId: accountId,
      teacherId: teacherId,
      teacherName: teacherName,
      role: PortalAccountRole.fromDb(role as String),
      studentName: studentName as String?,
    );
  }

  final String accountId;
  final String teacherId;
  final String teacherName;
  final PortalAccountRole role;
  final String? studentName;
}

/// مآلات الدخول الثلاثة (0099 — resolveLoginOutcome حرفيًا): جلسة
/// فورية، أو قائمة سناتر للاختيار، أو خطأ برسالة الخادم العامة.
enum LoginOutcomeKind { session, choices, error }

class LoginOutcome {
  const LoginOutcome._(this.kind, {this.result, this.choices, this.message});

  factory LoginOutcome.resolve(Map<String, dynamic>? json) {
    final error = json?['error'];
    if (error is String) {
      return LoginOutcome._(LoginOutcomeKind.error, message: error);
    }
    if (json?['needs_choice'] == true) {
      final raw = json?['choices'];
      final choices = raw is List
          ? raw
              .map(PortalLoginChoice.tryFromJson)
              .whereType<PortalLoginChoice>()
              .toList()
          : <PortalLoginChoice>[];
      // قائمة أقصر من اثنين/فاسدة = حمولة غير متوقعة — خطأ التوجيه
      // المصمم القديم بدل منتقي ناقص (كما الويب حرفيًا).
      if (choices.length < 2) {
        return const LoginOutcome._(
          LoginOutcomeKind.error,
          message: 'multiple accounts match',
        );
      }
      return LoginOutcome._(LoginOutcomeKind.choices, choices: choices);
    }
    final token = json?['session_token'];
    if (json != null && token is String && token.isNotEmpty) {
      return LoginOutcome._(
        LoginOutcomeKind.session,
        result: PortalLoginResult.fromJson(json),
      );
    }
    return const LoginOutcome._(
      LoginOutcomeKind.error,
      message: 'unexpected response',
    );
  }

  final LoginOutcomeKind kind;
  final PortalLoginResult? result;
  final List<PortalLoginChoice>? choices;
  final String? message;
}

/// شكل نتيجة الـ claim (0056 الكاملة أو 0044 القديمة).
enum ClaimKind { session, legacy }

class ClaimOutcome {
  const ClaimOutcome({
    required this.kind,
    required this.username,
    this.sessionToken,
    this.accountId,
  });

  /// مرآة resolveClaimOutcome في الويب: جلسة كاملة إن وُجد توكن،
  /// وإلا الشكل القديم (الرابط يبقى صالحًا).
  factory ClaimOutcome.resolve(Map<String, dynamic> json) {
    final username = json['username'] as String? ?? '';
    final token = json['session_token'] as String?;
    if (token != null && token.isNotEmpty) {
      return ClaimOutcome(
        kind: ClaimKind.session,
        username: username,
        sessionToken: token,
        accountId: json['account_id'] as String? ?? '',
      );
    }
    return ClaimOutcome(kind: ClaimKind.legacy, username: username);
  }

  final ClaimKind kind;
  final String username;
  final String? sessionToken;
  final String? accountId;
}

/// صف حساب بوابة (ACCOUNT_COLS — بلا password_hash أبدًا).
class PortalAccount {
  const PortalAccount({
    required this.id,
    required this.teacherId,
    required this.studentId,
    required this.guardianId,
    required this.role,
    required this.username,
    required this.isActive,
    required this.lastLoginAt,
    required this.createdAt,
  });

  factory PortalAccount.fromJson(Map<String, dynamic> json) => PortalAccount(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String?,
        guardianId: json['guardian_id'] as String?,
        role: PortalAccountRole.fromDb(json['role'] as String),
        username: json['username'] as String,
        isActive: json['is_active'] as bool? ?? true,
        lastLoginAt: json['last_login_at'] as String?,
        createdAt: json['created_at'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'student_id': studentId,
        'guardian_id': guardianId,
        'role': role.toDb(),
        'username': username,
        'is_active': isActive,
        'last_login_at': lastLoginAt,
        'created_at': createdAt,
      };

  final String id;
  final String teacherId;
  final String? studentId;
  final String? guardianId;
  final PortalAccountRole role;
  final String username;
  final bool isActive;
  final String? lastLoginAt;
  final String createdAt;
}

/// مفاتيح أقسام بوابة ولي الأمر القابلة للإخفاء (3A-385).
enum GuardianSectionKey { attendance, scores, notes, money, groups }

/// مفاتيح أقسام بوابة الطالب القابلة للإخفاء (content — 0133).
enum StudentSectionKey { schedule, homework, grades, money, content }

/// مدة الرابط الافتراضية.
const int tokenTtlDays = 30;

/// clampTtlDays في tokenLifecycle.ts: null/غير منتهٍ ← 30؛ 1..365.
/// (هنا لا في portal_helpers — لأن PortalAccessSettings يستخدمها
/// والاستيراد العكسي دائري).
int clampTtlDays(Object? value) {
  if (value == null) return tokenTtlDays;
  final n = value is num ? value.toDouble() : double.tryParse(value.toString());
  if (n == null || n.isNaN || n.isInfinite) return tokenTtlDays;
  return n.floor().clamp(1, 365);
}

/// إعدادات دخول البوابات (teacher_settings — أعمدة 0037).
class PortalAccessSettings {
  const PortalAccessSettings({
    required this.ttlDays,
    required this.guardian,
    required this.student,
  });

  /// الغائب/الشاذ = الافتراضي الآمن (ظاهر/30) كما في الويب.
  factory PortalAccessSettings.fromRow(Map<String, dynamic>? row) {
    bool flag(String col) => row?[col] != false;
    return PortalAccessSettings(
      ttlDays: clampTtlDays(row?['portal_link_ttl_days']),
      guardian: {
        GuardianSectionKey.attendance: flag('portal_guardian_show_attendance'),
        GuardianSectionKey.scores: flag('portal_guardian_show_scores'),
        GuardianSectionKey.notes: flag('portal_guardian_show_notes'),
        GuardianSectionKey.money: flag('portal_guardian_show_money'),
        GuardianSectionKey.groups: flag('portal_guardian_show_groups'),
      },
      student: {
        StudentSectionKey.schedule: flag('portal_student_show_schedule'),
        StudentSectionKey.homework: flag('portal_student_show_homework'),
        StudentSectionKey.grades: flag('portal_student_show_grades'),
        StudentSectionKey.money: flag('portal_student_show_money'),
        StudentSectionKey.content: flag('portal_student_show_content'),
      },
    );
  }

  Map<String, dynamic> toColumns() => {
        'portal_link_ttl_days': ttlDays,
        'portal_guardian_show_attendance':
            guardian[GuardianSectionKey.attendance],
        'portal_guardian_show_scores': guardian[GuardianSectionKey.scores],
        'portal_guardian_show_notes': guardian[GuardianSectionKey.notes],
        'portal_guardian_show_money': guardian[GuardianSectionKey.money],
        'portal_guardian_show_groups': guardian[GuardianSectionKey.groups],
        'portal_student_show_schedule': student[StudentSectionKey.schedule],
        'portal_student_show_homework': student[StudentSectionKey.homework],
        'portal_student_show_grades': student[StudentSectionKey.grades],
        'portal_student_show_money': student[StudentSectionKey.money],
        'portal_student_show_content': student[StudentSectionKey.content],
      };

  final int ttlDays;
  final Map<GuardianSectionKey, bool> guardian;
  final Map<StudentSectionKey, bool> student;
}

/// صف رابط بوابة ولي أمر (TOKEN_COLS — بلا token_hash أبدًا).
class GuardianAccessToken {
  const GuardianAccessToken({
    required this.id,
    required this.teacherId,
    required this.guardianId,
    required this.studentId,
    required this.expiresAt,
    required this.revokedAt,
    required this.lastUsedAt,
    required this.createdAt,
  });

  factory GuardianAccessToken.fromJson(Map<String, dynamic> json) =>
      GuardianAccessToken(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        guardianId: json['guardian_id'] as String,
        studentId: json['student_id'] as String,
        expiresAt: json['expires_at'] as String,
        revokedAt: json['revoked_at'] as String?,
        lastUsedAt: json['last_used_at'] as String?,
        createdAt: json['created_at'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'guardian_id': guardianId,
        'student_id': studentId,
        'expires_at': expiresAt,
        'revoked_at': revokedAt,
        'last_used_at': lastUsedAt,
        'created_at': createdAt,
      };

  final String id;
  final String teacherId;
  final String guardianId;
  final String studentId;
  final String expiresAt;
  final String? revokedAt;
  final String? lastUsedAt;
  final String createdAt;
}

/// صف رابط بوابة طالب (TOKEN_COLS — بلا token_hash أبدًا).
class StudentAccessToken {
  const StudentAccessToken({
    required this.id,
    required this.teacherId,
    required this.studentId,
    required this.expiresAt,
    required this.revokedAt,
    required this.lastUsedAt,
    required this.createdAt,
  });

  factory StudentAccessToken.fromJson(Map<String, dynamic> json) =>
      StudentAccessToken(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String,
        expiresAt: json['expires_at'] as String,
        revokedAt: json['revoked_at'] as String?,
        lastUsedAt: json['last_used_at'] as String?,
        createdAt: json['created_at'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'student_id': studentId,
        'expires_at': expiresAt,
        'revoked_at': revokedAt,
        'last_used_at': lastUsedAt,
        'created_at': createdAt,
      };

  final String id;
  final String teacherId;
  final String studentId;
  final String expiresAt;
  final String? revokedAt;
  final String? lastUsedAt;
  final String createdAt;
}

/// الهوية البيضاء في البوابة (0008) — كل الحقول اختيارية.
class PortalBrand {
  const PortalBrand({
    required this.name,
    required this.logoUrl,
    required this.accent,
    required this.showMascot,
  });

  /// الاسم التجاري يتقدم اسم المدرس؛ غياب القسم كله = الافتراضي.
  factory PortalBrand.fromJson(Map<String, dynamic>? json) {
    final name = (json?['name'] as String?)?.trim();
    final teacherName = (json?['teacher_name'] as String?)?.trim();
    return PortalBrand(
      name: (name != null && name.isNotEmpty)
          ? name
          : (teacherName != null && teacherName.isNotEmpty
              ? teacherName
              : null),
      logoUrl: null,
      accent: _validAccent(json?['accent'] as String?),
      showMascot: json?['show_mascot'] != false,
    );
  }

  /// logo_url يُبنى من المسار في طبقة العرض (brandLogoUrl) — هنا يُحفظ
  /// المسار الخام فقط عبر fromJsonWithLogo عند الحاجة.
  factory PortalBrand.fromJsonWithLogo(
    Map<String, dynamic>? json,
    String? logoUrl,
  ) {
    final brand = PortalBrand.fromJson(json);
    return PortalBrand(
      name: brand.name,
      logoUrl: logoUrl,
      accent: brand.accent,
      showMascot: brand.showMascot,
    );
  }

  static String? _validAccent(String? value) {
    if (value == null) return null;
    final v = value.trim().toLowerCase();
    if (RegExp(r'^#[0-9a-f]{6}$').hasMatch(v)) return v;
    return null;
  }

  final String? name;
  final String? logoUrl;
  final String? accent;
  final bool showMascot;
}

class PortalGroup {
  const PortalGroup({
    required this.name,
    required this.days,
    required this.startTime,
    required this.slots,
    required this.room,
    required this.links,
  });

  factory PortalGroup.fromJson(Map<String, dynamic> json) => PortalGroup(
        name: json['name'] as String,
        days: (json['days'] as List? ?? const [])
            .map((d) => (d as num).toInt())
            .toList(),
        startTime: json['start_time'] as String,
        slots: (json['slots'] as List? ?? const [])
            .map((s) => s as Map<String, dynamic>)
            .toList(),
        room: json['room'] as String?,
        links: (json['links'] as List? ?? const [])
            .map((l) => l as String)
            .toList(),
      );

  final String name;
  final List<int> days;
  final String startTime;

  /// المواعيد الأسبوعية الكاملة (3A-926) — تُعرض سطرًا لكل موعد.
  final List<Map<String, dynamic>> slots;
  final String? room;
  final List<String> links;
}

class PortalScore {
  const PortalScore({
    required this.title,
    required this.date,
    required this.score,
    required this.maxScore,
  });

  factory PortalScore.fromJson(Map<String, dynamic> json) => PortalScore(
        title: json['title'] as String,
        date: json['date'] as String,
        score: _num(json['score']),
        maxScore: _num(json['max_score']),
      );

  final String title;
  final String date;
  final double score;
  final double maxScore;
}

class PortalNote {
  const PortalNote({required this.date, required this.text});

  factory PortalNote.fromJson(Map<String, dynamic> json) => PortalNote(
        date: json['date'] as String,
        text: json['text'] as String,
      );

  final String date;
  final String text;
}

class PortalAttendance {
  const PortalAttendance({
    required this.date,
    required this.groupName,
    required this.status,
  });

  factory PortalAttendance.fromJson(Map<String, dynamic> json) =>
      PortalAttendance(
        date: json['date'] as String,
        groupName: json['group_name'] as String,
        status: json['status'] as String,
      );

  final String date;
  final String groupName;

  /// 'p' | 'a' | 'l' | 'm'.
  final String status;
}

/// عرض بوابة ولي الأمر كما يعيده portal_build_overview حرفيًا.
class PortalOverview {
  const PortalOverview({
    required this.studentName,
    required this.studentCode,
    required this.studentGrade,
    required this.brand,
    required this.sections,
    required this.attendanceRate,
    required this.balance,
    required this.hasInvoices,
    required this.groups,
    required this.latestScores,
    required this.notes,
    required this.recentAttendance,
  });

  factory PortalOverview.fromJson(Map<String, dynamic> json) {
    final student = json['student'] as Map<String, dynamic>;
    final sections = json['sections'] as Map<String, dynamic>? ?? {};
    return PortalOverview(
      studentName: student['name'] as String,
      studentCode: student['code'] as String,
      studentGrade: student['grade'] as String?,
      brand: PortalBrand.fromJson(json['brand'] as Map<String, dynamic>?),
      sections: {
        for (final k in GuardianSectionKey.values) k: sections[k.name] != false,
      },
      attendanceRate: json['attendance_rate'] == null
          ? null
          : _num(json['attendance_rate']),
      balance: _num(json['balance']),
      hasInvoices: json['has_invoices'] != false,
      groups: (json['groups'] as List? ?? const [])
          .map((g) => PortalGroup.fromJson(g as Map<String, dynamic>))
          .toList(),
      latestScores: (json['latest_scores'] as List? ?? const [])
          .map((s) => PortalScore.fromJson(s as Map<String, dynamic>))
          .toList(),
      notes: (json['notes'] as List? ?? const [])
          .map((n) => PortalNote.fromJson(n as Map<String, dynamic>))
          .toList(),
      recentAttendance: (json['recent_attendance'] as List? ?? const [])
          .map((a) => PortalAttendance.fromJson(a as Map<String, dynamic>))
          .toList(),
    );
  }

  final String studentName;
  final String studentCode;
  final String? studentGrade;
  final PortalBrand brand;
  final Map<GuardianSectionKey, bool> sections;
  final double? attendanceRate;
  final double balance;
  final bool hasInvoices;
  final List<PortalGroup> groups;
  final List<PortalScore> latestScores;
  final List<PortalNote> notes;
  final List<PortalAttendance> recentAttendance;
}

/// حالة مال الطالب المعروضة في البوابة (3A-925 بند ٤).
enum PortalMoneyState { due, paid, none }

PortalMoneyState portalMoneyState({
  required double balance,
  required bool hasInvoices,
}) {
  if (balance > 0) return PortalMoneyState.due;
  return hasInvoices ? PortalMoneyState.paid : PortalMoneyState.none;
}

class StudentPortalSession {
  const StudentPortalSession({
    required this.date,
    required this.startTime,
    required this.durationMinutes,
    required this.kind,
    required this.groupName,
    required this.room,
  });

  factory StudentPortalSession.fromJson(Map<String, dynamic> json) =>
      StudentPortalSession(
        date: json['date'] as String,
        startTime: json['start_time'] as String,
        durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 0,
        kind: json['kind'] as String,
        groupName: json['group_name'] as String,
        room: json['room'] as String?,
      );

  final String date;
  final String startTime;
  final int durationMinutes;

  /// 'regular' | 'extra' | 'moved'.
  final String kind;
  final String groupName;
  final String? room;
}

class StudentPortalHomework {
  const StudentPortalHomework({
    required this.date,
    required this.groupName,
    required this.status,
    required this.homeworkDone,
  });

  factory StudentPortalHomework.fromJson(Map<String, dynamic> json) =>
      StudentPortalHomework(
        date: json['date'] as String,
        groupName: json['group_name'] as String,
        status: json['status'] as String,
        homeworkDone: json['homework_done'] as bool? ?? false,
      );

  final String date;
  final String groupName;
  final String status;
  final bool homeworkDone;
}

class StudentPortalGrade {
  const StudentPortalGrade({
    required this.title,
    required this.type,
    required this.date,
    required this.score,
    required this.maxScore,
    required this.passScore,
    required this.source,
  });

  factory StudentPortalGrade.fromJson(Map<String, dynamic> json) =>
      StudentPortalGrade(
        title: json['title'] as String,
        type: json['type'] as String,
        date: json['date'] as String,
        score: _num(json['score']),
        maxScore: _num(json['max_score']),
        passScore: _num(json['pass_score']),
        source: json['source'] as String,
      );

  final String title;
  final String type;
  final String date;
  final double score;
  final double maxScore;
  final double passScore;
  final String source;
}

class StudentPortalExamResult {
  const StudentPortalExamResult({
    required this.title,
    required this.attemptNo,
    required this.score,
    required this.maxScore,
    required this.pct,
    required this.submittedAt,
    required this.scorePosted,
  });

  factory StudentPortalExamResult.fromJson(Map<String, dynamic> json) =>
      StudentPortalExamResult(
        title: json['title'] as String,
        attemptNo: (json['attempt_no'] as num?)?.toInt() ?? 0,
        score: _num(json['score']),
        maxScore: _num(json['max_score']),
        pct: _num(json['pct']),
        submittedAt: json['submitted_at'] as String,
        scorePosted: json['score_posted'] as bool? ?? false,
      );

  final String title;
  final int attemptNo;
  final double score;
  final double maxScore;
  final double pct;
  final String submittedAt;
  final bool scorePosted;
}

class StudentPortalInvoice {
  const StudentPortalInvoice({
    required this.periodMonth,
    required this.groupName,
    required this.total,
    required this.paid,
    required this.balance,
    required this.isPaid,
  });

  factory StudentPortalInvoice.fromJson(Map<String, dynamic> json) =>
      StudentPortalInvoice(
        periodMonth: json['period_month'] as String,
        groupName: json['group_name'] as String,
        total: _num(json['total']),
        paid: _num(json['paid']),
        balance: _num(json['balance']),
        isPaid: json['is_paid'] as bool? ?? false,
      );

  final String periodMonth;
  final String groupName;
  final double total;
  final double paid;
  final double balance;
  final bool isPaid;
}

class StudentPortalPayment {
  const StudentPortalPayment({
    required this.amount,
    required this.method,
    required this.paidOn,
    required this.receiptNo,
  });

  factory StudentPortalPayment.fromJson(Map<String, dynamic> json) =>
      StudentPortalPayment(
        amount: _num(json['amount']),
        method: paymentMethodFromDb(json['method'] as String),
        paidOn: json['paid_on'] as String,
        receiptNo: json['receipt_no'] as String,
      );

  final double amount;
  final PaymentMethod method;
  final String paidOn;
  final String receiptNo;
}

/// درس منشور داخل كورس/قائمة (PublicProfileLesson — 0113).
class PortalContentLesson {
  const PortalContentLesson({
    required this.id,
    required this.title,
    required this.kind,
    required this.externalUrl,
    required this.body,
    required this.durationLabel,
  });

  final String id;
  final String title;

  /// 'video' | 'pdf' | 'article'.
  final String kind;
  final String? externalUrl;
  final String? body;
  final String? durationLabel;
}

/// عنصر كورس/قائمة منشور (PublicProfileLinkItem — parseCourseItems
/// بصرامته: بلا id/title/external_url يُسقط، والدروس المشوّهة تُسقط).
class PortalContentItem {
  const PortalContentItem({
    required this.id,
    required this.title,
    required this.description,
    required this.externalUrl,
    required this.lessons,
  });

  static PortalContentItem? tryFromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = value['id'];
    final title = value['title'];
    final url = value['external_url'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.isEmpty) return null;
    if (url is! String || url.isEmpty) return null;
    final description = value['description'];
    return PortalContentItem(
      id: id,
      title: title,
      description: description is String ? description : null,
      externalUrl: url,
      lessons: _parseLessons(value['lessons']),
    );
  }

  static List<PortalContentLesson> _parseLessons(Object? value) {
    if (value is! List) return const [];
    final out = <PortalContentLesson>[];
    for (final item in value) {
      if (item is! Map<String, dynamic>) continue;
      final id = item['id'];
      final title = item['title'];
      final kind = item['lesson_kind'];
      if (id is! String || id.isEmpty) continue;
      if (title is! String || title.isEmpty) continue;
      if (kind != 'video' && kind != 'pdf' && kind != 'article') continue;
      final externalUrl = item['external_url'];
      final body = item['body'];
      if (kind == 'article' ? body is! String : externalUrl is! String) {
        continue;
      }
      final duration = item['duration_label'];
      out.add(
        PortalContentLesson(
          id: id,
          title: title,
          kind: kind as String,
          externalUrl: externalUrl is String ? externalUrl : null,
          body: body is String ? body : null,
          durationLabel: duration is String ? duration : null,
        ),
      );
    }
    return out;
  }

  final String id;
  final String title;
  final String? description;
  final String externalUrl;
  final List<PortalContentLesson> lessons;
}

/// محتوى المدرس المنشور لبوابة الطالب (0133) — الغياب = قوائم فارغة.
class StudentPortalContent {
  const StudentPortalContent({required this.courses, required this.playlists});

  factory StudentPortalContent.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      return const StudentPortalContent(courses: [], playlists: []);
    }
    List<PortalContentItem> items(Object? raw) => raw is List
        ? raw
            .map(PortalContentItem.tryFromJson)
            .whereType<PortalContentItem>()
            .toList()
        : const [];
    return StudentPortalContent(
      courses: items(value['courses']),
      playlists: items(value['playlists']),
    );
  }

  final List<PortalContentItem> courses;
  final List<PortalContentItem> playlists;

  bool get isEmpty => courses.isEmpty && playlists.isEmpty;
}

/// عرض بوابة الطالب كما يعيده student_portal_build_overview حرفيًا.
class StudentPortalOverview {
  const StudentPortalOverview({
    required this.studentName,
    required this.studentCode,
    required this.studentGrade,
    required this.brand,
    required this.sections,
    required this.attendanceRate,
    required this.balance,
    required this.groups,
    required this.upcomingSessions,
    required this.homework,
    required this.homeworkMarked,
    required this.homeworkSubmitted,
    required this.grades,
    required this.examResults,
    required this.invoices,
    required this.recentPayments,
    this.content = const StudentPortalContent(courses: [], playlists: []),
  });

  factory StudentPortalOverview.fromJson(Map<String, dynamic> json) {
    final student = json['student'] as Map<String, dynamic>;
    final sections = json['sections'] as Map<String, dynamic>? ?? {};
    final summary = json['homework_summary'] as Map<String, dynamic>?;
    return StudentPortalOverview(
      studentName: student['name'] as String,
      studentCode: student['code'] as String,
      studentGrade: student['grade'] as String?,
      brand: PortalBrand.fromJson(json['brand'] as Map<String, dynamic>?),
      sections: {
        for (final k in StudentSectionKey.values) k: sections[k.name] != false,
      },
      attendanceRate: json['attendance_rate'] == null
          ? null
          : _num(json['attendance_rate']),
      balance: _num(json['balance']),
      groups: (json['groups'] as List? ?? const [])
          .map((g) => PortalGroup.fromJson(g as Map<String, dynamic>))
          .toList(),
      upcomingSessions: (json['upcoming_sessions'] as List? ?? const [])
          .map((s) => StudentPortalSession.fromJson(s as Map<String, dynamic>))
          .toList(),
      homework: (json['homework'] as List? ?? const [])
          .map((h) => StudentPortalHomework.fromJson(h as Map<String, dynamic>))
          .toList(),
      homeworkMarked: _num(summary?['marked']),
      homeworkSubmitted: _num(summary?['submitted']),
      grades: (json['grades'] as List? ?? const [])
          .map((g) => StudentPortalGrade.fromJson(g as Map<String, dynamic>))
          .toList(),
      examResults: (json['exam_results'] as List? ?? const [])
          .map(
            (r) =>
                StudentPortalExamResult.fromJson(r as Map<String, dynamic>),
          )
          .toList(),
      invoices: (json['invoices'] as List? ?? const [])
          .map((i) => StudentPortalInvoice.fromJson(i as Map<String, dynamic>))
          .toList(),
      recentPayments: (json['recent_payments'] as List? ?? const [])
          .map((p) => StudentPortalPayment.fromJson(p as Map<String, dynamic>))
          .toList(),
      content: StudentPortalContent.fromJson(json['content']),
    );
  }

  final String studentName;
  final String studentCode;
  final String? studentGrade;
  final PortalBrand brand;
  final Map<StudentSectionKey, bool> sections;
  final double? attendanceRate;
  final double balance;
  final List<PortalGroup> groups;
  final List<StudentPortalSession> upcomingSessions;
  final List<StudentPortalHomework> homework;
  final double homeworkMarked;
  final double homeworkSubmitted;
  final List<StudentPortalGrade> grades;
  final List<StudentPortalExamResult> examResults;
  final List<StudentPortalInvoice> invoices;
  final List<StudentPortalPayment> recentPayments;
  final StudentPortalContent content;
}

/// إثبات دفع في بوابة ولي الأمر — المرفوعة فعليًا فقط.
class PortalProof {
  const PortalProof({
    required this.id,
    required this.amount,
    required this.method,
    required this.status,
    required this.rejectionReason,
    required this.createdAt,
    required this.reviewedAt,
  });

  factory PortalProof.fromJson(Map<String, dynamic> json) => PortalProof(
        id: json['id'] as String,
        amount: _num(json['amount']),
        method: paymentMethodFromDb(json['method'] as String),
        status: paymentProofStatusFromDb(json['status'] as String),
        rejectionReason: json['rejection_reason'] as String?,
        createdAt: json['created_at'] as String,
        reviewedAt: json['reviewed_at'] as String?,
      );

  final String id;
  final double amount;
  final PaymentMethod method;
  final PaymentProofStatus status;
  final String? rejectionReason;
  final String createdAt;
  final String? reviewedAt;
}

/// تنبيه بوابة ولي الأمر (0012/0050).
class PortalNotification {
  const PortalNotification({
    required this.id,
    required this.kind,
    required this.eventAt,
    required this.readAt,
    required this.sessionDate,
    required this.startTime,
    required this.groupName,
    required this.invoicePeriod,
    required this.invoiceTotal,
    required this.invoiceBalance,
  });

  factory PortalNotification.fromJson(Map<String, dynamic> json) =>
      PortalNotification(
        id: json['id'] as String,
        kind: json['kind'] as String,
        eventAt: json['event_at'] as String,
        readAt: json['read_at'] as String?,
        sessionDate: json['session_date'] as String?,
        startTime: json['start_time'] as String?,
        groupName: json['group_name'] as String?,
        invoicePeriod: json['invoice_period'] as String?,
        invoiceTotal:
            json['invoice_total'] == null ? null : _num(json['invoice_total']),
        invoiceBalance: json['invoice_balance'] == null
            ? null
            : _num(json['invoice_balance']),
      );

  final String id;

  /// 'arrived' | 'left' | 'absence' | 'invoice_issued'.
  final String kind;
  final String eventAt;
  final String? readAt;
  final String? sessionDate;
  final String? startTime;
  final String? groupName;
  final String? invoicePeriod;
  final double? invoiceTotal;
  final double? invoiceBalance;
}

class PortalNotificationsResult {
  const PortalNotificationsResult({
    required this.notifications,
    required this.unreadCount,
  });

  factory PortalNotificationsResult.fromJson(Map<String, dynamic> json) =>
      PortalNotificationsResult(
        notifications: (json['notifications'] as List? ?? const [])
            .map((n) => PortalNotification.fromJson(n as Map<String, dynamic>))
            .toList(),
        unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      );

  final List<PortalNotification> notifications;
  final int unreadCount;
}

double _num(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}
