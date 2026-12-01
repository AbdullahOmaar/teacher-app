/// موديلات الاستيراد الجماعي — عقود v3.10 ‏§9-12 (هـ)، مرآة
/// `students/api.ts` في الويب حرفيًا (BulkImportRow/BulkImportRowResult).
library;

/// تسجيل ذرّي واحد داخل إنشاء طالب (0082): مجموعة + سعر خاص + حصص مسبقة.
class AtomicEnrollmentInput {
  const AtomicEnrollmentInput({
    required this.groupId,
    this.priceOverride,
    this.prepaidSessions,
  });

  final String groupId;

  /// null = سعر المجموعة الافتراضي.
  final double? priceOverride;
  final int? prepaidSessions;

  Map<String, dynamic> toJson() => {
        'group_id': groupId,
        'price_override': priceOverride,
        'prepaid_sessions': prepaidSessions,
      };
}

/// صف واحد في دفعة الاستيراد الجماعي — نفس حمولة 0082 للصف الواحد.
class BulkImportRow {
  const BulkImportRow({
    required this.rowNumber,
    required this.student,
    this.enrollments = const [],
    this.publicCode,
  });

  /// رقم الصف في مصدره (ملف/نص) — تُطابَق به النتائج.
  final int rowNumber;

  /// حقول الطالب السبعة (الاسم إلزامي؛ الباقي اختياري).
  final BulkStudentInput student;
  final List<AtomicEnrollmentInput> enrollments;

  /// كود عام صريح (ذهاب/إياب التصدير والاستيراد) — null = التريجر يولّد.
  final String? publicCode;
}

/// حقول طالب الاستيراد — مرآة `StudentInput` في الويب شاملةً `paused`
/// (موديل الموبايل العام `StudentInput` بلا الحقل؛ حمولة الاستيراد
/// ترسله صراحة `false` كما الويب).
class BulkStudentInput {
  const BulkStudentInput({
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
  final bool paused;

  Map<String, dynamic> toJson() => {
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

/// نتيجة صف واحد من دالة 0088 — `errorMarker` علامة (marker) لا نص
/// عرض؛ ترجمتها في `mapBulkImportRowError` لمفردات القاموس.
class BulkImportRowResult {
  const BulkImportRowResult({
    required this.rowNumber,
    required this.ok,
    this.studentId,
    this.publicCode,
    this.errorMarker,
  });

  /// نتيجة فشل جاهزة (مقطع فاشل/رد مشوّه/مسار قديم).
  factory BulkImportRowResult.failed(int rowNumber, String marker) =>
      BulkImportRowResult(
        rowNumber: rowNumber,
        ok: false,
        errorMarker: marker,
      );

  final int rowNumber;
  final bool ok;
  final String? studentId;
  final String? publicCode;
  final String? errorMarker;
}

/// سبب معروض للمستخدم كمفتاح ARB + وسائط — طبقة البيانات تتعامل
/// بالمفاتيح فقط (نفس قاعدة `AppError`)، والواجهة تترجم.
/// قيمة وسيطة من نوع `ImportField` تُترجم لتسمية الحقل قبل الإدراج.
class ImportReason {
  const ImportReason(this.arbKey, [this.args = const {}]);

  final String arbKey;
  final Map<String, Object> args;
}
