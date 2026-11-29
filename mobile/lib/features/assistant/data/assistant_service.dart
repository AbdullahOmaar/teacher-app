import 'package:mister/features/assistant/domain/models/assistant_key.dart';
import 'package:mister/features/assistant/domain/models/assistant_permissions.dart';
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';
import 'package:mister/features/assistant/domain/models/assistant_status.dart';
import 'package:mister/features/assistant/domain/models/assistant_usage.dart';

// خدمة المساعد الشغال — عقود فيز 3 v3.1 (§9-1).
// (Edge Function القائمة `assistant-chat` + RPC `usage_summary` +
// قراءات حلّ الأسماء المباشرة؛ كل النداءات بهوية المستدعي JWT).
//
// حالة «مطفأ حاليًا» المصممة تبقى السطح عندما تقول الحالة إن المساعد
// مطفأ (`enabled == false`) أو بلا مفتاح وهو يحتاجه — لا خطأ خام
// (قاعدة المالك 2026-11-26). الواجهة لا تستدعي `send` إطلاقًا ما دام
// `chatReady` خطأً.
abstract class AssistantService {
  /// حالة المساعد (مفعّل؟ عنده مفتاح؟ مصدره؟ يحتاج مفتاحًا؟ وضع المخطط؟).
  /// يعمل والدالة مطفأة — أفعال الحالة خارج علم القتل خادميًا.
  Future<AssistantStatus> status(String teacherId);

  /// مصفوفة الصلاحيات المعلنة من الدالة نفسها (قراءات/مباشر/تأكيد) —
  /// معلومة منشورة لا تشغيل؛ تُقرأ والمساعد مطفأ.
  Future<AssistantPermissions> permissions(String teacherId);

  /// إرسال رسالة مع آخر 10 أدوار من السجل — يعيد إجابة منفذة
  /// (`answered`) أو اقتراحًا يحتاج تأكيدًا (`proposed`).
  Future<AssistantReply> send(
    String teacherId,
    String message,
    List<ChatHistoryTurn> history,
  );

  /// تأكيد اقتراح بهاش حمولته — يعيد أداة التنفيذ ونتيجتها.
  /// فشل التأكيد (409) ← `assistant_err_conflict`.
  Future<ConfirmResult> confirmProposal(
    String teacherId,
    String runId,
    String payloadHash,
  );

  /// إيقاف تشغيل (`stop`) أو إلغاء اقتراح معلّق (`cancel`).
  Future<void> stopRun(
    String teacherId,
    String runId,
    AssistantStopMode mode,
  );

  /// استخدام رسائل الذكاء هذا الشهر — null = بلا بيانات (الدالة غائبة
  /// قبل هجرة 0062) فيُخفى السطر، بلا قيم مخترعة.
  Future<AiUsage?> aiUsage(String teacherId);

  /// حالة مفتاح المزوّد (محفوظ؟ المزوّد؟ النموذج؟ التاريخ؟) —
  /// المفتاح نفسه لا يرجع أبدًا.
  Future<ProviderKeyStatus> keyStatus(String teacherId);

  /// حفظ مفتاح مزوّد (مالك السنتر فقط) — المفتاح الصريح يمر هنا
  /// مرة واحدة فقط؛ إدخال جديد يستبدل القديم.
  Future<ProviderKeyStatus> saveProviderKey(
    String teacherId,
    ProviderKeyInput input,
  );

  /// حذف مفتاح المزوّد المحفوظ (مالك السنتر فقط).
  Future<void> deleteProviderKey(String teacherId);

  /// مجموعات السنتر (غير المؤرشفة) مرتبة بالاسم — لمنتقي الإجراءات
  /// السريعة وحلّ أسماء المعاينة.
  Future<List<AssistantGroup>> assistantGroups(String teacherId);

  /// اسم مجموعة واحدة (null = غير موجودة).
  Future<String?> groupName(String teacherId, String groupId);

  /// اسم طالب واحد (null = غير موجود).
  Future<String?> studentName(String teacherId, String studentId);

  /// تسمية حصة (تاريخها + مجموعتها — null = غير موجودة).
  Future<SessionLabel?> sessionLabel(String teacherId, String sessionId);
}
