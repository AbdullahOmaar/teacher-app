// تنفيذ ريبو البوابات — مرآة portal/api.ts + student-portal/api.ts.
// ملاحظات التنفيذ (كلها من الويب حرفيًا):
// - توليد الروابط إضافي: لا يبطل النشط السابق (إصلاح 2026-11-28).
// - guardian: يُقرأ صف الطالب أولًا لضمان ولي الأمر وربطه.
// - قراءات guardians متسامحة مع 0073: فشل عمود whatsapp_opt_out
//   يُعاد بالحزمة القديمة (PGRST204 أو ذكر العمود في الرسالة).
// - إثبات الدفع: إنشاء RPC ← رفع Storage ← تأكيد؛ فشل الرفع يمسح
//   الصف اليتيم best-effort ثم يرمي خطأ الرفع.
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/portal/data/portal_error_mapper.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

const String _guardianTokenCols =
    'id, teacher_id, guardian_id, student_id, expires_at, revoked_at, '
    'last_used_at, created_at';
const String _studentTokenCols =
    'id, teacher_id, student_id, expires_at, revoked_at, '
    'last_used_at, created_at';
const String _accountCols =
    'id, teacher_id, student_id, guardian_id, role, username, is_active, '
    'last_login_at, created_at';
const String _guardianCols =
    'id, teacher_id, user_id, display_name, phone, created_at, updated_at, '
    'whatsapp_opt_out';
const String _guardianColsLegacy =
    'id, teacher_id, user_id, display_name, phone, created_at, updated_at';

/// الطرق المسموح بها لإثباتات البوابة — بلا كاش أبدًا.
bool _isProofMethodAllowed(PaymentMethod method) =>
    method == PaymentMethod.vodafoneCash ||
    method == PaymentMethod.instapay ||
    method == PaymentMethod.bankTransfer;

class PortalRepositoryImpl implements PortalRepository {
  PortalRepositoryImpl(this._supabase);

  final SupabaseService _supabase;

