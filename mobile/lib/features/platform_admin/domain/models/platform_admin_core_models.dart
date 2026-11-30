import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// نماذج أدمن المنصة الأساسية + محلّلاتها — عقود §9-4 v3.9.
/// المحلّلات مرآة الويب حرفيًا (`platform-admin/api.ts` /
/// `dashboard.ts` / `panel.ts` / `announcements.ts` / `devices.ts`):
/// الغائب/المشوّه ⇒ 0/فارغ/null حسب العقد — بلا كسر وبلا قيم مخترعة.

/// قيمة عددية آمنة من حمولة jsonb غير موثوقة الشكل: رقم صحيح ≥ 0 أو 0.
int asCount(Object? value) =>
    value is num && value.isFinite && value > 0 ? value.floor() : 0;

/// نص غير فارغ أو null.
String? asText(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// نص أو '' عند الغياب/التشوّه.
String asStringOrEmpty(Object? value) => value is String ? value : '';

/// أرقام المنصة التجميعية كما ترجع من platform_overview().
class PlatformOverview {
  const PlatformOverview({
    required this.teachersTotal,
    required this.teachersActivated,
    required this.studentsTotal,
  });

  /// تحويل حمولة platform_overview الخام — أي قيمة غائبة/مشوّهة ⇒ 0.
  static PlatformOverview parse(Object? data) {
    final row = data is Map ? data : const <String, Object?>{};
    return PlatformOverview(
      teachersTotal: asCount(row['teachers_total']),
      teachersActivated: asCount(row['teachers_activated']),
      studentsTotal: asCount(row['students_total']),
    );
  }

  final int teachersTotal;
  final int teachersActivated;
  final int studentsTotal;
}

/// يوم واحد في سلسلة نمو تسجيلات المدرسين.
class GrowthDay {
  const GrowthDay({
    required this.day,
    required this.newCount,
    required this.cumulative,
  });

  /// تحويل صف نمو خام — null عند التشوّه (يُتخطى من السلسلة).
  static GrowthDay? tryParse(Object? data) {
    if (data is! Map) return null;
    final day = data['day'];
    if (day is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
      return null;
    }
    return GrowthDay(
      day: day,
      newCount: asCount(data['new_count']),
      cumulative: asCount(data['cumulative']),
    );
  }

  /// تاريخ اليوم القاهري بصيغة ISO (YYYY-MM-DD).
  final String day;
  final int newCount;
  final int cumulative;
}

/// تجميعات لوحة القيادة كما ترجع من platform_dashboard().
class PlatformDashboard {
  const PlatformDashboard({
    required this.teachersTotal,
    required this.teachersNewThisMonth,
    required this.teachersNewLastMonth,
    required this.studentsTotal,
    required this.studentsNewThisMonth,
    required this.studentsNewLastMonth,
    required this.subscriptionsActive,
    required this.subscriptionsNewThisMonth,
    required this.subscriptionsNewLastMonth,
    required this.growth,
  });

  /// تحويل حمولة platform_dashboard الخام — القيم الغائبة/المشوّهة ⇒ 0،
  /// والإيراد null مهما رجع من الخادم.
  static PlatformDashboard parse(Object? data) {
    final row = data is Map ? data : const <String, Object?>{};
    final growthRaw = row['growth'];
    final growth = <GrowthDay>[];
    if (growthRaw is List) {
      for (final item in growthRaw) {
        final day = GrowthDay.tryParse(item);
        if (day != null) growth.add(day);
      }
    }
    return PlatformDashboard(
      teachersTotal: asCount(row['teachers_total']),
      teachersNewThisMonth: asCount(row['teachers_new_this_month']),
      teachersNewLastMonth: asCount(row['teachers_new_last_month']),
      studentsTotal: asCount(row['students_total']),
      studentsNewThisMonth: asCount(row['students_new_this_month']),
      studentsNewLastMonth: asCount(row['students_new_last_month']),
      subscriptionsActive: asCount(row['subscriptions_active']),
      subscriptionsNewThisMonth:
          asCount(row['subscriptions_new_this_month']),
      subscriptionsNewLastMonth:
          asCount(row['subscriptions_new_last_month']),
      growth: growth,
    );
  }

  final int teachersTotal;
  final int teachersNewThisMonth;
  final int teachersNewLastMonth;
  final int studentsTotal;
  final int studentsNewThisMonth;
  final int studentsNewLastMonth;
  final int subscriptionsActive;
  final int subscriptionsNewThisMonth;
  final int subscriptionsNewLastMonth;

  /// null دائمًا حتى تُعتمد الأسعار وتوجد مدفوعات اشتراكات مسجلة.
  final Null monthlyRevenue = null;

  final List<GrowthDay> growth;
}

/// مؤشرات المنصة كما ترجع من platform_indicators().
class PlatformIndicators {
  const PlatformIndicators({
    required this.teachersTotal,
    required this.teachersActivated,
    required this.teachersNew7d,
    required this.teachersNew30d,
    required this.studentsTotal,
    required this.subscriptionsByPlan,
  });

  /// تحويل حمولة platform_indicators الخام — مفاتيح الباقات الست
  /// ثابتة (غياب أي مفتاح = 0)، والإيراد null قسرًا.
  static PlatformIndicators parse(Object? data) {
    final row = data is Map ? data : const <String, Object?>{};
    final byPlan = row['subscriptions_by_plan'];
    final byPlanMap = byPlan is Map ? byPlan : const <String, Object?>{};
    return PlatformIndicators(
      teachersTotal: asCount(row['teachers_total']),
      teachersActivated: asCount(row['teachers_activated']),
      teachersNew7d: asCount(row['teachers_new_7d']),
      teachersNew30d: asCount(row['teachers_new_30d']),
      studentsTotal: asCount(row['students_total']),
      subscriptionsByPlan: {
        for (final slug in PlanSlug.values)
          slug: asCount(byPlanMap[slug.wire]),
      },
    );
  }

  final int teachersTotal;
  final int teachersActivated;
  final int teachersNew7d;
  final int teachersNew30d;
  final int studentsTotal;
  final Map<PlanSlug, int> subscriptionsByPlan;

  /// الإيراد المتوقع — null دائمًا في هذه الخطوة: لا أسعار معتمدة.
  final Null expectedRevenue = null;
}

/// مساحة عمل واحدة كما ترجع من platform_workspaces().
class PlatformWorkspace {
  const PlatformWorkspace({
    required this.teacherId,
    required this.displayName,
    required this.handle,
    required this.ownerEmail,
    required this.createdAt,
    required this.accountActivated,
    required this.planSlug,
    required this.subscriptionStatus,
    required this.trialEndsAt,
    required this.studentsCount,
    required this.lastActivityAt,
  });

  /// تحويل حمولة platform_workspaces الخام (مصفوفة jsonb) — صف بلا
  /// teacher_id يُتخطى، وأي قيمة مشوّهة تسقط لقيمة آمنة.
  static List<PlatformWorkspace> parseList(Object? data) {
    if (data is! List) return const [];
    final out = <PlatformWorkspace>[];
    for (final item in data) {
      if (item is! Map) continue;
      final teacherId = item['teacher_id'];
      if (teacherId is! String || teacherId.isEmpty) continue;
      out.add(
        PlatformWorkspace(
          teacherId: teacherId,
          displayName: asStringOrEmpty(item['display_name']),
          handle: asText(item['handle']),
          ownerEmail: asStringOrEmpty(item['owner_email']),
          createdAt: asStringOrEmpty(item['created_at']),
          accountActivated: item['account_activated'] == true,
          planSlug: asText(item['plan_slug']),
          subscriptionStatus: asText(item['subscription_status']),
          trialEndsAt: asText(item['trial_ends_at']),
          studentsCount: asCount(item['students_count']),
          lastActivityAt: asText(item['last_activity_at']),
        ),
      );
    }
    return out;
  }

  final String teacherId;
  final String displayName;

  /// اسم المستخدم (0085) — null قبل تطبيقها أو قبل اختياره.
  final String? handle;
  final String ownerEmail;
  final String createdAt;
  final bool accountActivated;
  final String? planSlug;
  final String? subscriptionStatus;
  final String? trialEndsAt;
  final int studentsCount;
  final String? lastActivityAt;
}

/// مدخل تسجيل مدرس من اللوحة — نفس خيارات باقة التفعيل.
class RegisterTeacherInput {
  const RegisterTeacherInput({
    required this.displayName,
    required this.email,
    required this.phone,
    required this.password,
    required this.choice,
  });

  final String displayName;
  final String email;
  final String phone;
  final String password;
  final ActivationChoice choice;
}

/// نتيجة تسجيل مدرس من الدالة الحدّية — فشل مصنّف لا خطأ خام.
sealed class RegisterTeacherResult {
  const RegisterTeacherResult();
}

/// نجاح — مع معرّف المدرس المنشأ.
final class RegisterTeacherOk extends RegisterTeacherResult {
  const RegisterTeacherOk(this.teacherId);
  final String teacherId;
}

/// البريد مسجّل أصلًا.
final class RegisterTeacherEmailExists extends RegisterTeacherResult {
  const RegisterTeacherEmailExists();
}

/// الرفض (غير مصرّح).
final class RegisterTeacherForbidden extends RegisterTeacherResult {
  const RegisterTeacherForbidden();
}

/// أي فشل آخر.
final class RegisterTeacherFailed extends RegisterTeacherResult {
  const RegisterTeacherFailed();
}

/// نتيجة فحص حي واحد: يرد أو لا يرد — الفحص لا يرمي أبدًا.
class HealthProbeResult {
  const HealthProbeResult({required this.ok, required this.latencyMs});

  final bool ok;

  /// زمن الرد بالمللي ثانية (لفحص التطبيق فقط؛ فحص القاعدة null دائمًا).
  final int? latencyMs;
}

/// روابط النظام الرسمية — البرودكشن null حتى يُضبط رابطه عند الإطلاق.
///
/// انحراف موثّق عن الويب (`SystemLinks.demo: string` غير قابل
/// للـnull هناك): على الموبايل أصل الويب (`WEB_ORIGIN`) فارغ في
/// فلافيور الإنتاج حتى تأكيد المدير/المالك، فالديمو/الحجز null
/// عند غيابه بدل رابط مخترع.
class SystemLinks {
  const SystemLinks({
    required this.production,
    required this.demo,
    required this.booking,
  });

  final String? production;
  final String? demo;
  final String? booking;
}
