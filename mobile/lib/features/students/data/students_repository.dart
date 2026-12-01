import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة StudentsRepository.
abstract class StudentsRepository {
  Future<List<Student>> list(String teacherId);
  Future<Student?> get(String teacherId, String studentId);
  Future<Student> create(String teacherId, StudentInput input);
  Future<Student> update(
    String teacherId,
    String studentId,
    StudentInput input,
  );
  Future<void> delete(String teacherId, String studentId);
  Future<List<Enrollment>> listEnrollments(String teacherId);
  Future<List<Enrollment>> listStudentEnrollments(
    String teacherId,
    String studentId,
  );

  /// 🆕 عقود v1.2 — تسجيل طالب في مجموعة (upsert على student_id, group_id).
  Future<Enrollment> enroll(String teacherId, EnrollmentInput input);
  Future<Map<String, double>> balances(String teacherId);

  // --- عقود v3.10 ‏§9-12 (هـ) — الاستيراد الجماعي ومساراته ---

  /// فحص حدّ ودود قبل الإنشاء الفردي عبر `check_usage_limit`
  /// بمفتاح 'max_students': غياب الـRPC (قبل 0062) ⇒ تخطٍّ صامت؛
  /// البلوغ ⇒ رمي AppError بمفتاح `settings_usage_limit_students_reached`.
  /// خاص بمسارات الإنشاء الفردي — المسار الجماعي لا يستدعيه (حدّه
  /// خادمي صفًّا صفًّا بعلامة `limit_reached`).
  Future<void> assertStudentsLimit(String teacherId);

  /// إنشاء طالب وتسجيله ذريًا عبر دالة 0082 — غيابها (PGRST202)
  /// يسقط لمسار خطوتين (إنشاء + تسجيل). يرمي AppError عند الرفض.
  Future<Student> createStudentWithEnrollments(
    String teacherId,
    BulkStudentInput input,
    List<AtomicEnrollmentInput> enrollments, {
    String? publicCode,
  });

  /// استيراد جماعي عبر دالة 0088 بمقاطع 50 صفًا — لا يرمي لفشل صف
  /// أبدًا: كل صف مدخل له نتيجة واحدة حتمًا. غياب الدالة في المقطع
  /// الأول ⇒ رجوع كامل للمسار القديم صفًّا صفًّا؛ وفي مقطع لاحق ⇒
  /// فشل ذلك المقطع فقط.
  Future<List<BulkImportRowResult>> importStudentsBulk(
    String teacherId,
    List<BulkImportRow> rows,
  );
}
