// مفتاح مزوّد المساعد (BYOK) + حلّ أسماء المعاينة — عقود v3.1 §9-1
// (من `src/features/assistant/apiAssistant.ts` + `settings/AssistantKeyCard.tsx`).

/// مزوّدو الذكاء المدعومون.
enum AssistantProviderId {
  openai('openai'),
  anthropic('anthropic'),
  gemini('gemini'),
  openaiCompatible('openai_compatible');

  const AssistantProviderId(this.wireValue);
  final String wireValue;

  static AssistantProviderId? fromWire(String? value) {
    for (final provider in AssistantProviderId.values) {
      if (provider.wireValue == value) return provider;
    }
    return null;
  }
}

/// النماذج الافتراضية عند غياب اختيار المدرّس — مرآة
/// PROVIDER_DEFAULT_MODELS في الدالة (و`apiAssistant.ts`).
const Map<AssistantProviderId, String?> providerDefaultModels = {
  AssistantProviderId.openai: 'gpt-4o-mini',
  AssistantProviderId.anthropic: 'claude-haiku-4-5',
  AssistantProviderId.gemini: 'gemini-3.1-flash-lite',
  AssistantProviderId.openaiCompatible: null,
};

/// حالة مفتاح المزوّد كما ترجعها الدالة (`key_status` / `key_save`).
/// المفتاح نفسه لا يرجع أبدًا — الحالة فقط: محفوظ؟ + المزوّد + النموذج + التاريخ.
class ProviderKeyStatus {
  const ProviderKeyStatus({
    required this.isSet,
    required this.provider,
    required this.model,
    required this.updatedAt,
  });

  factory ProviderKeyStatus.fromJson(Map<String, dynamic> json) {
    return ProviderKeyStatus(
      isSet: json['is_set'] == true,
      provider: json['provider'] is String ? json['provider'] as String : null,
      model: json['model'] is String ? json['model'] as String : null,
      updatedAt:
          json['updated_at'] is String ? json['updated_at'] as String : null,
    );
  }

  final bool isSet;
  final String? provider;
  final String? model;
  final String? updatedAt;
}

/// مدخلات حفظ مفتاح مزوّد — المفتاح الصريح يمر مرة واحدة عند الحفظ فقط.
class ProviderKeyInput {
  const ProviderKeyInput({
    required this.provider,
    required this.model,
    required this.baseUrl,
    required this.keyValue,
  });

  final AssistantProviderId provider;

  /// النموذج (فارغ = الافتراضي) — يُقصّ لـ 100 حرف عند الإرسال (الخادم).
  final String? model;

  /// رابط أساس المزوّد المتوافق (لازم `https://` — انظر `validate`).
  final String? baseUrl;

  /// قيمة المفتاح الصريحة — لا تُخزَّن في أي حالة عميل بعد الإرسال.
  final String keyValue;

  /// تحقق عميلًا قبل الإرسال (مرآة الخادم + البطاقة): المفتاح 8–4096 حرفًا
  /// بعد القصّ؛ و`openai_compatible` يشترط رابط أساس `https://` + نموذجًا
  /// غير فارغ. يعيد مفتاح ARB للخطأ أو null عند الصلاحية.
  String? validate() {
    final candidate = keyValue.trim();
    if (candidate.length < 8 || candidate.length > 4096) {
      return 'assistant_key_save_failed';
    }
    if (provider == AssistantProviderId.openaiCompatible) {
      final url = baseUrl?.trim() ?? '';
      final modelName = model?.trim() ?? '';
      if (!url.startsWith('https://') || modelName.isEmpty) {
        return 'assistant_key_save_failed';
      }
    }
    return null;
  }

  /// النموذج المُرسَل: مقصوص أو null عند الفراغ (الافتراضي خادميًا).
  String? get normalizedModel {
    final trimmed = model?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return trimmed.length > 100 ? trimmed.substring(0, 100) : trimmed;
  }

  /// رابط الأساس المُرسَل: لـ`openai_compatible` فقط، وإلا null.
  String? get normalizedBaseUrl {
    if (provider != AssistantProviderId.openaiCompatible) return null;
    final trimmed = baseUrl?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// مجموعة من مجموعات السنتر (غير المؤرشفة) — لمنتقي الإجراءات السريعة.
class AssistantGroup {
  const AssistantGroup({required this.id, required this.name});

  factory AssistantGroup.fromJson(Map<String, dynamic> json) {
    return AssistantGroup(
      id: json['id'].toString(),
      name: json['name'] is String ? json['name'] as String : '',
    );
  }

  final String id;
  final String name;
}

/// تسمية حصة (تاريخها + مجموعتها) — لمعاينة اقتراح الواجب.
class SessionLabel {
  const SessionLabel({required this.date, required this.groupId});

  factory SessionLabel.fromJson(Map<String, dynamic> json) {
    return SessionLabel(
      date: json['session_date'] is String
          ? json['session_date'] as String
          : '',
      groupId:
          json['group_id'] is String ? json['group_id'] as String : '',
    );
  }

  final String date;
  final String groupId;
}
