import 'package:mister/features/entitlements/domain/feature_registry.dart';
import 'package:mister/features/entitlements/domain/feature_states.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';

/// مفاتيح القدرة العشرة — عقود §9-10 (0059/0063).
/// التهجئة حرفيًا كما في سجل عميل الويب (`FEATURE_LIST`) — بلا
/// تعيين منحرف يخترعه الموبايل (عدم التطابق مع حلقة حالات
/// الخادم `'assistant'`/`'team'` موثّق في العقد — الإصلاح على
/// مسار الويب، انظر §11 Q-2).
const List<String> featureKeys = [
  'whatsapp_auto',
  'ai_assistant',
  'team_accounts',
  'online_payments',
  'personal_page',
  'verification_required',
  'verification_channel_email',
  'verification_channel_whatsapp',
  'verification_channel_sms',
  'confirmation_required',
];

/// الاستحقاقات الفعّالة الكاملة — عقود §9-10 (v3.4).
/// قراءة `effective_entitlements`؛ `null` شرعي (بلا باقة ⇒ حالة
/// «لا باقة» مصممة). محلّل الويب `parseEffectiveEntitlements`
/// حرفيًا: null عند مفقود/مشوّه (الحدود مطلوبة)؛ حالة مجهولة
/// ⇒ `'trial'`؛ `states`/`unlock_plans` الغائبة (قبل 0100)
/// ⇒ فارغة بلا كسر؛ الفعّال = حدود الباقة ⊕ التجاوزات النشطة
/// فقط — والحسم خادمي بالكامل (الموبايل يرسم القيم المحسومة فقط).
class EffectiveEntitlements {
  const EffectiveEntitlements({
    required this.teacherId,
    required this.planSlug,
    required this.status,
    this.trialEndsAt,
    required this.limits,
    required this.features,
    required this.settings,
    required this.verification,
    required this.confirmation,
    required this.overridesApplied,
    required this.states,
    required this.unlockPlans,
    required this.statesAvailable,
  });

  /// null = الحمولة مفقودة أو مشوّهة (بلا استثناء — المتصل يخفي
  /// البطاقة/الشارة بأدب).
  static EffectiveEntitlements? tryParse(Object? json) {
    if (json is! Map) return null;
    final map =
        json is Map<String, dynamic> ? json : json.cast<String, dynamic>();
    final teacherId = map['teacher_id'];
    final limitsJson = map['limits'];
    if (teacherId is! String) return null;
    if (limitsJson is! Map) return null;
    final limitsMap = limitsJson is Map<String, dynamic>
        ? limitsJson
        : limitsJson.cast<String, dynamic>();
    final featureStates = parseFeatureStates(map);
    return EffectiveEntitlements(
      teacherId: teacherId,
      planSlug: map['plan_slug'] as String?,
      status: _parseStatus(map['status']),
      trialEndsAt: _parseDate(map['trial_ends_at']),
      limits: PlanLimits.fromJson(limitsMap),
      features: _parseFeatures(map['features']),
      settings: _asMap(map['settings']),
      verification: _asMap(map['verification']),
      confirmation: _asMap(map['confirmation']),
      overridesApplied: _parseStrings(map['overrides_applied']),
      states: {
        if (featureStates.statesAvailable)
          for (final entry in featureStates.states.entries)
            if ((map['states'] as Map).containsKey(entry.key))
              entry.key: switch (entry.value) {
                FeatureState.planLocked => 'plan_locked',
                FeatureState.hidden => 'hidden',
                FeatureState.working => 'working',
              },
      },
      unlockPlans: featureStates.unlockPlans,
      statesAvailable: featureStates.statesAvailable,
    );
  }

  final String teacherId;

  /// سلاج الباقة الفعّالة — null = بلا باقة (بلا شارة).
  final String? planSlug;

  /// `'active'|'trial'|'past_due'|'cancelled'` — مجهولة ⇒ `'trial'`.
  final String status;
  final DateTime? trialEndsAt;

  /// الحدود الفعّالة الخمسة — null = بلا حد.
  final PlanLimits limits;

  /// خريطة القدرة العشرية (مفاتيح معروفة بقيم منطقية فقط).
  final Map<String, bool> features;

  /// إعدادات 0063 (`confirmation_channel` …) — خريطة خام.
  final Map<String, dynamic> settings;

  /// قنوات التحقق — خريطة خام.
  final Map<String, dynamic> verification;

  /// تأكيد الحجز — خريطة خام.
  final Map<String, dynamic> confirmation;

  /// التجاوزات النشطة المطبّقة (بلا تجاوز ⇒ فارغة).
  final List<String> overridesApplied;

  /// حالات الفيتشرز المحسومة خادميًا (0100) — قبلها فارغة.
  final Map<String, String> states;

  /// أرخص باقة نشطة يكون فيها كل فيتشر شغّالًا (0100) — قبلها فارغة.
  final Map<String, String> unlockPlans;

  /// صحيح فقط عندما حملت الحمولة `states`/`unlock_plans` فعلًا
  /// (0100 مطبّقة) — وإلا مسار الحالات في F3-T12 يبقى على
  /// الاشتقاق القديم (`personal_page` فقط من features).
  final bool statesAvailable;

  /// هل الصفحة الشخصية مفعّلة لحسابك (`features.personal_page`) —
  /// الافتراضي false عند الغياب (محلّل الويب).
  bool get personalPage => features['personal_page'] == true;
}

/// خريطة القدرة: المفاتيح العشرة المعروفة بقيم منطقية فقط —
/// مفتاح مجهول أو قيمة غير منطقية يُتجاهل (مرآة `mergeEntitlements`).
Map<String, bool> _parseFeatures(Object? value) {
  final features = <String, bool>{};
  if (value is! Map) return features;
  for (final key in featureKeys) {
    final v = value[key];
    if (v is bool) features[key] = v;
  }
  return features;
}

/// خريطة خام — غير خريطة ⇒ فارغة (لا رمي).
Map<String, dynamic> _asMap(Object? value) {
  if (value is! Map) return const {};
  return value is Map<String, dynamic> ? value : value.cast<String, dynamic>();
}

/// قائمة سلاسل — غير قائمة ⇒ فارغة؛ غير السلاسل تُتجاهل.
List<String> _parseStrings(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is String) item,
  ];
}

/// حالة اشتراك معروفة، وإلا `'trial'` (مرآة الويب).
String _parseStatus(Object? value) {
  if (value is! String) return 'trial';
  return switch (value) {
    'active' || 'trial' || 'past_due' || 'cancelled' => value,
    _ => 'trial',
  };
}

/// تاريخ ISO، أو null عند الغياب/التشوّه (لا رمي).
DateTime? _parseDate(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}