  @override
  Future<PortalOverview> overviewByToken(
    String rawToken,
    String studentId,
  ) async {
    final data = await _supabase.rpc(
      'portal_overview_by_token',
      {'p_token': rawToken, 'p_student_id': studentId},
      classifyError: classifyPortalOverviewError,
    );
    if (data == null) {
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'portal_link_invalid_error',
      );
    }
    return PortalOverview.fromJson(data);
  }

  @override
  Future<StudentPortalOverview> studentOverview(String rawToken) async {
    final data = await _supabase.rpc(
      'student_portal_overview_by_token',
      {'p_token': rawToken},
      classifyError: classifyPortalOverviewError,
    );
    if (data == null) {
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'portal_link_invalid_error',
      );
    }
    return StudentPortalOverview.fromJson(data);
  }

  @override
  Future<String?> guardianIdForStudent(
    String teacherId,
    String studentId,
  ) =>
      _fetchLinkedGuardian(teacherId, studentId);

  @override
  Future<List<GuardianAccessToken>> guardianTokens(
    String teacherId, {
    String? studentId,
  }) async {
    // الأحدث أولًا (fetchTokenRows في tokenLifecycle.ts) — بلا ترتيب
    // يختل سجل الروابط واختيار النشط. الحد 1000 = سقف PostgREST
    // الافتراضي نفسه الذي يقف عنده الويب بلا حد صريح.
    final rows = await _supabase.selectDesc(
      'guardian_access_tokens',
      columns: _guardianTokenCols,
      filters: {
        'teacher_id': teacherId,
        if (studentId != null) 'student_id': studentId,
      },
      orderColumn: 'created_at',
      limit: 1000,
    );
    return rows.map(GuardianAccessToken.fromJson).toList();
  }

  @override
  Future<({String rawToken, GuardianAccessToken row})> createGuardianToken(
    String teacherId,
    String studentId, {
    int ttlDays = 30,
  }) async {
    final guardianId = await _ensureGuardianAndLink(teacherId, studentId);
    final rawToken = generateRawToken();
    final row = await _supabase.insertRow('guardian_access_tokens', {
      'teacher_id': teacherId,
      'guardian_id': guardianId,
      'student_id': studentId,
      'token_hash': sha256Hex(rawToken),
      'expires_at': tokenExpiresAt(ttlDays).toIso8601String(),
    });
    return (rawToken: rawToken, row: GuardianAccessToken.fromJson(row));
  }

  @override
  Future<void> revokeGuardianToken(String teacherId, String tokenId) async {
    // مرآة revokeTokenRow: مهلة 8 ثوانٍ (MR-D66) + حارس
    // revoked_at IS NULL — إعادة المحاولة آمنة ولا تُكتب فوق تاريخ
    // إلغاء قائم.
    await _supabase.updateRowIsNull(
      'guardian_access_tokens',
      {'revoked_at': DateTime.now().toUtc().toIso8601String()},
      filters: {'teacher_id': teacherId, 'id': tokenId},
      nullColumn: 'revoked_at',
      timeout: revokeTokenTimeout,
    );
  }

  @override
  Future<List<StudentAccessToken>> studentTokens(
    String teacherId, {
    String? studentId,
  }) async {
    final rows = await _supabase.selectDesc(
      'student_access_tokens',
      columns: _studentTokenCols,
      filters: {
        'teacher_id': teacherId,
        if (studentId != null) 'student_id': studentId,
      },
      orderColumn: 'created_at',
      limit: 1000,
    );
    return rows.map(StudentAccessToken.fromJson).toList();
  }

  @override
  Future<({String rawToken, StudentAccessToken row})> createStudentToken(
    String teacherId,
    String studentId, {
    int ttlDays = 30,
  }) async {
    final rawToken = generateRawToken();
    final row = await _supabase.insertRow('student_access_tokens', {
      'teacher_id': teacherId,
      'student_id': studentId,
      'token_hash': sha256Hex(rawToken),
      'expires_at': tokenExpiresAt(ttlDays).toIso8601String(),
    });
    return (rawToken: rawToken, row: StudentAccessToken.fromJson(row));
  }

  @override
  Future<void> revokeStudentToken(String teacherId, String tokenId) async {
    await _supabase.updateRowIsNull(
      'student_access_tokens',
      {'revoked_at': DateTime.now().toUtc().toIso8601String()},
      filters: {'teacher_id': teacherId, 'id': tokenId},
      nullColumn: 'revoked_at',
      timeout: revokeTokenTimeout,
    );
  }

  @override
  Future<List<PortalAccount>> accounts(String teacherId) async {
    final rows = await _supabase.selectUnordered(
      'portal_accounts',
      columns: _accountCols,
      filters: {'teacher_id': teacherId},
    );
    return rows.map(PortalAccount.fromJson).toList();
  }

  @override
  Future<({String accountId, String username})> upsertAccount(
    String teacherId,
    PortalAccountRole role,
    String targetId,
    String password,
  ) async {
    final data = await _supabase.rpc('portal_account_upsert', {
      'p_teacher_id': teacherId,
      'p_role': role.toDb(),
      'p_target_id': targetId,
      'p_password': password,
    });
    if (data == null) throw AppError.unknown();
    return (
      accountId: data['account_id'] as String,
      username: data['username'] as String,
    );
  }

  @override
  Future<void> setAccountActive(String accountId, bool active) async {
    await _supabase.rpc('portal_account_set_active', {
      'p_account_id': accountId,
      'p_active': active,
    });
  }

  @override
  Future<void> revokeAccountSessions(String accountId) async {
    await _supabase.rpc('portal_account_revoke_sessions', {
      'p_account_id': accountId,
    });
  }

  @override
  Future<void> submitProof(
    String rawToken,
    String studentId, {
    required double amount,
    required PaymentMethod method,
    required List<int> imageBytes,
    required String ext,
  }) async {
    if (amount <= 0) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'portal_proof_error_invalid_amount',
      );
    }
    if (!_isProofMethodAllowed(method)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'portal_proof_error_invalid_method',
      );
    }
    if (imageBytes.length > 5 * 1024 * 1024) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'portal_proof_error_too_large',
      );
    }
    final created = await _supabase.rpc('portal_create_payment_proof', {
      'p_token': rawToken,
      'p_student_id': studentId,
      'p_amount': amount,
      'p_method': paymentMethodToDb(method),
      'p_file_ext': ext,
    });
    final createError = created?['error'] as String?;
    if (createError != null) throw mapPortalProofError(createError);
    if (created == null) throw AppError.unknown();
    final proofId = created['proof_id'] as String;
    final storagePath = created['storage_path'] as String;
    try {
      await _supabase.uploadBytes(
        'payment-proofs',
        storagePath,
        imageBytes,
        _contentTypeFor(ext),
      );
    } catch (_) {
      // أي فشل رفع يمسح الصف اليتيم best-effort ثم يرمي خطأ الرفع —
      // المسار مشتق من proof_id الفريد فتعارض «already exists» لا يحدث
      // عمليًا، والفشل الآمن خير من تأكيد إثبات بلا صورة.
      await _deleteProofBestEffort(rawToken, proofId);
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'portal_proof_error_upload_failed',
      );
    }
    final confirmed = await _supabase.rpc('portal_confirm_payment_proof', {
      'p_token': rawToken,
      'p_proof_id': proofId,
    });
    final confirmError = confirmed?['error'] as String?;
    if (confirmError != null) throw mapPortalProofError(confirmError);
  }

  // بطاقة تقييم المدرس (0074) — مرآة profile/api.ts: غياب المخطط
  // في القراءة = null (البطاقة تختفي بصمت)، وباقي أخطاء القراءة
  // تصعد فتخفيها الواجهة أيضًا (سطح اختياري لا يكسر البوابة).
  @override
  Future<MyTeacherRating?> myGuardianRating(
    String rawToken,
    String studentId,
  ) async {
    try {
      final data = await _supabase.rpc('my_teacher_rating_guardian', {
        'p_token': rawToken,
        'p_student_id': studentId,
      });
      return MyTeacherRating.tryParse(data);
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') return null;
      rethrow;
    }
  }

  @override
  Future<void> submitGuardianRating(
    String rawToken,
    String studentId, {
    required int stars,
    String? comment,
  }) async {
    await _supabase.rpc('submit_teacher_rating_guardian', {
      'p_token': rawToken,
      'p_student_id': studentId,
      'p_stars': stars,
      if (comment != null) 'p_comment': comment,
    });
  }

  @override
  Future<MyTeacherRating?> myStudentRating(String rawToken) async {
    try {
      final data = await _supabase.rpc('my_teacher_rating_student', {
        'p_token': rawToken,
      });
      return MyTeacherRating.tryParse(data);
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') return null;
      rethrow;
    }
  }

  @override
  Future<void> submitStudentRating(
    String rawToken, {
    required int stars,
    String? comment,
  }) async {
    await _supabase.rpc('submit_teacher_rating_student', {
      'p_token': rawToken,
      'p_stars': stars,
      if (comment != null) 'p_comment': comment,
    });
  }

  Future<void> _deleteProofBestEffort(String rawToken, String proofId) async {
    try {
      await _supabase.rpc('portal_delete_payment_proof', {
        'p_token': rawToken,
        'p_proof_id': proofId,
      });
    } catch (_) {
      // best-effort — الصف اليتيم يبقى مخفيًا عن المدرس أصلًا.
    }
  }

  @override
  Future<List<PortalProof>> proofs(
    String rawToken,
    String studentId,
  ) async {
    final rows = await _supabase.rpcList(
      'portal_list_payment_proofs',
      {'p_token': rawToken, 'p_student_id': studentId},
      classifyError: classifyPortalOverviewError,
    );
    return rows.map(PortalProof.fromJson).toList();
  }

  @override
  Future<PortalNotificationsResult> notifications(
    String rawToken,
    String studentId,
  ) async {
    final data = await _supabase.rpc(
      'portal_list_guardian_notifications',
      {'p_token': rawToken, 'p_student_id': studentId},
      classifyError: classifyPortalOverviewError,
    );
    final error = data?['error'] as String?;
    if (error != null) throw mapPortalNotificationsError(error);
    if (data == null) throw AppError.unknown();
    return PortalNotificationsResult.fromJson(data);
  }

  @override
  Future<int> markNotificationsRead(
    String rawToken,
    String studentId, [
    List<String>? ids,
  ]) async {
    final data = await _supabase.rpc('portal_mark_notifications_read', {
      'p_token': rawToken,
      'p_student_id': studentId,
      if (ids != null) 'p_ids': ids,
    });
    if (data == null) throw AppError.unknown();
    return (data['unread_count'] as num?)?.toInt() ?? 0;
  }

  // ضمان ولي الأمر وربطه بالطالب (ensureGuardianAndLink في الويب):
  // ولي أمر مرتبط أولًا، وإلا الفعّال من حقول الطالب، وإلا إنشاء.
  Future<String> _ensureGuardianAndLink(
    String teacherId,
    String studentId,
  ) async {
    final linked = await _fetchLinkedGuardian(teacherId, studentId);
    if (linked != null) return linked;
    // أعمدة الويب حرفيًا — `name` ضمنها: بدونه كان بديل الاسم
    // «ولي أمر » بلا اسم الطالب (فحص مطابقة 2026-12-10).
    final studentRows = await _supabase.select(
      'students',
      columns: 'id, name, guardian_name, guardian_phone, phone',
      filters: {'teacher_id': teacherId, 'id': studentId},
    );
    if (studentRows.isEmpty) throw AppError.unknown();
    final student = studentRows.first;
    // الهاتف خام مقصوص بلا تطبيع (effectiveGuardianFromStudent) —
    // البحث/الإنشاء يطابق ما خُزّن فعلًا فلا ولي أمر مكرر.
    final effective = effectiveGuardianFromStudent(
      studentName: (student['name'] as String?) ?? '',
      guardianName: student['guardian_name'] as String?,
      guardianPhone: student['guardian_phone'] as String?,
      phone: student['phone'] as String?,
      // نص البديل من ARB عند الواجهة؛ الريبو بلا l10n فيستخدم صيغة
      // الويب العربية الحرفية (portal.apiGuardianFallback).
      fallbackName: (first) => 'ولي أمر $first',
    );
    final phone = effective.phone;
    if (phone == null) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'portal_api_no_guardian_phone_error',
      );
    }
    final existing = await _fetchGuardianByPhone(teacherId, phone);
    final guardianId = existing ??
        await _insertGuardian(
          teacherId: teacherId,
          displayName: effective.name,
          phone: phone,
        );
    // teacher_id إلزامي (NOT NULL في المخطط) — حذفه كان يُفشل إنشاء
    // رابط ولي أمر غير مرتبط إنتاجيًا (فحص مطابقة 2026-12-10)؛
    // الويب يرسله في ensureGuardianAndLink حرفيًا.
    await _supabase.upsertRow(
      'guardian_students',
      {
        'teacher_id': teacherId,
        'guardian_id': guardianId,
        'student_id': studentId,
      },
      onConflict: 'guardian_id,student_id',
    );
    return guardianId;
  }

  Future<String?> _fetchLinkedGuardian(
    String teacherId,
    String studentId,
  ) async {
    final rows = await _supabase.select(
      'guardian_students',
      columns: 'guardian_id',
      filters: {'teacher_id': teacherId, 'student_id': studentId},
    );
    if (rows.isEmpty) return null;
    return rows.first['guardian_id'] as String?;
  }

  Future<String?> _fetchGuardianByPhone(
    String teacherId,
    String phone,
  ) async {
    try {
      final rows = await _supabase.select(
        'guardians',
        columns: _guardianCols,
        filters: {'teacher_id': teacherId, 'phone': phone},
      );
      if (rows.isEmpty) return null;
      return rows.first['id'] as String;
    } on AppError catch (e) {
      // تحمّل 0073: PGRST204 يُترجم لخطأ عام — تُعاد القراءة بالحزمة
      // القديمة؛ أي خطأ آخر (شبكة/صلاحيات) يُعاد كما هو.
      if (e.arbKey != 'common_unexpected_error') rethrow;
      final rows = await _supabase.select(
        'guardians',
        columns: _guardianColsLegacy,
        filters: {'teacher_id': teacherId, 'phone': phone},
      );
      if (rows.isEmpty) return null;
      return rows.first['id'] as String;
    }
  }

  Future<String> _insertGuardian({
    required String teacherId,
    required String displayName,
    required String phone,
  }) async {
    try {
      final row = await _supabase.insertRow('guardians', {
        'teacher_id': teacherId,
        'display_name': displayName,
        'phone': phone,
        'whatsapp_opt_out': false,
      });
      return row['id'] as String;
    } on AppError catch (e) {
      if (e.arbKey != 'common_unexpected_error') rethrow;
      final row = await _supabase.insertRow('guardians', {
        'teacher_id': teacherId,
        'display_name': displayName,
        'phone': phone,
      });
      return row['id'] as String;
    }
  }
}

String _contentTypeFor(String ext) => switch (ext.toLowerCase()) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
