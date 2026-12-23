// حالة المساعد + دور المحادثة + التأكيد — عقود v3.1 §9-1
// (من `src/features/assistant/apiAssistant.ts` حرفيًا).
import 'package:mister/features/assistant/domain/models/assistant_reply.dart';

/// مصدر المفتاح الفعّال: مفتاح المدرّس (BYOK) أو مفتاح المنصة.
enum AssistantKeySource { byok, platform }

/// وضع المخطط على الخادم: مزوّد (افتراضي) / حتمي / اختباري.
enum AssistantPlannerMode { provider, deterministic, test }

/// حالة المساعد كما ترجعها الدالة (`action: 'status'`).
class AssistantStatus {
  const AssistantStatus({
    required this.enabled,
    required this.hasKey,
    required this.provider,
    required this.keySource,
    required this.needsKey,
    required this.plannerMode,
  });

  factory AssistantStatus.fromJson(Map<String, dynamic> json) {
    final rawKeySource = json['key_source'];
    final rawPlannerMode = json['planner_mode'];
    return AssistantStatus(
      enabled: json['enabled'] == true,
      hasKey: json['has_key'] == true,
      provider: json['provider'] is String ? json['provider'] as String : null,
      keySource: rawKeySource == 'byok'
          ? AssistantKeySource.byok
          : rawKeySource == 'platform'
              ? AssistantKeySource.platform
              : null,
      // غياب الحقل (نشر دالة أقدم) = يحتاج مفتاحًا — الافتراض الآمن في الويب.
      needsKey: json['needs_key'] != false,
      plannerMode: rawPlannerMode == 'deterministic'
          ? AssistantPlannerMode.deterministic
          : rawPlannerMode == 'test'
              ? AssistantPlannerMode.test
              : AssistantPlannerMode.provider,
    );
  }

  final bool enabled;
  final bool hasKey;
  final String? provider;
  final AssistantKeySource? keySource;
  final bool needsKey;
  final AssistantPlannerMode plannerMode;

  /// جاهزية المحادثة — الويب حرفيًا: مفعّل + (عنده مفتاح أو لا يحتاج مفتاحًا).
  /// الوضع الحتمي يعمل بلا مفتاح.
  bool get chatReady => enabled && (hasKey || !needsKey);
}

/// دور واحد في سجل المحادثة المرسل للدالة.
class ChatHistoryTurn {
  const ChatHistoryTurn({required this.role, required this.text});

  final String role;
  final String text;

  Map<String, dynamic> toJson() => {'role': role, 'text': text};
}

/// آخر 10 أدوار فقط تُرسل للدالة (الويب: `buildHistory().slice(-10)`).
List<ChatHistoryTurn> sliceAssistantHistory(List<ChatHistoryTurn> history) {
  if (history.length <= 10) return List.of(history);
  return history.sublist(history.length - 10);
}

/// وضع إيقاف التشغيل: إيقاف (`stop`) أو إلغاء (`cancel`).
enum AssistantStopMode {
  stop('stop'),
  cancel('cancel');

  const AssistantStopMode(this.wireValue);
  final String wireValue;
}

/// نتيجة تأكيد اقتراح (`action: 'confirm'`) — مع خيارات ما بعد
/// التنفيذ (ذاكرة 0131: زر «انسَ ده» بعد الحفظ؛ غيابها = بلا خيارات).
class ConfirmResult {
  const ConfirmResult({
    required this.tool,
    required this.result,
    this.options = const [],
  });

  final String tool;
  final Map<String, Object?> result;
  final List<AssistantReplyOption> options;
}
