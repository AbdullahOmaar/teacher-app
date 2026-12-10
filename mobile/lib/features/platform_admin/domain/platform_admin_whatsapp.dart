// قسم واتساب المنصة في لوحة الأدمن (0119) — مرآة
// `platform-admin/whatsapp.ts` في الويب حرفيًا: رقم المنصة
// وتسجيله/تبديله، قناة وسقف كل سنتر، واستهلاكه من العدّاد
// المرجعي — فوق الأساس القائم بلا إعادة بناء.
// • الرقم المسجّل مرجع Meta للعرض فقط (رقم عرض + معرّفات) — لا
//   سرّ ولا توكن في هذه الطبقة إطلاقًا؛ التسجيل الأول عند Meta.
// • الإرسال الحي يبقى مقفولًا بقرار المالك ق4: هذه الطبقة إدارة
//   وتجهيز وعدّ، ومفتاح القتل يُقرأ سياقًا ولا يُقلب من هنا.
// • غياب 0119 ⇒ القراءة null فيُعرض القسم «قريباً» مصممة؛
//   وغياب الرقم المسجّل حالة مصممة داخل القسم الجاهز لا قسم نائم.

/// إعدادات رقم منصة واتساب كما ترجع من
/// `platform_whatsapp_overview()`.
class PlatformWhatsappSettings {
  const PlatformWhatsappSettings({
    required this.registered,
    required this.displayNumber,
    required this.phoneNumberId,
    required this.wabaId,
    required this.channelEnabled,
    required this.autoSendEnabled,
    required this.updatedAt,
  });

  /// رقم مسجّل فعلًا = phone_number_id غير خالٍ في القاعدة.
  final bool registered;
  final String? displayNumber;
  final String? phoneNumberId;
  final String? wabaId;

  /// علم تفعيل قناة المنصة (0119) — إدارة، لا يعني إرسالًا حيًا.
  final bool channelEnabled;

  /// مفتاح قتل الإرسال الآلي (0073) — قراءة سياق فقط من هذا القسم.
  final bool autoSendEnabled;
  final String? updatedAt;
}

/// صف سنتر في قسم واتساب المنصة: حوكمة المنصة + استهلاكه وحدوده.
class WhatsappCentreRow {
  const WhatsappCentreRow({
    required this.teacherId,
    required this.displayName,
    required this.handle,
    required this.channelEnabled,
    required this.monthlyCap,
    required this.planMessagesLimit,
    required this.messagesUsed,
    required this.ownNumberConfigured,
    required this.ownChannelEnabled,
  });

  final String teacherId;
  final String displayName;
  final String? handle;

  /// مفتاح قناة المنصة لهذا السنتر (0119 — افتراضي مفعّل).
  final bool channelEnabled;

  /// السقف الشهري الإداري (رسائل) — null = بلا سقف إداري.
  final int? monthlyCap;

  /// حد رسائل الباقة الفعّال (max_messages_month) — null = بلا حد.
  final int? planMessagesLimit;

  /// رسائل الشهر الحالي من العدّاد المرجعي (0062/0094).
  final int messagesUsed;

  /// للسنتر رقم Meta خاص مُعدّ في إعداده الذاتي (0026).
  final bool ownNumberConfigured;

  /// مفتاح السنتر الذاتي لقناته الخاصة (0026).
  final bool ownChannelEnabled;
}

/// حمولة القسم كاملة: الإعدادات + صفوف السناتر.
class PlatformWhatsappOverview {
  const PlatformWhatsappOverview({
    required this.settings,
    required this.centres,
  });

  final PlatformWhatsappSettings settings;
  final List<WhatsappCentreRow> centres;

