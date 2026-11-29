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

/// إجابة منفذة — نتيجتها جاهزة للعرض.
class AssistantAnswered extends AssistantReply {
  const AssistantAnswered({
    required super.runId,
    required super.tool,
    required this.result,
  });

  final Map<String, Object?> result;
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
