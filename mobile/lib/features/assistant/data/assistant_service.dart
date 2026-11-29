import 'package:mister/features/assistant/domain/models/assistant_reply.dart';

/// عقود فيز 2 v2.0 (§8-3) — خدمة المساعد
/// (Edge Function القائمة `assistant-chat`).
///
/// **حالة «مطفأ حاليًا» المصممة هي السطح حتى إشعار تفعيل — لا خطأ خام**
/// (قاعدة المالك 2026-11-26). التفعيل قرار مالك منفصل؛ الواجهة
/// لا تستدعي `send` إطلاقًا ما دام المساعد مطفأً، والتنفيذ الوهمي
/// يرفض النداء صراحةً إن استُدعي بالخطأ.
abstract class AssistantService {
  Future<AssistantReply> send(String teacherId, String message);
}
