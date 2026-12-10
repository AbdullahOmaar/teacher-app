// تنفيذ ريبو الامتحانات — مرآة exams/api.ts.
// - الامتحان فوق تقييم (assessment_id) لا جلسة.
// - الإنشاء مسودة افتراضية ثابتة؛ الدخل الكامل للـupdate فقط.
// - روابط الامتحان استبدالية: الإنشاء يبطل النشط السابق أولًا.
// - بدء/تسليم المحاولة: أخطاء العمل {error} داخل البيانات.
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/data/exams_repository.dart';
import 'package:mister/features/portal/data/portal_error_mapper.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

const String _examCols =
    'id, teacher_id, assessment_id, group_id, status, duration_minutes, '
    'max_attempts, starts_at, ends_at, allow_review, shuffle_questions, '
    'shuffle_options, created_at, updated_at';
const String _tokenCols =
    'id, teacher_id, exam_id, expires_at, revoked_at, last_used_at, '
    'created_at';
const String _attemptCols =
    'id, teacher_id, exam_id, student_id, attempt_no, status, seed, '
    'presentation, answers, started_at, submitted_at, score, max_score, '
    'pct, score_posted, created_at, updated_at';

class ExamsRepositoryImpl implements ExamsRepository {
  ExamsRepositoryImpl(this._supabase);

  final SupabaseService _supabase;

  @override
  Future<OnlineExam?> getForAssessment(
    String teacherId,
    String assessmentId,
  ) async {
    final rows = await _supabase.select(
      'online_exams',
      columns: _examCols,
      filters: {'teacher_id': teacherId, 'assessment_id': assessmentId},
    );
    if (rows.isEmpty) return null;
    return OnlineExam.fromJson(rows.first);
  }

  @override
  Future<OnlineExam> create(
    String teacherId,
    String assessmentId,
    String groupId,
  ) async {
    final row = await _supabase.insertRow('online_exams', {
      'teacher_id': teacherId,
      'assessment_id': assessmentId,
      'group_id': groupId,
      'status': 'draft',
      'duration_minutes': null,
      'max_attempts': 1,
      'starts_at': null,
      'ends_at': null,
      'allow_review': false,
      'shuffle_questions': true,
      'shuffle_options': true,
    });
    return OnlineExam.fromJson(row);
  }

  @override
  Future<OnlineExam> update(
    String teacherId,
    String examId,
    OnlineExamInput input,
  ) async {
    final validationError = input.validate();
    if (validationError != null) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: validationError,
      );
    }
    final row = await _supabase.updateRow(
      'online_exams',
      input.toJson(),
      filters: {'teacher_id': teacherId, 'id': examId},
    );
    return OnlineExam.fromJson(row);
  }

  @override
  Future<void> delete(String teacherId, String examId) async {
    await _supabase.deleteRow(
      'online_exams',
      filters: {'teacher_id': teacherId, 'id': examId},
    );
  }

  @override
  Future<CreatedExamLink> createLink(
    String teacherId,
    String examId,
    String? endsAt,
  ) async {
    // إبطال النشط السابق أولًا (روابط الامتحان استبدالية).
    final existing = await tokens(teacherId, examId);
    final now = DateTime.now();
    for (final token in existing) {
      final status = tokenStatusOf(
        revokedAt: token.revokedAt,
        expiresAt: DateTime.tryParse(token.expiresAt) ?? now,
        now: now,
      );
      if (status == TokenStatus.active) {
        await revokeToken(teacherId, token.id);
      }
    }
    final rawToken = generateRawToken();
    final expiry = endsAt != null
        ? DateTime.tryParse(endsAt)?.toIso8601String() ??
            tokenExpiresAt(30).toIso8601String()
        : tokenExpiresAt(30).toIso8601String();
    await _supabase.insertRow('online_exam_tokens', {
      'teacher_id': teacherId,
      'exam_id': examId,
      'token_hash': sha256Hex(rawToken),
      'expires_at': expiry,
    });
    return CreatedExamLink(rawToken: rawToken, expiresAt: expiry);
  }

  @override
  Future<List<ExamToken>> tokens(String teacherId, String examId) async {
    final rows = await _supabase.selectUnordered(
      'online_exam_tokens',
      columns: _tokenCols,
      filters: {'teacher_id': teacherId, 'exam_id': examId},
    );
    return rows.map(ExamToken.fromJson).toList();
  }

  @override
  Future<void> revokeToken(String teacherId, String tokenId) async {
    await _supabase.updateRow(
      'online_exam_tokens',
      {'revoked_at': DateTime.now().toIso8601String()},
      filters: {'teacher_id': teacherId, 'id': tokenId},
    );
  }

  @override
  Future<List<ExamAttemptItem>> attempts(
    String teacherId,
    String examId,
  ) async {
    final rows = await _supabase.selectUnordered(
      'exam_attempts',
      columns: '$_attemptCols, students(name, public_code)',
      filters: {'teacher_id': teacherId, 'exam_id': examId},
    );
    return rows.map(ExamAttemptItem.fromJson).toList();
  }

  @override
  Future<ExamInfo> info(String rawToken) async {
    final data = await _supabase.rpc('exam_info_by_token', {
      'p_token': rawToken,
    });
    if (data == null) {
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'exam_error_invalid',
      );
    }
    return ExamInfo.fromJson(data);
  }

  @override
  Future<ExamStartResult> startAttempt(
    String rawToken,
    String studentCode,
  ) async {
    final data = await _supabase.rpc('exam_start_attempt', {
      'p_token': rawToken,
      'p_student_code': studentCode,
    });
    final error = data?['error'] as String?;
    if (error != null) throw mapExamError(error);
    if (data == null) throw AppError.unknown();
    return ExamStartResult.fromJson(data);
  }

  @override
  Future<ExamStartResult> startAttemptAccount(
    String rawToken,
    String sessionToken,
  ) async {
    final data = await _supabase.rpc('exam_start_attempt_account', {
      'p_token': rawToken,
      'p_session_token': sessionToken,
    });
    final error = data?['error'] as String?;
    if (error != null) throw mapExamError(error);
    if (data == null) throw AppError.unknown();
    return ExamStartResult.fromJson(data);
  }

  @override
  Future<ExamSubmitResult> submitAttempt(
    String rawToken,
    String attemptId,
    ExamAnswers answers,
  ) async {
    final data = await _supabase.rpc('exam_submit_attempt', {
      'p_token': rawToken,
      'p_attempt_id': attemptId,
      'p_answers': answers,
    });
    if (data?['expired'] == true) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'exam_error_time_expired',
      );
    }
    final error = data?['error'] as String?;
    if (error != null) throw mapExamError(error);
    if (data == null) throw AppError.unknown();
    return ExamSubmitResult.fromJson(data);
  }
}
