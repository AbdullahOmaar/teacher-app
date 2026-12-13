import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة ScheduleRepository.
abstract class ScheduleRepository {
  Future<List<Session>> sessionsInRange(
      String teacherId, DateTime from, DateTime to,);

  /// حصة واحدة بمعرّفها (F1-T7 — شاشة الحضور تفتح من رابط عميق
  /// بالمعرّف فقط: الرئيسية/الجدول/الإشعارات) — null = غير موجودة.
  Future<Session?> sessionById(String teacherId, String sessionId);
  Future<List<Holiday>> holidays(String teacherId);

  /// توليد الحصص خادمي (RPC generate_teacher_sessions ‏0022) — العميل يعرض فقط.
  /// [months] بدايات شهور 'YYYY-MM-01' تُرسل `p_months` كما الويب؛
  /// غيابها = نافذة الخادم الافتراضية.
  Future<void> generateTeacherSessions(String teacherId,
      {List<String>? months,});

  /// ضمان توليد حصص المجموعات النشطة ذات المواعيد لشهور البدايات
  /// المعطاة (D132-ب — مرآة `ensureSessionsGenerated` في الويب):
  /// أرضية تاريخ الإنشاء، ذاكرة جلسة تمنع تكرار RPC لنفس
  /// (مجموعة، شهر)، واستدعاء مجمّع واحد بـ`p_months` للشهور
  /// غير المضمونة فقط. Idempotent تماماً.
  Future<void> ensureSessionsGenerated(
      String teacherId, List<Group> groups, List<String> monthStarts,);

  /// مسح ذاكرة جلسة التوليد — زر «تحديث الحصص» يعيد التوليد كاملاً
  /// (مرآة `resetGenerationCache` في الويب).
  void resetGenerationCache();
  Future<Session> createExtraSession(String teacherId, ExtraSessionInput input);
  Future<void> cancelSession(String teacherId, String sessionId);
}
