// واجهة ريبو الامتحانات أونلاين — عقود v2.1 §8-5 (exams/api.ts).
// الريبو هو SSOT: لا استدعاء Supabase من View/ViewModel أبدًا.
import 'package:mister/features/portal/domain/models/exam.dart';

abstract class ExamsRepository {
  // جهة المدرس.
  Future<OnlineExam?> getForAssessment(String teacherId, String assessmentId);
  Future<OnlineExam> create(
    String teacherId,
    String assessmentId,
    String groupId,
  );
  Future<OnlineExam> update(
    String teacherId,
    String examId,
    OnlineExamInput input,
  );
  Future<void> delete(String teacherId, String examId);
  Future<CreatedExamLink> createLink(
    String teacherId,
    String examId,
    String? endsAt,
  );
  Future<List<ExamToken>> tokens(String teacherId, String examId);
  Future<void> revokeToken(String teacherId, String tokenId);
  Future<List<ExamAttemptItem>> attempts(String teacherId, String examId);

  // جهة الطالب (برابط خام — بلا جلسة مدرس).
  Future<ExamInfo> info(String rawToken);
  Future<ExamStartResult> startAttempt(String rawToken, String studentCode);

  /// بدء بجلسة حساب الطالب (0121 — exam_start_attempt_account).
  Future<ExamStartResult> startAttemptAccount(
    String rawToken,
    String sessionToken,
  );
  Future<ExamSubmitResult> submitAttempt(
    String rawToken,
    String attemptId,
    ExamAnswers answers,
  );
}
