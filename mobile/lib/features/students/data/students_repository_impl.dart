import 'dart:async';

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/domain/student_phone_rules.dart';

/// تنفيذ StudentsRepository — أعمدة الويب حرفيًا (features/students/api.ts).
class StudentsRepositoryImpl implements StudentsRepository {
  StudentsRepositoryImpl(this._service, {ActivityWriter? activityWriter})
      : _activityWriter = activityWriter;

  final SupabaseService _service;
  final ActivityWriter? _activityWriter;

  void _log(String teacherId, ActivityEvent event) {
    final writer = _activityWriter;
    if (writer != null) unawaited(writer.logActivity(teacherId, event));
  }

  static const String studentCols =
      'id, teacher_id, public_code, name, grade, school, paused, phone, guardian_name, guardian_phone, level_note, created_at, updated_at';
  static const String enrollmentCols =
      'id, teacher_id, student_id, group_id, price_override, prepaid_sessions, created_at';

  @override
  Future<List<Student>> list(String teacherId) async {
    final rows = await _service.select(
      'students',
      columns: studentCols,
      filters: {'teacher_id': teacherId},
    );
    return rows.map(Student.fromJson).toList();
  }

  @override
  Future<Student?> get(String teacherId, String studentId) async {
    final rows = await _service.select(
      'students',
      columns: studentCols,
      filters: {'teacher_id': teacherId, 'id': studentId},
    );
    return rows.isEmpty ? null : Student.fromJson(rows.first);
  }

