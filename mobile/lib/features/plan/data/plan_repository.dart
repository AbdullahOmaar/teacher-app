import 'package:mister/features/plan/domain/models/entitlements.dart';

/// ريبو الباقة والاستحقاقات — عقود §9-10 (F3-T11 — الخط أ).
///
/// ⚠️ مؤقت (F3-T5): واجهة مصغّرة لما تحتاجه شاشة الصفحة العامة
/// فقط (`myEntitlements` — بانر القفل + شارة الباقة). F3-T11 يبني
/// الواجهة الكاملة (§9-10: `mySubscription` + `usageSummary` +
/// موديلات `Subscription`/`UsageSummary`) ويستبدل/يوسّع هذا الملف
/// — كود F3-T5 يستدعي `myEntitlements` فقط فيبقى شغالًا بلا تغيير.
/// التبعية موثّقة بالاسم في جسم PR ‏F3-T5 (نفس نمط F3-T3).
abstract interface class PlanRepository {
  /// الاستحقاقات الفعّالة — `null` شرعي (بلا باقة ⇒ حالة
  /// «لا باقة» مصممة، مش باقة افتراضية مخترعة).
  Future<Entitlements?> myEntitlements(String teacherId);
}

/// وهمي حتمي مؤقت — يطابق حقيقة الديمو الحية **بعد قرار مدير
/// #163** (تجاوز أدمن `6f39d79c-c10e-4a3b-a8d4-390b54c51b5e` —
/// ‏`feature`/`personal_page`/`true` — بلا انتهاء — سببه «قرار
/// مدير #163 — تفعيل تجريبي قابل للتراجع للتحقق الحي من الظهور
/// العام (F3-T5)»؛ التراجع:
/// ‏`revoke_account_override('6f39d79c-c10e-4a3b-a8d4-390b54c51b5e')`):
/// ‏`public_teacher_profile('me_tagryby')` ترجع `found: true` حيًا
/// (كانت `found=false` قبل القلب) — فالافتراضي **مستحق**
/// (بانر القفل مخفي) وبلا سلاج باقة (الديمو بلا اشتراك ⇒ بلا
/// شارة). الاختبارات تمرّر `personalPage: false` لالتقاط مسار
/// القفل (الحالة الحية قبل القلب).
class FakePlanRepository implements PlanRepository {
  FakePlanRepository({this.personalPage = true, this.planSlug});

  final bool personalPage;
  final String? planSlug;

  @override
  Future<Entitlements?> myEntitlements(String teacherId) async =>
      Entitlements(personalPage: personalPage, planSlug: planSlug);
}
