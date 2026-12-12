import 'package:mister/features/entitlements/domain/feature_registry.dart';

/// تحويل حمولة `effective_entitlements` إلى حالات — مرآة
/// `parseFeatureStates` في `src/lib/features/states.ts`.
///
/// القواعد المنقولة حرفياً:
/// - الحسم **خادمي بالكامل**؛ العميل يرسم المحسوم فقط ولا يعيد الحل.
/// - الغائب أو المجهول = `working` (التدهور الآمن نحو الفتح).
/// - `states` قد تحمل نصاً مباشراً أو كائن `{state, plan}`؛ الشقيق
///   `unlock_plans` يغلب عند التعارض.
/// - حمولة غير معروفة أو غائبة ⇒ كل المفاتيح `working` و`resolved=false`.
class ParsedFeatureStates {
  const ParsedFeatureStates({
    required this.states,
    required this.unlockPlans,
    required this.statesAvailable,
    required this.resolved,
  });

  /// الحالة المحسومة لكل مفتاح في السجل — مكتملة دائماً.
  final Map<String, FeatureState> states;

  /// سلاج الباقة التي تفتح كل مفتاح مقفول (عند معرفتها).
  final Map<String, String> unlockPlans;

  /// هل حملت الحمولة حقل `states` فعلاً؟
  final bool statesAvailable;

  /// هل وصلت حمولة فعلية؟ قبلها لا يُحسم أي قفل.
  final bool resolved;

  FeatureState stateOf(String key) => states[key] ?? FeatureState.working;
}

FeatureState? _asState(Object? value) {
  if (value is! String) return null;
  return switch (value) {
    'working' => FeatureState.working,
    'plan_locked' => FeatureState.planLocked,
    'hidden' => FeatureState.hidden,
    _ => null,
  };
}

ParsedFeatureStates parseFeatureStates(Object? data) {
  final states = <String, FeatureState>{
    for (final def in featureRegistry) def.key: FeatureState.working,
  };
  final unlockPlans = <String, String>{};

  if (data is! Map) {
    return ParsedFeatureStates(
      states: states,
      unlockPlans: unlockPlans,
      statesAvailable: false,
      resolved: false,
    );
  }

  final raw = data['states'];
  if (raw is Map) {
    for (final def in featureRegistry) {
      final value = raw[def.key];
      if (value is String) {
        final s = _asState(value);
        if (s != null) states[def.key] = s;
      } else if (value is Map) {
        final s = _asState(value['state']);
        if (s != null) {
          states[def.key] = s;
          final plan = value['plan'];
          if (plan is String && plan.isNotEmpty) unlockPlans[def.key] = plan;
        }
      }
    }
  }

  // مسار ما قبل 0100 (بلا حقل states): اشتقاق واحد موروث — الصفحة
  // الشخصية كانت الفيتشر الوحيدة المستهلكة، وقيمتها الفعّالة غير true
  // تعني «مقفولة بباقة». يُطبَّق فقط عندما تحمل الحمولة خريطة features.
  final features = data['features'];
  if (raw is! Map && features is Map && features['personal_page'] != true) {
    states['personal_page'] = FeatureState.planLocked;
  }

  final rawPlans = data['unlock_plans'];
  if (rawPlans is Map) {
    for (final def in featureRegistry) {
      final plan = rawPlans[def.key];
      if (plan is String && plan.isNotEmpty) unlockPlans[def.key] = plan;
    }
  }

  return ParsedFeatureStates(
    states: states,
    unlockPlans: unlockPlans,
    statesAvailable: raw is Map,
    resolved: true,
  );
}