  /// تطبيع الموبايلات ثم التحقق منها قبل أي كتابة — مرآة مسار
  /// الويب في `students/api.ts` (normalizeStudentInput ثم
  /// validateStudentPhones): غير الصالح يرمي AppError بمفتاح ARB
  /// فتعرضه الواجهة رسالة مصممة، ولا يُحفَظ رقم خام أبدًا (PAR-03).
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
    final row =
        await _service.insertRow('students', normalized.toJson(teacherId));
    return Student.fromJson(row);
  }

  @override
  Future<Student> update(
    String teacherId,
    String studentId,
    StudentInput input, {
    DateTime? expectedUpdatedAt,
  }) async {
    final normalized = _normalizeAndValidatePhones(input);
    try {
      final row = await _service.updateRow(
        'students',
        normalized.toJson(teacherId),
        filters: {
          'teacher_id': teacherId,
          'id': studentId,
          if (expectedUpdatedAt != null)
            'updated_at': expectedUpdatedAt.toUtc().toIso8601String(),
        },
      );
      return Student.fromJson(row);
    } on AppError catch (e) {
      // صفر صفوف مع شرط updated_at = تغيّر الصف في مكان آخر (MR-D15).
      if (expectedUpdatedAt != null && e.postgresCode == 'PGRST116') {
        throw const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'students_form_conflict_error',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> delete(String teacherId, String studentId) async {
    Student? before;
    try {
      before = await get(teacherId, studentId);
    } catch (_) {
      before = null;
    }
    await _service.deleteRow(
      'students',
      filters: {'teacher_id': teacherId, 'id': studentId},
    );
    _log(
      teacherId,
      ActivityEvent(
        type: ActivityEventType.studentDeleted,
        entityType: 'student',
        entityId: studentId,
        entityLabel: before?.name,
        details: {
          if (before != null) 'student_code': before.publicCode,
        },
      ),
    );
  }

  @override
  Future<void> setPaused(
    String teacherId,
    String studentId,
    bool paused,
  ) async {
    if (!paused) await _assertRestoreCapacity(teacherId, studentId);
    Student? before;
    try {
      before = await get(teacherId, studentId);
    } catch (_) {
      before = null;
    }
    await _service.updateRow(
      'students',
      {'paused': paused},
      filters: {'teacher_id': teacherId, 'id': studentId},
    );
    _log(
      teacherId,
      ActivityEvent(
        type: paused
            ? ActivityEventType.studentArchived
            : ActivityEventType.studentUnarchived,
        entityType: 'student',
        entityId: studentId,
        entityLabel: before?.name,
        details: {
          if (before != null) 'student_code': before.publicCode,
        },
      ),
    );
  }

  /// حارس سعة الاستئناف (MR-D32): كل مجموعة للطالب لازم فيها كرسي
  /// شاغر؛ العدّ للنشطين فقط فالمؤرشف لا يُحسب ضد نفسه.
  Future<void> _assertRestoreCapacity(
    String teacherId,
    String studentId,
  ) async {
    final enrollments = await listStudentEnrollments(teacherId, studentId);
    final groupIds = enrollments.map((e) => e.groupId).toSet().toList();
    if (groupIds.isEmpty) return;
    final groups = await _service.selectIn(
      'groups',
      columns: 'id, name, capacity',
      filters: {'teacher_id': teacherId},
      inColumn: 'id',
      inValues: groupIds,
    );
    for (final g in groups) {
      final capacity = (g['capacity'] as num?)?.toInt();
      if (capacity == null) continue;
      final active = await _activeEnrollmentCount(
        teacherId,
        g['id'] as String,
      );
      if (active >= capacity) {
        throw AppError(
          kind: AppErrorKind.validation,
          arbKey: 'students_detail_unarchive_group_full',
          params: {'group': g['name'], 'capacity': capacity},
        );
      }
    }
  }

  /// عدد النشطين في مجموعة: تسجيلات طلاب غير موقوفين فقط.
  Future<int> _activeEnrollmentCount(String teacherId, String groupId) async {
    final rows = await _service.select(
      'enrollments',
      columns: 'student_id',
      filters: {'teacher_id': teacherId, 'group_id': groupId},
    );
    if (rows.isEmpty) return 0;
    final ids = rows.map((r) => r['student_id'] as String).toSet().toList();
    final students = await _service.selectIn(
      'students',
      columns: 'id, paused',
      filters: {'teacher_id': teacherId},
      inColumn: 'id',
      inValues: ids,
    );
    return students.where((s) => s['paused'] != true).length;
  }

  @override
  Future<void> deleteEnrollment(String teacherId, String enrollmentId) {
    return _service.deleteRow(
      'enrollments',
      filters: {'teacher_id': teacherId, 'id': enrollmentId},
    );
  }

  @override
  Future<StudentFootprint> footprint(
    String teacherId,
    String studentId,
  ) async {
    Future<int> count(String table) => _service.countExact(
          table,
          filters: {'teacher_id': teacherId, 'student_id': studentId},
        );
    final invoiceRows = await _service.select(
      'invoices',
      columns: 'id',
      filters: {'teacher_id': teacherId, 'student_id': studentId},
    );
    final invoiceIds =
        invoiceRows.map((r) => r['id'] as String).toList();
    final paymentCount = invoiceIds.isEmpty
        ? 0
        : (await _service.selectIn(
            'payments',
            columns: 'id',
            filters: {'teacher_id': teacherId},
            inColumn: 'invoice_id',
            inValues: invoiceIds,
          ))
            .length;
    return StudentFootprint(
      invoiceCount: invoiceRows.length,
      paymentCount: paymentCount,
      enrollmentCount: await count('enrollments'),
      attendanceCount: await count('attendance'),
      scoreCount: await count('scores'),
    );
  }

  @override
  Future<StudentPhoneClash?> findPhoneClash(
    String teacherId,
    StudentInput input, {
    String? excludeStudentId,
  }) async {
    final normalized = normalizeStudentInputPhones(input);
    if (normalized.phone == null && normalized.guardianPhone == null) {
      return null;
    }
    final rows = await _service.select(
      'students',
      columns: 'id, name, phone, guardian_phone',
      filters: {'teacher_id': teacherId},
    );
    for (final r in rows) {
      if (r['id'] == excludeStudentId) continue;
      final clash = (normalized.phone != null &&
              r['phone'] == normalized.phone) ||
          (normalized.guardianPhone != null &&
              r['guardian_phone'] == normalized.guardianPhone);
      if (clash) {
        return StudentPhoneClash(
          id: r['id'] as String,
          name: r['name'] as String,
        );
      }
    }
    return null;
  }

  @override
  Future<List<Enrollment>> listEnrollments(String teacherId) async {
    final rows = await _service.select(
      'enrollments',
      columns: enrollmentCols,
      filters: {'teacher_id': teacherId},
    );
    return rows.map(Enrollment.fromJson).toList();
  }

  @override
  Future<List<Enrollment>> listStudentEnrollments(
    String teacherId,
    String studentId,
  ) async {
    final rows = await _service.select(
      'enrollments',
      columns: enrollmentCols,
      filters: {'teacher_id': teacherId, 'student_id': studentId},
    );
    return rows.map(Enrollment.fromJson).toList();
  }

  @override
  Future<Enrollment> enroll(String teacherId, EnrollmentInput input) async {
    await _assertEnrollGuards(teacherId, input);
    await _service.upsertRow(
      'enrollments',
      {'teacher_id': teacherId, ...input.toJson()},
      onConflict: 'student_id,group_id',
    );
    final rows = await _service.select(
      'enrollments',
      columns: enrollmentCols,
      filters: {
        'teacher_id': teacherId,
        'student_id': input.studentId,
        'group_id': input.groupId,
      },
    );
    return Enrollment.fromJson(rows.first);
  }

  /// حارسا التسجيل الجديد (أرشفة ثم سعة — ترتيب الويب): تحديث
  /// تسجيل قائم معفى دائمًا، والعدّ للنشطين فقط (MR-D32).
  Future<void> _assertEnrollGuards(
    String teacherId,
    EnrollmentInput input,
  ) async {
    final existing = await _service.select(
      'enrollments',
      columns: 'id',
      filters: {
        'teacher_id': teacherId,
        'student_id': input.studentId,
        'group_id': input.groupId,
      },
    );
    if (existing.isNotEmpty) return;
    final groups = await _service.select(
      'groups',
      columns: 'name, capacity, archived_at',
      filters: {'teacher_id': teacherId, 'id': input.groupId},
    );
    if (groups.isEmpty) return;
    final group = groups.first;
    if (group['archived_at'] != null) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: 'students_enroll_group_archived',
        params: {'name': group['name']},
      );
    }
    final capacity = (group['capacity'] as num?)?.toInt();
    if (capacity == null) return;
    final active = await _activeEnrollmentCount(teacherId, input.groupId);
    if (active >= capacity) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: 'students_enroll_group_full',
        params: {'capacity': capacity},
      );
    }
  }

  @override
  Future<Map<String, double>> balances(String teacherId) async {
    final rows = await _service.selectUnordered(
      'student_balances',
      columns: 'teacher_id, student_id, balance',
      filters: {'teacher_id': teacherId},
    );
    return {
      for (final r in rows)
        r['student_id'] as String: (r['balance'] as num).toDouble(),
    };
  }

  // --- عقود v3.10 ‏§9-12 (هـ): حدّ + إنشاء ذرّي + استيراد جماعي ---

  /// هل الخطأ غياب دالة RPC (PGRST202/42883)؟ — إشارة الرجوع القديم
  /// (مرآة `isMissingRpcFunction` في الويب؛ المعرّف محفوظ في
  /// AppError من طبقة التعيين المركزية).
  static bool _isMissingRpc(AppError e) =>
      e.postgresCode == 'PGRST202' ||
      e.postgresCode == '42883' ||
      e.arbKey == 'common_schema_missing';

  @override
  Future<void> assertStudentsLimit(String teacherId) async {
    final Map<String, dynamic>? data;
    try {
      data = await _service.rpc('check_usage_limit', {
        'p_teacher_id': teacherId,
        'p_key': 'max_students',
      });
    } on AppError catch (e) {
      // غياب الـRPC قبل تطبيق 0062 ⇒ تخطٍّ صامت (الحارس الخادمي
      // بالتريجر هو النهائي) — مرآة parseUsageCheck ⇒ null في الويب.
      if (_isMissingRpc(e)) return;
      rethrow;
    }
    if (data == null) return;
    // مرآة parseUsageCheck: allowed من الخادم أولًا، وإن غابت تُشتق
    // من الحد والاستخدام (atLimit = limit != null && used >= limit).
    final allowedRaw = data['allowed'];
    final bool allowed;
    if (allowedRaw is bool) {
      allowed = allowedRaw;
    } else {
      final limit = (data['limit'] as num?)?.toInt();
      final used = (data['used'] as num?)?.toInt() ?? 0;
      allowed = !(limit != null && used >= limit);
    }
    if (!allowed) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'settings_usage_limit_students_reached',
      );
    }
  }

  @override
  Future<Student> createStudentWithEnrollments(
    String teacherId,
    BulkStudentInput input,
    List<AtomicEnrollmentInput> enrollments, {
    String? publicCode,
  }) async {
    final phoneErrorKey = studentPhonesErrorKey(
      phone: input.phone,
      guardianPhone: input.guardianPhone,
    );
    if (phoneErrorKey != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: phoneErrorKey);
    }
    await assertStudentsLimit(teacherId);
    try {
      final data = await _service.rpc('create_student_with_enrollments', {
        'p_teacher_id': teacherId,
        'p_student': input.toJson(),
        'p_enrollments': enrollments.map((e) => e.toJson()).toList(),
        'p_public_code': publicCode,
      });
      if (data == null ||
          data['id'] is! String ||
          data['teacher_id'] is! String ||
          data['public_code'] is! String ||
          data['name'] is! String) {
        throw const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'students_enroll_error',
        );
      }
      return Student.fromJson(data);
    } on AppError catch (e) {
      if (!_isMissingRpc(e)) rethrow;
      // 0082 غائبة ⇒ المسار القديم خطوتين (مرآة الويب): إنشاء
      // (بالكود الصريح إن وُجد — التريجر يحترمه) ثم تسجيل كل مجموعة.
      final row = await _service.insertRow('students', {
        'teacher_id': teacherId,
        ...input.toJson(),
        if (publicCode != null) 'public_code': publicCode,
      });
      final student = Student.fromJson(row);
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
  }

  /// حجم دفعة الاستيراد الجماعي للنداء الواحد (0088).
  static const int bulkChunkSize = 50;

  Map<String, dynamic> _bulkRowPayload(BulkImportRow row) => {
        'row_number': row.rowNumber,
        'student': row.student.toJson(),
        'enrollments': row.enrollments.map((e) => e.toJson()).toList(),
        'public_code': row.publicCode,
      };

  List<BulkImportRowResult> _parseBulkResults(Map<String, dynamic>? data) {
    final results = data?['results'];
    if (results is! List) {
      throw const FormatException('malformed bulk results');
    }
    return results.map((r) {
      final row = (r as Map).cast<String, dynamic>();
      return BulkImportRowResult(
        rowNumber: (row['row_number'] as num?)?.toInt() ?? 0,
        ok: row['ok'] == true,
        studentId: row['student_id'] as String?,
        publicCode: row['public_code'] as String?,
        errorMarker: row['error'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<BulkImportRowResult>> importStudentsBulk(
    String teacherId,
    List<BulkImportRow> rows,
  ) async {
    if (rows.isEmpty) return const [];
    final out = <BulkImportRowResult>[];
    void failedChunk(List<BulkImportRow> chunk, String marker) {
      for (final r in chunk) {
        out.add(BulkImportRowResult.failed(r.rowNumber, marker));
      }
    }

    for (var i = 0; i < rows.length; i += bulkChunkSize) {
      final end =
          i + bulkChunkSize > rows.length ? rows.length : i + bulkChunkSize;
      final chunk = rows.sublist(i, end);
      try {
        final data = await _service.rpc('import_students_bulk', {
          'p_teacher_id': teacherId,
          'p_rows': chunk.map(_bulkRowPayload).toList(),
        });
        out.addAll(_parseBulkResults(data));
      } on FormatException {
        // ردّ مشوّه — مصير المقطع مجهول: فاشل برسالة عامة، ويكمل الباقي.
        failedChunk(chunk, 'arb:students_import_error_fallback');
      } on AppError catch (e) {
        // 0088 غائبة في المقطع الأول (قبل إنشاء أي صف حتمًا) ⇒
        // الرجوع القديم للدفعة كلها؛ وفي مقطع لاحق ⇒ فشله وحده.
        if (i == 0 && _isMissingRpc(e)) {
          return _importStudentsBulkLegacy(teacherId, rows);
        }
        failedChunk(chunk, 'arb:${e.arbKey}');
      }
    }
    return out;
  }

  /// مسار الرجوع (0088 غائبة): صفًّا صفًّا عبر الإنشاء الذرّي —
  /// نفس النتائج، وفشل الصف لا يوقف بقية الصفوف أبدًا.
  Future<List<BulkImportRowResult>> _importStudentsBulkLegacy(
    String teacherId,
    List<BulkImportRow> rows,
  ) async {
    final out = <BulkImportRowResult>[];
    for (final r in rows) {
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
