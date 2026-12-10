// نموذج محادثة المساعد — عقود فيز 3 v3.1 §9-1 (F3-T2).
// من `AssistantPage.tsx` حرفيًا: أنواع الرسائل الخمس (مستخدم | نص
// مساعد | قراءة | اقتراح | خطأ) + حالات الاقتراح الخمس. الرسائل
// النصية المُعلَّبة (تم التنفيذ/أُلغي/أُوقف) تُخزَّن كمفتاح ARB +
// معاملات — الـView تترجمها؛ والسجل المرسل للدالة يضم أدوار
// المستخدم + نصوص المساعد الحقيقية فقط (المُعلَّبة استثناء موثّق:
// نصوص تأكيد واجهة لا محتوى محادثة، فلا تشغل نافذة الأدوار العشرة).

import 'package:mister/features/assistant/domain/models/assistant_reply.dart';

/// حالة بطاقة الاقتراح — مرآة `ProposalState` في الويب.
enum ProposalState { pending, executed, cancelled, stopped, failed }

/// سطر واحد في معاينة الاقتراح: تسمية + قيمة. التسمية/القيمة إما
/// مفتاح ARB بمعاملاته (الـView يترجمه — نصوص الويب حرفيًا) أو
/// نص خام من الحمولة (أسماء محلولة/أسباب تخطٍّ من الخادم).
class ProposalLine {
  const ProposalLine({
    this.labelKey,
    this.labelRaw,
    this.labelParams = const {},
    this.value = '',
    this.valueKey,
    this.valueParams = const {},
  });

  final String? labelKey;
  final String? labelRaw;
  final Map<String, Object> labelParams;
  final String value;
  final String? valueKey;
  final Map<String, Object> valueParams;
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
    this.options = const [],
  });

  final String? text;
  final String? textKey;
  final Map<String, Object> params;

  /// خيارات سريعة تحت الرد (تُعرض تحت أحدث رد فقط — مرآة الويب).
  final List<AssistantReplyOption> options;
}

/// نتيجة قراءة منظمة: أداة + نتيجتها الخام — الـView يرسمها
/// حسب الأداة (مرآة `ReadResult` في الويب حرفيًا).
class ChatReadMessage extends ChatMessage {
  const ChatReadMessage({
    required super.id,
    required this.tool,
    required this.result,
    this.answerText,
    this.options = const [],
  });

  final String tool;
  final Map<String, Object?> result;

  /// نص الإجابة المختصر من الدالة — عند حضوره يُعرض بدل التفكيك.
  final String? answerText;

  /// خيارات متابعة تحت أحدث نتيجة قراءة فقط (مرآة الويب).
  final List<AssistantReplyOption> options;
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

/// قيمة احتياطي القراءة العامة كنص واحد — مرآة `genericValueText`
/// في الويب: أرقام/نصوص كما هي، وقوائم بفاصلها، وكائنات متداخلة
/// بأسطرها — فلا يظهر JSON خام مهما رجع. الفاصل يمرّره الـView
/// من ARB (`settings_join_separator`).
String genericValueText(Object? value, String separator) {
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  if (value is List) {
    return value
        .map((v) => genericValueText(v, separator))
        .where((s) => s.isNotEmpty)
        .join(separator);
  }
  if (value is Map) {
    return value.entries
        .map((e) => '${e.key}: ${genericValueText(e.value, separator)}')
        .where((s) => !s.endsWith(': '))
        .join(' · ');
  }
  return '';
}

/// مداخل نتيجة قراءة عامة كأسطر «تسمية: قيمة» مصممة — احتياطي
/// أي أداة غير معروفة الشكل (group_report/compare_groups وغيرها).
List<({String label, String value})> genericReadEntries(
  Map<String, Object?> result,
  String separator,
) {
  return [
    for (final e in result.entries)
      if (genericValueText(e.value, separator).isNotEmpty)
        (label: e.key, value: genericValueText(e.value, separator)),
  ];
}

/// شريط نسبة واحد في بطاقة نتيجة — تسميته إما مفتاح ARB
/// (نسبة تسليم الواجب) أو اسم مجموعة خام.
class ResultBar {
  const ResultBar({this.labelKey, this.labelRaw, required this.rate});

  final String? labelKey;
  final String? labelRaw;
  final num rate;
}

/// أشرطة النسب — مرآة `ResultBars` في الويب: من أرقام النتيجة
/// نفسها؛ غياب المقام أو النسبة = لا شريط (لا نسبة مخترعة).
List<ResultBar> resultBars(String tool, Map<String, Object?> result) {
  final bars = <ResultBar>[];
  if (tool == 'homework_summary') {
    final attended = readNum(result['attended']);
    if (attended > 0) {
      bars.add(
        ResultBar(
          labelKey: 'assistant_bar_homework_rate',
          rate: (readNum(result['submitted']) / attended * 100).round(),
        ),
      );
    }
  } else if (tool == 'group_report') {
    final hw = result['homework'];
    if (hw is Map && hw['rate'] is num) {
      bars.add(
        ResultBar(
          labelKey: 'assistant_bar_homework_rate',
          rate: hw['rate'] as num,
        ),
      );
    }
  } else if (tool == 'compare_groups') {
    for (final g in readRecords(result['groups'])) {
      final hw = g['homework'];
      if (hw is Map && hw['rate'] is num) {
        final name = readStr(g['name']);
        bars.add(
          ResultBar(
            labelRaw: name.isNotEmpty ? name : readStr(g['group_id']),
            rate: hw['rate'] as num,
          ),
        );
      }
    }
  }
  return bars;
}

/// نص النتيجة القابل للنسخ/المشاركة — مرآة `readShareText`:
/// نص الإجابة المختصر إن حضر، وإلا أسطر «تسمية: قيمة».
String readShareText(
  Map<String, Object?> result,
  String? answerText,
  String separator,
) {
  if (answerText != null && answerText.isNotEmpty) return answerText;
  return genericReadEntries(result, separator)
      .map((e) => '${e.label}: ${e.value}')
      .join('\n');
}
