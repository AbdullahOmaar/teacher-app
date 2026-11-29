// نموذج محادثة المساعد — عقود فيز 3 v3.1 §9-1 (F3-T2).
// من `AssistantPage.tsx` حرفيًا: أنواع الرسائل الخمس (مستخدم | نص
// مساعد | قراءة | اقتراح | خطأ) + حالات الاقتراح الخمس. الرسائل
// النصية المُعلَّبة (تم التنفيذ/أُلغي/أُوقف) تُخزَّن كمفتاح ARB +
// معاملات — الـView تترجمها؛ والسجل المرسل للدالة يضم أدوار
// المستخدم + نصوص المساعد الحقيقية فقط (المُعلَّبة استثناء موثّق:
// نصوص تأكيد واجهة لا محتوى محادثة، فلا تشغل نافذة الأدوار العشرة).

/// حالة بطاقة الاقتراح — مرآة `ProposalState` في الويب.
enum ProposalState { pending, executed, cancelled, stopped, failed }

/// سطر واحد في معاينة الاقتراح: تسمية + قيمة. التسمية إما مفتاح
/// ARB (`field*` — الـView تترجمه) أو نص خام (مدخلات حمولة أداة
/// غير معروفة — مفاتيح الحمولة نفسها، لا نص واجهة).
class ProposalLine {
  const ProposalLine({this.labelKey, this.labelRaw, required this.value});

  final String? labelKey;
  final String? labelRaw;
  final String value;
}

sealed class ChatMessage {
  const ChatMessage({required this.id});

  final int id;
}

/// رسالة المستخدم — نصها كما كُتب.
class ChatUserMessage extends ChatMessage {
  const ChatUserMessage({required super.id, required this.text});

  final String text;
}

/// نص مساعد: إما نص حقيقي من الدالة (`text`) أو رسالة مُعلَّبة
/// بمفتاح ARB (`textKey` + معاملات — مثل `assistant_executed_msg`).
class ChatTextMessage extends ChatMessage {
  const ChatTextMessage({
    required super.id,
    this.text,
    this.textKey,
    this.params = const {},
  });

  final String? text;
  final String? textKey;
  final Map<String, Object> params;
}

/// نتيجة قراءة منظمة: أداة + نتيجتها الخام — الـView يرسمها
/// حسب الأداة (مرآة `ReadResult` في الويب حرفيًا).
class ChatReadMessage extends ChatMessage {
  const ChatReadMessage({
    required super.id,
    required this.tool,
    required this.result,
  });

  final String tool;
  final Map<String, Object?> result;
}

/// بطاقة اقتراح: أداة + runId + هاش الحمولة + انتهاء الصلاحية +
/// عنوان + سطور محلولة الأسماء + حالة.
class ChatProposalMessage extends ChatMessage {
  const ChatProposalMessage({
    required super.id,
    required this.tool,
    required this.runId,
    required this.payloadHash,
    required this.expiresAt,
    this.titleKey,
    this.titleMonth,
    required this.lines,
    this.state = ProposalState.pending,
  });

  final String tool;
  final String runId;
  final String payloadHash;
  final DateTime? expiresAt;

  /// مفتاح ARB للعنوان (null = اسم الأداة الخام لأداة غير معروفة).
  final String? titleKey;

  /// معامل الشهر لعنوان توليد الحصص (null لغيره).
  final String? titleMonth;
  final List<ProposalLine> lines;
  final ProposalState state;

  ChatProposalMessage copyWithState(ProposalState next) {
    return ChatProposalMessage(
      id: id,
      tool: tool,
      runId: runId,
      payloadHash: payloadHash,
      expiresAt: expiresAt,
      titleKey: titleKey,
      titleMonth: titleMonth,
      lines: lines,
      state: next,
    );
  }
}

/// رسالة خطأ — مفتاح ARB فقط؛ الـView تترجمه عبر `localizeErrorKey`.
class ChatErrorMessage extends ChatMessage {
  const ChatErrorMessage({required super.id, required this.errorKey});

  final String errorKey;
}

// --- تحويلات قراءة النتائج (نقية — من `AssistantPage.tsx` حرفيًا) ---

/// نص من قيمة خام: نص كما هو، وإلا `toString`، وnull ← ''.
String readStr(Object? value) {
  if (value is String) return value;
  if (value == null) return '';
  return value.toString();
}

/// عدد من قيمة خام: عدد كما هو، وإلا 0 (مرآة `num()` في الويب).
num readNum(Object? value) => value is num ? value : 0;

/// سجلات من قيمة خام: قائمة خرائط فقط، وإلا فارغة (مرآة `recs()`).
List<Map<String, Object?>> readRecords(Object? value) {
  if (value is! List) return const [];
  final out = <Map<String, Object?>>[];
  for (final entry in value) {
    if (entry is Map) {
      out.add(Map<String, Object?>.from(entry));
    }
  }
  return out;
}
