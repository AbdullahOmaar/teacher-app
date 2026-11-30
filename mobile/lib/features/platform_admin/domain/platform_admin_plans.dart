import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';

/// دوال كتالوج الخطط والحالات العامة النقية — عقود §9-4 v3.9.
/// مرآة `platform-admin/plans.ts` حرفيًا.
/// (`parsePlanFeatures` في ملف النماذج — يحتاجه محلّل `PlanDefinition`.)

/// حالة مفتاح في خريطة صريحة — الغياب = افتراضي السجل (working).
FeatureStateValue resolvePlanFeatureState(
  Map<PageFeatureKey, FeatureStateValue> features,
  PageFeatureKey key,
) =>
    features[key] ?? FeatureStateValue.working;

/// مسودة كاملة من خريطة صريحة: كل مفتاح سجل له حالة (الغياب working).
FeatureStateDraft featureStateDraft(
  Map<PageFeatureKey, FeatureStateValue> features,
) => {
      for (final key in PageFeatureKey.values)
        key: features[key] ?? FeatureStateValue.working,
    };

/// حمولة set_plan_features من المسودة: المفاتيح غير الافتراضية بس —
/// غياب المفتاح في الخطة = working أصلاً، فالخريطة تبقى أدنى ما
/// يمكن والدالة تستبدلها كاملة خادمياً.
Map<PageFeatureKey, FeatureStateValue> buildPlanFeaturesPayload(
  FeatureStateDraft draft,
) {
  final out = <PageFeatureKey, FeatureStateValue>{};
  for (final key in PageFeatureKey.values) {
    final state = draft[key];
    if (state != null && state != FeatureStateValue.working) {
      out[key] = state;
    }
  }
  return out;
}

/// حمولة set_plan_limits: حدود العميل (camelCase) إلى مفاتيح القاعدة.
Map<String, int?> buildPlanLimitsPayload(PlanLimits limits) => {
      'max_students': limits.maxStudents,
      'max_messages_month': limits.maxMessagesMonth,
      'max_storage_mb': limits.maxStorageMb,
      'max_team_members': limits.maxTeamMembers,
      'max_ai_messages_month': limits.maxAiMessagesMonth,
    };

/// فروق الحالات العالمية بين المحفوظ والمسودة — ما يُرسل فعلاً عند
/// الحفظ (كل تغيير نداء RPC موثّق بسطر تدقيقه الخاص خادمياً).
List<FeatureStateChange> diffFeatureStates(
  FeatureStateDraft saved,
  FeatureStateDraft draft,
) {
  final out = <FeatureStateChange>[];
  for (final key in PageFeatureKey.values) {
    final state = draft[key];
    if (state != null && state != saved[key]) {
      out.add(FeatureStateChange(featureKey: key, state: state));
    }
  }
  return out;
}

/// مسودة الحالات العالمية الكاملة من الصفوف الصريحة (الغياب working).
FeatureStateDraft globalFeatureStateDraft(List<GlobalFeatureState> rows) {
  final explicit = <PageFeatureKey, FeatureStateValue>{};
  for (final row in rows) {
    explicit[row.featureKey] = row.state;
  }
  return featureStateDraft(explicit);
}
