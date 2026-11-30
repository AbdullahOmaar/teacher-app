/// الاستحقاقات الفعّالة للمدرّس — عقود §9-10 (F3-T11).
/// قراءة `effective_entitlements`: مفتاح `features.personal_page`
/// + `planSlug` (`pro` ذهبية / `center` زرقاء / غيرها رمادية
/// «مجاني»؛ `null` ⇒ بلا شارة — مرآة صفحة المالك في الويب).
class Entitlements {
  const Entitlements({
    required this.personalPage,
    this.planSlug,
  });

  factory Entitlements.fromJson(Map<String, dynamic> json) {
    final features =
        (json['features'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Entitlements(
      personalPage: features['personal_page'] as bool? ?? false,
      planSlug: json['plan_slug'] as String?,
    );
  }

  /// هل الصفحة الشخصية مفعّلة لحسابك (`features.personal_page`).
  final bool personalPage;

  /// سلاج الباقة الفعّالة (`pro`/`pilot`/`center`/…) — null = بلا باقة.
  final String? planSlug;
}
