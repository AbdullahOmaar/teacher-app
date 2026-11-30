import 'package:mister/features/feedback/data/feedback_models.dart';

/// عقد §9-6 — الملاحظات الواردة (F3-T9 + بطاقة الإرسال
/// بعقود v3.8).
///
/// مرآة `src/features/feedback/api.ts` حرفيًا: القائمة الأحدث أولًا
/// (100 صف) + عدّاد غير المقروء (`status = 'new'`) + تغيير الحالة
/// + الإرسال عبر RPC `submit_teacher_feedback`.
/// القراءة/الحالة للمالك فقط بفعل RLS؛ الإرسال لأي مستخدم في
/// الحساب (مالك أو مساعد) عبر الـRPC وحده.
abstract interface class TeacherFeedbackRepository {
  Future<List<TeacherFeedbackRow>> list(String teacherId);
  Future<int> unreadCount(String teacherId);
  Future<void> setStatus(String id, FeedbackStatus status);

  /// إرسال ملاحظة جديدة — الجسم إجباري ≤4000 حرف
  /// (التحقق في الـView قبل النداء).
  Future<SubmittedFeedback> submit(
    String teacherId,
    FeedbackKind kind,
    String body,
  );
}
