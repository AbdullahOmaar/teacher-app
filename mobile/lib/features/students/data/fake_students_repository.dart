import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/domain/student_phone_rules.dart';

/// تنفيذ وهمي لـ StudentsRepository بنفس واجهة عقد F1-T1 v1.1 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط؛ البيانات في الذاكرة وقابلة
/// للتعديل حتى تتصرف الشاشات كأنها حية.
class FakeStudentsRepository implements StudentsRepository {
  FakeStudentsRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<Student>> list(String teacherId) async {
    await _delay();
    return List.of(_db.students);
  }

  @override
  Future<Student?> get(String teacherId, String studentId) async {
    await _delay();
    for (final s in _db.students) {
      if (s.id == studentId) return s;
    }
    return null;
  }

  /// نفس قاعدة التنفيذ الحقيقي حرفيًا (تطبيع ثم تحقق قبل الحفظ)
  /// حتى لا يختلف سلوك وضع البيانات الوهمية عن الإنتاج (PAR-03).
  StudentInput _normalizeAndValidatePhones(StudentInput input) {
    final normalized = normalizeStudentInputPhones(input);
    final errorKey = studentPhoneErrorKey(normalized);
    if (errorKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
    }
    return normalized;
  }

  @override
  Future<Student> create(String teacherId, StudentInput input) async {
    final normalized = _normalizeAndValidatePhones(input);
    await _delay();
    final now = DateTime.now();
    final student = Student(
      id: 's-new-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      publicCode: 'ST${9000 + _db.students.length}XY',
      name: normalized.name,
      grade: normalized.grade,
      school: normalized.school,
      phone: normalized.phone,
      guardianName: normalized.guardianName,
      guardianPhone: normalized.guardianPhone,
      levelNote: normalized.levelNote,
      createdAt: now,
      updatedAt: now,
    );
    _db.students.add(student);
    return student;
  }

