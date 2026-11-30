import 'package:mister/features/plan/domain/models/plan_limits.dart';

/// الاشتراك الحالي للمدرّس — عقود §9-10 (0058).
/// قراءة `my_subscription`؛ `null` شرعي (بلا باقة ⇒ حالة
/// «لا باقة» مصممة — لا باقة افتراضية مخترعة). محلّل الويب
/// `parseSubscription` حرفيًا: null عند صف مفقود/مشوّه
/// (الحدود مطلوبة)؛ حالة مجهولة ⇒ `'trial'`؛ `planName`
/// فارغ ⇒ `planSlug`.
class Subscription {
  const Subscription({
    required this.teacherId,
    required this.planSlug,
    required this.planName,
    required this.isPilot,
    required this.status,
    this.trialEndsAt,
    required this.limits,
  });

  /// null = الصف مفقود أو مشوّه (بلا استثناء — المتصل يخفي
  /// البطاقة بأدب).
  static Subscription? tryParse(Object? json) {
    if (json is! Map) return null;
    final map = json is Map<String, dynamic>
        ? json
        : json.cast<String, dynamic>();
    final teacherId = map['teacher_id'];
    final planSlug = map['plan_slug'];
    final limitsJson = map['limits'];
    if (teacherId is! String || planSlug is! String) return null;
    if (limitsJson is! Map) return null;
    final limitsMap = limitsJson is Map<String, dynamic>
        ? limitsJson
        : limitsJson.cast<String, dynamic>();
    final planName = map['plan_name'];
    return Subscription(
      teacherId: teacherId,
      planSlug: planSlug,
      planName: planName is String && planName.isNotEmpty
          ? planName
          : planSlug,
      isPilot: map['is_pilot'] as bool? ?? false,
      status: _parseStatus(map['status']),
      trialEndsAt: _parseDate(map['trial_ends_at']),
      limits: PlanLimits.fromJson(limitsMap),
    );
  }

  final String teacherId;
  final String planSlug;
  final String planName;
  final bool isPilot;

  /// `'active'|'trial'|'past_due'|'cancelled'` — مجهولة ⇒ `'trial'`.
  final String status;
  final DateTime? trialEndsAt;
  final PlanLimits limits;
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