  /// تحويل حمولة `platform_whatsapp_overview()` الخام إلى شكل
  /// العميل — مرآة `parsePlatformWhatsappOverview` في الويب:
  /// الصف بلا معرّف/اسم نصيين يُتخطى بلا كسر.
  static PlatformWhatsappOverview parse(Map<String, dynamic>? data) {
    final root = data ?? const <String, dynamic>{};
    final s = root['settings'] is Map
        ? (root['settings'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final settings = PlatformWhatsappSettings(
      registered: _asBool(s['registered']),
      displayNumber: _asTextOrNull(s['display_number']),
      phoneNumberId: _asTextOrNull(s['phone_number_id']),
      wabaId: _asTextOrNull(s['waba_id']),
      channelEnabled: _asBool(s['channel_enabled']),
      autoSendEnabled: _asBool(s['auto_send_enabled']),
      updatedAt: _asTextOrNull(s['updated_at']),
    );
    final centres = <WhatsappCentreRow>[];
    final rawCentres = root['centres'];
    if (rawCentres is List) {
      for (final item in rawCentres) {
        if (item is! Map) continue;
        final row = item.cast<String, dynamic>();
        final teacherId = row['teacher_id'];
        final displayName = row['display_name'];
        if (teacherId is! String || displayName is! String) continue;
        centres.add(
          WhatsappCentreRow(
            teacherId: teacherId,
            displayName: displayName,
            handle: _asTextOrNull(row['handle']),
            channelEnabled: _asBool(row['channel_enabled']),
            monthlyCap: _asCountOrNull(row['monthly_cap']),
            planMessagesLimit: _asCountOrNull(row['plan_messages_limit']),
            messagesUsed: _asCountOrNull(row['messages_used']) ?? 0,
            ownNumberConfigured: _asBool(row['own_number_configured']),
            ownChannelEnabled: _asBool(row['own_channel_enabled']),
          ),
        );
      }
    }
    return PlatformWhatsappOverview(settings: settings, centres: centres);
  }
}

/// قيمة عددية آمنة من حمولة jsonb: عدد صحيح ≥ 0 أو null.
int? _asCountOrNull(Object? value) =>
    value is num && value.isFinite && value >= 0 ? value.floor() : null;

String? _asTextOrNull(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

bool _asBool(Object? value) => value == true;

/// السقف الفعّال الملزم لسنتر: الأدنى بين السقف الإداري وحد
/// الباقة — السقف الإداري يقف «فوق» حصة الباقة لا بديلًا عنها.
/// null عندما لا يوجد أي سقف (استهلاك بلا حد).
int? effectiveMonthlyCap(WhatsappCentreRow row) {
  final caps = [
    if (row.monthlyCap != null) row.monthlyCap!,
    if (row.planMessagesLimit != null) row.planMessagesLimit!,
  ];
  if (caps.isEmpty) return null;
  return caps.reduce((a, b) => a < b ? a : b);
}

/// مستوى قرب الاستهلاك من السقف — عتبتا الخطة: 80% تنبيه،
/// 100% بلوغ.
enum CapUsageLevel { ok, warn, full }

class CapUsageState {
  const CapUsageState({required this.percent, required this.level});

  /// نسبة الاستهلاك من السقف (0–100+) — null بلا سقف.
  final int? percent;
  final CapUsageLevel level;
}

/// حالة استهلاك سنتر مقابل سقفه الفعّال — قرار نقي للعرض.
CapUsageState capUsageState({required int messagesUsed, required int? cap}) {
  if (cap == null || cap <= 0) {
    return const CapUsageState(percent: null, level: CapUsageLevel.ok);
  }
  final percent = (messagesUsed / cap * 100).floor();
  if (messagesUsed >= cap) {
    return CapUsageState(percent: percent, level: CapUsageLevel.full);
  }
  if (percent >= 80) {
    return CapUsageState(percent: percent, level: CapUsageLevel.warn);
  }
  return CapUsageState(percent: percent, level: CapUsageLevel.ok);
}

/// نتيجة تحقق نموذج رقم المنصة — مرآة تحقق الخادم في 0119.
enum WhatsappNumberValidation { ok, displayRequired, phoneIdRequired }

/// تحقق نموذج تسجيل/تبديل الرقم: رقم العرض ومعرّف Meta يأتيان
/// معًا أو يُمسحان معًا (الإفراغ الكامل = مسح الرقم المسجّل)؛ نصف
/// زوج سجلّ ناقص لا يوجّه شيئًا فيُرفض هنا قبل الشبكة كما يرفضه
/// الخادم.
WhatsappNumberValidation validateWhatsappNumberInput({
  required String displayNumber,
  required String phoneNumberId,
}) {
  final hasDisplay = displayNumber.trim().isNotEmpty;
  final hasPhoneId = phoneNumberId.trim().isNotEmpty;
  if (hasDisplay && !hasPhoneId) {
    return WhatsappNumberValidation.phoneIdRequired;
  }
  if (!hasDisplay && hasPhoneId) {
    return WhatsappNumberValidation.displayRequired;
  }
  return WhatsappNumberValidation.ok;
}

/// مدخل حفظ سقف/قناة سنتر — يطابق توقيع
/// `platform_whatsapp_set_centre`.
class WhatsappCentreSettingsInput {
  const WhatsappCentreSettingsInput({
    required this.teacherId,
    required this.channelEnabled,
    required this.monthlyCap,
  });

  final String teacherId;
  final bool channelEnabled;
  final int? monthlyCap;
}

/// تحويل نص حقل السقف في الواجهة إلى قيمة الإرسال: فارغ = بلا
/// سقف إداري (null)، رقم صحيح موجب = سقف، وغير ذلك خطأ صياغة
/// يُرفض محليًا قبل الشبكة (الخادم يرفضه أيضًا — دفاع مزدوج).
({bool ok, int? value}) parseMonthlyCapInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return (ok: true, value: null);
  if (!RegExp(r'^\d+$').hasMatch(trimmed)) return (ok: false, value: null);
  final value = int.tryParse(trimmed);
  if (value == null || value < 1 || value > 1000000) {
    return (ok: false, value: null);
  }
  return (ok: true, value: value);
}
