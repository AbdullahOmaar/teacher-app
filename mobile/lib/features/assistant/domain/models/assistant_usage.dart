// استخدام رسائل الذكاء هذا الشهر — عقود v3.1 §9-1
// (من `src/features/assistant/aiUsage.ts`: مدخل `ai_messages_month` من RPC
// `usage_summary`؛ حد 0062 `max_ai_messages_month`).

/// استخدام رسائل الذكاء: حد/مستخدم — null في الحد = بلا حد.
class AiUsage {
  const AiUsage({required this.limit, required this.used});

  final int? limit;
  final int used;
}

int _asNonNegativeInt(Object? value) {
  if (value is num && value.isFinite && value >= 0) return value.floor();
  return 0;
}

int? _asLimit(Object? value) {
  if (value == null) return null;
  if (value is num && value.isFinite && value >= 0) return value.floor();
  return null;
}

/// تحويل مدخل استخدام خام إلى شكل العميل — أي قيمة مشوّهة تسقط إلى
/// ‏`used=0` و`limit=null` (بلا حد) بدل كسر العرض (الويب حرفيًا).
AiUsage parseAiUsageEntry(Object? data) {
  if (data is! Map<String, dynamic>) return const AiUsage(limit: null, used: 0);
  return AiUsage(
    limit: _asLimit(data['limit']),
    used: _asNonNegativeInt(data['used']),
  );
}
