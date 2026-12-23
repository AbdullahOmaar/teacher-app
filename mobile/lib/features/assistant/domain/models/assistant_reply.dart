/// رد المساعد — من `src/features/assistant/apiAssistant.ts` حرفيًا
/// (عقود فيز 2 v2.0 §8-3؛ Edge Function ‏`assistant-chat`).
///
/// النوع اتحاد: إجابة منفذة (`answered`) أو اقتراح يحتاج تأكيدًا
/// (`proposed` — لا يُنفَّذ إلا بعد تأكيد المدرّس).
sealed class AssistantReply {
  const AssistantReply({required this.runId, required this.tool});

  final String runId;
  final String tool;
}

/// خيار سريع في رد المساعد (تصحيح المالك 2026-12-03) — زر تحت
/// الرد، ضغطه يرسل `message` كرسالة جديدة. المعطّل قدرة مخططة
/// غير مبنية، و`soon` يعرض شارة «قريبًا». حقل إضافي على السلك:
/// غيابه (نشر دالة أقدم) = لا أزرار.
class AssistantReplyOption {
  const AssistantReplyOption({
    required this.id,
    required this.label,
    this.message,
    this.disabled = false,
    this.soon = false,
  });

  final String id;
  final String label;
  final String? message;
  final bool disabled;
  final bool soon;
}

/// تحليل خيارات الرد — مرآة `parseReplyOptions` في الويب حرفيًا:
/// غير القائمة = فارغة، ومدخل بلا `id`/`label` نصيين يُتخطّى.
List<AssistantReplyOption> parseAssistantReplyOptions(Object? value) {
  if (value is! List) return const [];
  final out = <AssistantReplyOption>[];
  for (final raw in value) {
    if (raw is! Map) continue;
    final id = raw['id'];
    final label = raw['label'];
    if (id is! String || label is! String) continue;
    final message = raw['message'];
    out.add(
      AssistantReplyOption(
        id: id,
        label: label,
        message: message is String ? message : null,
        disabled: raw['disabled'] == true,
        soon: raw['badge'] == 'soon',
      ),
    );
  }
  return out;
}

/// إجابة منفذة — نتيجتها جاهزة للعرض، مع خيارات متابعة سريعة
/// ونص إجابة مختصر (`answer_text` — غيابه = عرض هيكلي).
class AssistantAnswered extends AssistantReply {
  const AssistantAnswered({
    required super.runId,
    required super.tool,
    required this.result,
    this.options = const [],
    this.answerText,
  });

  final Map<String, Object?> result;
  final List<AssistantReplyOption> options;
  final String? answerText;
}

/// اقتراح معروض للتأكيد — لا يُنفَّذ قبل `confirm` بهاش الحمولة.
class AssistantProposed extends AssistantReply {
  const AssistantProposed({
    required super.runId,
    required super.tool,
    required this.payload,
    required this.payloadHash,
    required this.expiresAt,
  });

  final Map<String, Object?> payload;
  final String payloadHash;
  final String expiresAt;
}
