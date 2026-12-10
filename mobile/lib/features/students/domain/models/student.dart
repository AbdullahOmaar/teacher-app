/// موديلات الطالب — عقود F1-T1 v1.1 (§2-3). منقولة حرفيًا من types/database.ts.
/// كل موديل immutable (حقول final + copyWith).
class Student {
  const Student({
    required this.id,
    required this.teacherId,
    required this.publicCode,
    required this.name,
    this.grade,
    this.school,
    this.paused = false,
    this.phone,
    this.guardianName,
    this.guardianPhone,
    this.levelNote,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Student.fromJson(Map<String, dynamic> json) => Student(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        publicCode: json['public_code'] as String,
        name: json['name'] as String,
        grade: json['grade'] as String?,
        school: json['school'] as String?,
        paused: json['paused'] as bool? ?? false,
        phone: json['phone'] as String?,
        guardianName: json['guardian_name'] as String?,
        guardianPhone: json['guardian_phone'] as String?,
        levelNote: json['level_note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;

  /// كود عشوائي 8 أحرف — يولّده trigger، لا يُرسل عند الإنشاء.
  final String publicCode;
  final String name;
  final String? grade;
  final String? school;
  final bool paused;
  final String? phone;
  final String? guardianName;
  final String? guardianPhone;
  final String? levelNote;
  final DateTime createdAt;
  final DateTime updatedAt;

  Student copyWith({String? name, bool? paused, String? phone}) => Student(
        id: id,
        teacherId: teacherId,
        publicCode: publicCode,
        name: name ?? this.name,
        grade: grade,
        school: school,
        paused: paused ?? this.paused,
        phone: phone ?? this.phone,
        guardianName: guardianName,
        guardianPhone: guardianPhone,
        levelNote: levelNote,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

class StudentInput {
  const StudentInput({
    required this.name,
    this.grade,
    this.school,
    this.phone,
    this.guardianName,
    this.guardianPhone,
    this.levelNote,
    this.paused = false,
  });

  final String name;
  final String? grade;
  final String? school;
  final String? phone;
  final String? guardianName;
  final String? guardianPhone;
  final String? levelNote;

  /// يُحفظ كما هو عند التعديل (مرآة الويب) — لا يُقلب من النموذج.
  final bool paused;

  /// للإرسال للخادم — بلا public_code (يولّده trigger).
  Map<String, dynamic> toJson(String teacherId) => {
        'teacher_id': teacherId,
        'name': name,
        'grade': grade,
        'school': school,
        'phone': phone,
        'guardian_name': guardianName,
        'guardian_phone': guardianPhone,
        'level_note': levelNote,
        'paused': paused,
      };
}

class Enrollment {
  const Enrollment({
    required this.id,
    required this.teacherId,
    required this.studentId,
    required this.groupId,
    this.priceOverride,
    this.prepaidSessions,
    required this.createdAt,
  });

  factory Enrollment.fromJson(Map<String, dynamic> json) => Enrollment(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String,
        groupId: json['group_id'] as String,
        priceOverride: (json['price_override'] as num?)?.toDouble(),
        prepaidSessions: json['prepaid_sessions'] as int?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String studentId;
  final String groupId;

  /// null = سعر المجموعة.
  final double? priceOverride;
  final int? prepaidSessions;
  final DateTime createdAt;
}

/// دخل تسجيل طالب في مجموعة — عقود v1.2 (upsertEnrollment في الويب).
class EnrollmentInput {
  const EnrollmentInput({
    required this.studentId,
    required this.groupId,
    this.priceOverride,
    this.prepaidSessions,
  });

  final String studentId;
  final String groupId;

  /// null = سعر المجموعة.
  final double? priceOverride;
  final int? prepaidSessions;

  Map<String, dynamic> toJson() => {
        'student_id': studentId,
        'group_id': groupId,
        'price_override': priceOverride,
        'prepaid_sessions': prepaidSessions,
      };
}

/// view‏ `student_balances` — محسوب خادميًا، غير مخزّن. لا حساب رصيد في العميل.
class StudentBalance {
  const StudentBalance(
      {required this.teacherId,
      required this.studentId,
      required this.balance,});
  final String teacherId;
  final String studentId;
  final double balance;
}

/// بصمة الطالب — مرآة `fetchStudentFootprint` في الويب: أساس قرار
/// «حذف نهائي أم أرشفة فقط». الحذف مسموح بلا أي فاتورة أو دفعة.
class StudentFootprint {
  const StudentFootprint({
    required this.invoiceCount,
    required this.paymentCount,
    required this.enrollmentCount,
    required this.attendanceCount,
    required this.scoreCount,
  });

  final int invoiceCount;
  final int paymentCount;
  final int enrollmentCount;
  final int attendanceCount;
  final int scoreCount;

  bool get canDelete => invoiceCount == 0 && paymentCount == 0;
}

/// صدام رقم هاتف مع طالب آخر — مرآة `findStudentPhoneClash`:
/// تحذير لا منع (إخوة يشاركون رقم ولي الأمر).
class StudentPhoneClash {
  const StudentPhoneClash({required this.id, required this.name});

  final String id;
  final String name;
}
