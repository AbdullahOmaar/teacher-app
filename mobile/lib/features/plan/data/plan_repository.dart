import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';

/// ريبو الباقة والاستحقاقات — عقود §9-10 (v3.4 — F3-T11).
///
/// غياب البيانات = حالة «لا باقة» مصممة (`null` شرعي) — لا باقة
/// افتراضية مخترعة؛ وغياب الـRPC ⇒ null (بطاقة/شارة تُخفى بأدب)
/// لا انهيار؛ والـ`check_usage_limit` موثّق في §9-10/§13 لكن بلا
/// مستهلك في F3-T11 — يُضاف مع أول مستهلك (نفس قاعدة `plan_limits`).
abstract interface class PlanRepository {
  /// الاشتراك الحالي — `null` شرعي (بلا باقة).
  Future<Subscription?> mySubscription(String teacherId);

  /// الاستحقاقات الفعّالة الكاملة (لا المصغّر) — `null` شرعي.
  Future<EffectiveEntitlements?> myEntitlements(String teacherId);

  /// ملخص الاستخدام الشهري — `null` شرعي.
  Future<UsageSummary?> usageSummary(String teacherId);
}

/// وهمي حتمي — لوضع البيانات الوهمية فقط (FakeDatabase).
///
/// الافتراضي `personalPage: true` يحاكي **الحالة المستحقة**
/// لاختبارات/لقطات شاشة الإدارة — لا حقيقة الديمو الحية:
/// قلب #163 (`6f39d79c…` — تجاوز أدمن `feature/personal_page/true`)
/// **اختفى** (متحقق حيًا 2026-11-30 ~07:5x —
/// `public_teacher_profile('me_tagryby')` ترجع `found: false`)،
/// فالريبو الحقيقي يقرأ `personal_page=false` للديمو وصفحة الملف
/// تُظهر بانر القفل حتى يُعاد القلب بقرار مدير (Q-1).
/// الاختبارات تمرّر `personalPage: false` لالتقاط مسار القفل.
class FakePlanRepository implements PlanRepository {
  FakePlanRepository({
    this.personalPage = true,
    this.planSlug,
    this.subscription,
    this.usage,
    this.overridesApplied = const [],
    this.states,
    this.unlockPlans = const {},
  });

  final bool personalPage;
  final String? planSlug;

  /// اشتراك ثابت للاختبارات/اللقطات — null = بلا باقة (حالة «لا
  /// باقة» المصممة)؛ الافتراضي يحافظ على سلوك الوهمي القائم
  /// (الاستحقاق فقط، بلا اشتراك ولا استخدام).
  final Subscription? subscription;

  /// ملخص استخدام ثابت — null = بلا ملخص (الحدود وحدها تُعرض).
  final UsageSummary? usage;

  /// تجاوزات نشطة ثابتة — غير فارغة ⇒ سطر «تفعيل خاص».
  final List<String> overridesApplied;

  /// حالات فيتشرز ثابتة (0100) — null = الحمولة بلا حقل states
  /// (قبل المهاجرة) فلا قسم مزايا؛ غير null ⇒ statesAvailable.
  final Map<String, String>? states;

  /// باقة فتح كل فيتشر مقفول (0100).
  final Map<String, String> unlockPlans;

  @override
  Future<Subscription?> mySubscription(String teacherId) async =>
      subscription;

  @override
  Future<EffectiveEntitlements?> myEntitlements(String teacherId) async {
    // عند وجود اشتراك ثابت تعكس الاستحقاقات حدوده وحالته (مرآة
    // الاشتراك التجريبي الحي: الحدود الفعّالة = حدود الباقة)؛ وإلا
    // السلوك القائم (استحقاق بلا حدود).
    final sub = subscription;
    return EffectiveEntitlements(
      teacherId: teacherId,
      planSlug: sub?.planSlug ?? planSlug,
      status: sub?.status ?? 'trial',
      trialEndsAt: sub?.trialEndsAt,
      limits: sub?.limits ?? const PlanLimits(),
      features: {'personal_page': personalPage},
      settings: const {},
      verification: const {},
      confirmation: const {},
      overridesApplied: overridesApplied,
      states: states ?? const {},
      unlockPlans: unlockPlans,
      statesAvailable: states != null,
    );
  }

  @override
  Future<UsageSummary?> usageSummary(String teacherId) async => usage;
}