  @override
  Future<Student> update(
    String teacherId,
    String studentId,
    StudentInput input, {
    DateTime? expectedUpdatedAt,
  }) async {
    final normalized = _normalizeAndValidatePhones(input);
    await _delay();
    final index = _db.students.indexWhere((s) => s.id == studentId);
    final old = _db.students[index];
    if (expectedUpdatedAt != null && old.updatedAt != expectedUpdatedAt) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'students_form_conflict_error',
      );
    }
    final updated = Student(
      id: old.id,
      teacherId: old.teacherId,
      publicCode: old.publicCode,
      name: normalized.name,
      grade: normalized.grade ?? old.grade,
      school: normalized.school ?? old.school,
      paused: old.paused,
      phone: normalized.phone ?? old.phone,
      guardianName: normalized.guardianName ?? old.guardianName,
      guardianPhone: normalized.guardianPhone ?? old.guardianPhone,
      levelNote: normalized.levelNote ?? old.levelNote,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _db.students[index] = updated;
    return updated;
  }

  @override
  Future<void> delete(String teacherId, String studentId) async {
    await _delay();
    _db.students.removeWhere((s) => s.id == studentId);
    _db.enrollments.removeWhere((e) => e.studentId == studentId);
  }

  @override
  Future<List<Enrollment>> listEnrollments(String teacherId) async {
    await _delay();
    return List.of(_db.enrollments);
  }

  @override
  Future<List<Enrollment>> listStudentEnrollments(
    String teacherId,
    String studentId,
  ) async {
    await _delay();
    return _db.enrollments.where((e) => e.studentId == studentId).toList();
  }

  @override
  Future<Enrollment> enroll(String teacherId, EnrollmentInput input) async {
    await _delay();
    final isExisting = _db.enrollments.any(
      (e) => e.studentId == input.studentId && e.groupId == input.groupId,
    );
    if (!isExisting) {
      for (final g in _db.groups) {
        if (g.id != input.groupId) continue;
        if (g.archivedAt != null) {
          throw AppError(
            kind: AppErrorKind.validation,
            arbKey: 'students_enroll_group_archived',
            params: {'name': g.name},
          );
        }
        if (g.capacity != null) {
          final activeIds = _db.students
              .where((s) => !s.paused)
              .map((s) => s.id)
              .toSet();
          final active = _db.enrollments
              .where((e) =>
                  e.groupId == g.id && activeIds.contains(e.studentId),)
              .length;
          if (active >= g.capacity!) {
            throw AppError(
              kind: AppErrorKind.validation,
              arbKey: 'students_enroll_group_full',
              params: {'capacity': g.capacity},
            );
          }
        }
      }
    }
    // upsert على (student_id, group_id) — كما في الويب.
    final existingIndex = _db.enrollments.indexWhere(
      (e) => e.studentId == input.studentId && e.groupId == input.groupId,
    );
    if (existingIndex >= 0) {
      final old = _db.enrollments[existingIndex];
      final updated = Enrollment(
        id: old.id,
        teacherId: teacherId,
        studentId: input.studentId,
        groupId: input.groupId,
        priceOverride: input.priceOverride,
        prepaidSessions: input.prepaidSessions,
        createdAt: old.createdAt,
      );
      _db.enrollments[existingIndex] = updated;
      return updated;
    }
    final now = DateTime.now();
    final enrollment = Enrollment(
      id: 'e-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      studentId: input.studentId,
      groupId: input.groupId,
      priceOverride: input.priceOverride,
      prepaidSessions: input.prepaidSessions,
      createdAt: now,
    );
    _db.enrollments.add(enrollment);
    return enrollment;
  }

  @override
  Future<void> setPaused(
    String teacherId,
    String studentId,
    bool paused,
  ) async {
    await _delay();
    if (!paused) {
      final groupIds = _db.enrollments
          .where((e) => e.studentId == studentId)
          .map((e) => e.groupId)
          .toSet();
      final activeIds =
          _db.students.where((s) => !s.paused).map((s) => s.id).toSet();
      for (final g in _db.groups) {
        if (!groupIds.contains(g.id) || g.capacity == null) continue;
        final active = _db.enrollments
            .where((e) => e.groupId == g.id && activeIds.contains(e.studentId))
            .length;
        if (active >= g.capacity!) {
          throw AppError(
            kind: AppErrorKind.validation,
            arbKey: 'students_detail_unarchive_group_full',
            params: {'group': g.name, 'capacity': g.capacity},
          );
        }
      }
    }
    final i = _db.students.indexWhere((s) => s.id == studentId);
    if (i >= 0) {
      _db.students[i] = _db.students[i].copyWith(paused: paused);
    }
  }

  @override
  Future<void> deleteEnrollment(String teacherId, String enrollmentId) async {
    await _delay();
    _db.enrollments.removeWhere((e) => e.id == enrollmentId);
  }

  @override
  Future<StudentFootprint> footprint(
    String teacherId,
    String studentId,
  ) async {
    await _delay();
    final hasInvoices = _db.balancesMap.containsKey(studentId);
    return StudentFootprint(
      invoiceCount: hasInvoices ? 1 : 0,
      paymentCount: 0,
      enrollmentCount:
          _db.enrollments.where((e) => e.studentId == studentId).length,
      attendanceCount: 0,
      scoreCount: _db.scores.where((s) => s.studentId == studentId).length,
    );
  }

  @override
  Future<StudentPhoneClash?> findPhoneClash(
    String teacherId,
    StudentInput input, {
    String? excludeStudentId,
  }) async {
    await _delay();
    final normalized = normalizeStudentInputPhones(input);
    if (normalized.phone == null && normalized.guardianPhone == null) {
      return null;
    }
    for (final s in _db.students) {
      if (s.id == excludeStudentId) continue;
      if ((normalized.phone != null && s.phone == normalized.phone) ||
          (normalized.guardianPhone != null &&
              s.guardianPhone == normalized.guardianPhone)) {
        return StudentPhoneClash(id: s.id, name: s.name);
      }
    }
    return null;
  }

  @override
  Future<Map<String, double>> balances(String teacherId) async {
    await _delay();
    return Map.of(_db.balancesMap);
  }

  // --- عقود v3.10 ‏§9-12 (هـ) — تنفيذ وهمي بنفس الدلالات ---

  @override
  Future<void> assertStudentsLimit(String teacherId) async {
    await _delay();
    // الوهمي بلا حدّ — الفحص يتخطى دائمًا (كغياب الـRPC).
  }

  @override
  Future<Student> createStudentWithEnrollments(
    String teacherId,
    BulkStudentInput input,
    List<AtomicEnrollmentInput> enrollments, {
    String? publicCode,
  }) async {
    await _delay();
    final phoneErrorKey = studentPhonesErrorKey(
      phone: input.phone,
      guardianPhone: input.guardianPhone,
    );
    if (phoneErrorKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: phoneErrorKey);
    }
    final now = DateTime.now();
    final student = Student(
      id: 's-new-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      publicCode: publicCode ?? 'ST${9000 + _db.students.length}XY',
      name: input.name,
      grade: input.grade,
      school: input.school,
      paused: input.paused,
      phone: input.phone,
      guardianName: input.guardianName,
      guardianPhone: input.guardianPhone,
      levelNote: input.levelNote,
      createdAt: now,
      updatedAt: now,
    );
    _db.students.add(student);
    for (final e in enrollments) {
      await enroll(
        teacherId,
        EnrollmentInput(
          studentId: student.id,
          groupId: e.groupId,
          priceOverride: e.priceOverride,
          prepaidSessions: e.prepaidSessions,
        ),
      );
    }
    return student;
  }

  @override
  Future<List<BulkImportRowResult>> importStudentsBulk(
    String teacherId,
    List<BulkImportRow> rows,
  ) async {
    await _delay();
    final out = <BulkImportRowResult>[];
    for (final r in rows) {
      final code = r.publicCode;
      if (code != null && _db.students.any((s) => s.publicCode == code)) {
        out.add(BulkImportRowResult.failed(r.rowNumber, 'duplicate_code'));
        continue;
      }
      try {
        final created = await createStudentWithEnrollments(
          teacherId,
          r.student,
          r.enrollments,
          publicCode: r.publicCode,
        );
        out.add(BulkImportRowResult(
          rowNumber: r.rowNumber,
          ok: true,
          studentId: created.id,
          publicCode: created.publicCode,
        ),);
      } on AppError catch (e) {
        out.add(BulkImportRowResult.failed(r.rowNumber, 'arb:${e.arbKey}'));
      }
    }
    return out;
  }
}
