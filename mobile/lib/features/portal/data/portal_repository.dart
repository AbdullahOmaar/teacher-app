// واجهة ريبو البوابات — عقود v2.1 §8-5 (portal/api.ts +
// student-portal/api.ts). الريبو هو SSOT: لا استدعاء Supabase
// من View/ViewModel أبدًا.
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

abstract class PortalRepository {
  Future<PortalOverview> overviewByToken(String rawToken, String studentId);
  Future<StudentPortalOverview> studentOverview(String rawToken);

  // جهة المدرس (داخل جلسة المدرس): إدارة الروابط والحسابات.

  /// ولي الأمر المرتبط بالطالب (`useGuardianIdForStudent` في الويب) —
  /// null إن لم يُربط بعد. مطابقة حساب كلمة السر في شيت ولي الأمر
  /// (D2) وقسم حساب الدخول تعتمد عليه.
  Future<String?> guardianIdForStudent(String teacherId, String studentId);
  Future<List<GuardianAccessToken>> guardianTokens(
    String teacherId, {
    String? studentId,
  });
  Future<({String rawToken, GuardianAccessToken row})> createGuardianToken(
    String teacherId,
    String studentId, {
    int ttlDays = 30,
  });
  Future<void> revokeGuardianToken(String teacherId, String tokenId);
  Future<List<StudentAccessToken>> studentTokens(
    String teacherId, {
    String? studentId,
  });
  Future<({String rawToken, StudentAccessToken row})> createStudentToken(
    String teacherId,
    String studentId, {
    int ttlDays = 30,
  });
  Future<void> revokeStudentToken(String teacherId, String tokenId);
  Future<List<PortalAccount>> accounts(String teacherId);
  Future<({String accountId, String username})> upsertAccount(
    String teacherId,
    PortalAccountRole role,
    String targetId,
    String password,
  );
  Future<void> setAccountActive(String accountId, bool active);
  Future<void> revokeAccountSessions(String accountId);

  // إثباتات الدفع من بوابة ولي الأمر (0005).
  Future<void> submitProof(
    String rawToken,
    String studentId, {
    required double amount,
    required PaymentMethod method,
    required List<int> imageBytes,
    required String ext,
  });
  Future<List<PortalProof>> proofs(String rawToken, String studentId);

  // تنبيهات بوابة ولي الأمر (0012/0050).
  Future<PortalNotificationsResult> notifications(
    String rawToken,
    String studentId,
  );
  Future<int> markNotificationsRead(
    String rawToken,
    String studentId, [
    List<String>? ids,
  ]);

  // بطاقة تقييم المدرس في البوابتين (0074 — TeacherRatingCard):
  // القراءة null عند غياب تقييم أو غياب المخطط؛ الإرسال upsert
  // خادمي فلا تكرار أبدًا.
  Future<MyTeacherRating?> myGuardianRating(
    String rawToken,
    String studentId,
  );
  Future<void> submitGuardianRating(
    String rawToken,
    String studentId, {
    required int stars,
    String? comment,
  });
  Future<MyTeacherRating?> myStudentRating(String rawToken);
  Future<void> submitStudentRating(
    String rawToken, {
    required int stars,
    String? comment,
  });
}
