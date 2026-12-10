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
  Future<void> generateTeacherSessions(String teacherId);
  Future<Session> createExtraSession(String teacherId, ExtraSessionInput input);

  /// إلغاء / استرجاع حصة — تبديل status فقط، بلا حذف أبدًا
  /// (مرآة `setSessionStatus` في الويب).
  Future<void> setSessionStatus(
      String teacherId, String sessionId, SessionStatus status,);

  /// نقل حصة لموعد جديد (مرآة `moveSession` في الويب): المنتظمة
  /// تُعلَّم ملغاة وتُنشأ نسخة `moved` تشير لأصلها، والإضافية/المنقولة
  /// يُعدَّل صفّها نفسه. النقل لماضٍ مرفوض (MR-D20) بخطأ تحقق مترجم.
  /// [newTime] بصيغة «HH:MM».
  Future<void> moveSession(
      String teacherId, Session session, DateTime newDate, String newTime,);

  /// يضيف أيام إجازة (يتجاهل الأيام الموجودة) ويُلغي حصصها القائمة
  /// (مرآة `addHolidayDates` في الويب).
  Future<void> addHolidayDates(
      String teacherId, List<DateTime> dates, String? name,);

  /// يحذف إجازة يوم واحد ويستعيد حصص ذلك اليوم الملغاة إلى مجدولة
  /// (مرآة `deleteHoliday` في الويب).
  Future<void> deleteHoliday(String teacherId, Holiday holiday);
}
