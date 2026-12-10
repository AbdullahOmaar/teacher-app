// واجهة ريبو الدعم — عقود v3.0 §9-5.
// مصدر الويب: `features/support/api.ts`.
//
// انحرافان موثّقان عن §9-5 (يُبلَّغ عنهما في جسم الـPR):
// 1. `myTickets` تأخذ `teacherId` — العقد بلا معامل لكن الـRPC
//    `my_support_tickets` يتطلب `p_teacher_id`؛ والفيوموديل يمرّره
//    من `currentTeacherIdProvider` (نفس نمط `PlanRepository`).
// 2. `replyToTicket` زيادة عن قائمة §9-5 الأربع — مرآة `reply_support_ticket`
//    في الويب: خيط التذكرة في الويب يتضمن الرد، وخيط بلا رد فجوة
//    تطابق؛ تُرفَع للخط أ للتثبيت في v3.6 إن لزم.
import 'package:mister/features/support/domain/models/support.dart';

abstract class SupportRepository {
  /// إعلانات المنصة المنشورة لحساب المدرس — null عند غياب الدالة
  /// (0065 غير مطبّقة بعد) فتعرض الصفحة «قريبًا» مصممة.
  Future<List<PlatformAnnouncement>?> myAnnouncements();

  /// إقرار قراءة إعلانات معروضة (0118) — best-effort: غياب
  /// المهاجرة أو أي خطأ يُبتلع (مرآة `markAnnouncementRead`).
  Future<void> markAnnouncementsRead(List<String> announcementIds);

  /// فتح تذكرة دعم جديدة — يعيد id التذكرة (مرآة `submit_support_ticket`).
  Future<String> submitTicket(SupportTicketInput input);

  /// قائمة تذاكر الحساب — الأحدث أولاً؛ null عند غياب الدالة
  /// (0065 غير مطبّقة بعد) فتعرض الصفحة «قريبًا» مصممة.
  Future<List<SupportTicket>?> myTickets(String teacherId);

  /// خيط تذكرة واحدة برسائلها — null عند غياب الدالة.
  Future<SupportTicketThread?> ticketThread(String ticketId);

  /// الرد على تذكرة — الدور والحالة الجديدة يُشتقان خادمياً من
  /// الجلسة؛ الرد على مغلقة يرفضه الخادم بخطأ صريح.
  Future<TicketReplyResult> replyToTicket(String ticketId, String body);
}
