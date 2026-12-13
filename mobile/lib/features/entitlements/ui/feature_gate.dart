import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/features/entitlements/domain/feature_registry.dart';
import 'package:mister/features/entitlements/domain/feature_states.dart';
import 'package:mister/features/notfound/ui/not_found_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// حالات الفيتشرز المحسومة خادمياً — المصدر الوحيد:
/// `effective_entitlements(p_teacher_id)`.
///
/// **أي فشل في النداء ⇒ كل شيء «شغال»**، نفس تدهور الويب الآمن: القفل
/// عند الشك يمنع مدرساً دافعاً من ميزة اشتراها.
final featureStatesProvider = FutureProvider<ParsedFeatureStates>((ref) async {
  try {
    final teacherIdFuture = ref.watch(currentTeacherIdProvider.future);
    final teachers = ref.watch(teacherRepositoryProvider);
    final auth = ref.watch(authGatewayProvider);
    final service = ref.watch(supabaseServiceProvider);
    final teacherId = await teacherIdFuture;
    final workspace = await teachers.currentWorkspace();
    if (workspace.id != teacherId ||
        workspace.ownerUserId != auth.currentUserId) {
      return parseFeatureStates(null);
    }
    final data = await service
        .rpc('effective_entitlements', {'p_teacher_id': teacherId});
    return parseFeatureStates(data);
  } catch (_) {
    return parseFeatureStates(null);
  }
});

/// حارس مسار الفيتشر — مرآة `FeatureGate.tsx` في الويب:
/// شغالة ⇒ المحتوى · مقفولة بباقة ⇒ صفحة القفل · مخفية ⇒ «غير موجود» ·
/// وقبل حلّ الحمولة أو عند الفشل ⇒ المحتوى كما هو.
class FeatureGate extends ConsumerWidget {
  const FeatureGate({
    required this.featureKey,
    required this.child,
    this.standalone = false,
    super.key,
  });

  final String featureKey;
  final Widget child;
  final bool standalone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parsed = ref.watch(featureStatesProvider).valueOrNull;
    if (parsed == null || !parsed.resolved) return child;
    final gatedView = switch (parsed.stateOf(featureKey)) {
      FeatureState.planLocked => FeatureLockView(
          featureKey: featureKey,
          unlockPlan: parsed.unlockPlans[featureKey],
        ),
      FeatureState.hidden => const NotFoundView(),
      FeatureState.working => null,
    };
    if (gatedView == null) return child;
    if (!standalone || gatedView is NotFoundView) return gatedView;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(featureLabel(l10n, featureKey))),
      body: SafeArea(child: gatedView),
    );
  }
}

/// صفحة قفل الفيتشر — مرآة `FeatureLockPage.tsx`: شارة الباقة، القفل،
/// اسم الفيتشر، شرح الترقية، زر الرجوع للرئيسية، وسطر التواصل.
class FeatureLockView extends StatelessWidget {
  const FeatureLockView({
    required this.featureKey,
    this.unlockPlan,
    super.key,
  });

  final String featureKey;
  final String? unlockPlan;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final plan = unlockPlan;
    final body = plan == null
        ? l10n.feat_planFeatures_lockedBody
        : l10n.feat_planFeatures_lockedBodyPlan(featurePlanLabel(l10n, plan));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
      child: Column(
        children: [
          FeaturePlanBadge(plan: plan),
          const SizedBox(height: 24),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.soft,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.lock_outline, size: 28, color: colors.primary),
          ),
          const SizedBox(height: 12),
          Text(
            featureLabel(l10n, featureKey),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.6, color: colors.muted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => context.go('/home'),
            child: Text(l10n.feat_common_notFoundHome),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.feat_settings_usageBarrierContact,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

/// شارة «باقة أعلى / اسم الباقة» — مرآة `PlanBadge`.
class FeaturePlanBadge extends StatelessWidget {
  const FeaturePlanBadge({this.plan, super.key});

  final String? plan;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final text = plan == null
        ? l10n.feat_planFeatures_badgeHigherPlan
        : featurePlanLabel(l10n, plan!);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.workspace_premium_outlined,
            size: 16,
            color: colors.warnText,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.warnText,
            ),
          ),
        ],
      ),
    );
  }
}

/// اسم عرض الباقة — مرآة `unlockPlanLabel` في الويب.
String featurePlanLabel(AppLocalizations l10n, String slug) => switch (slug) {
      'basic' => l10n.feat_platformAdmin_planBasic,
      'pro' => l10n.feat_platformAdmin_planPro,
      'pilot' => l10n.feat_platformAdmin_planPilot,
      'trial' => l10n.feat_platformAdmin_planTrial,
      'free' => l10n.feat_platformAdmin_planFree,
      'center' => l10n.feat_platformAdmin_planCenter,
      _ => l10n.feat_platformAdmin_noPlan,
    };

/// اسم عرض الفيتشر — من مفاتيح التسميات المعاد استخدامها في الويب.
String featureLabel(AppLocalizations l10n, String key) => switch (key) {
      'home' => l10n.shell_nav_home,
      'attendance' => l10n.shell_title_att,
      'students' => l10n.shell_nav_students,
      'groups' => l10n.settings_more_groups,
      'schedule' => l10n.settings_more_schedule,
      'homework' => l10n.settings_more_homework,
      'grades' => l10n.settings_more_grades,
      'invoices' => l10n.shell_nav_invoices,
      'money' => l10n.settings_more_money,
      'analytics' => l10n.settings_more_analytics,
      'at_risk' => l10n.shell_title_atrisk,
      'activity_log' => l10n.settings_more_activity,
      'ai_assistant' => l10n.assistant_title,
      'portal_links' => l10n.settings_more_portal,
      'notifications' => l10n.shell_title_notifications,
      'announcements' => l10n.settings_more_announcements,
      'personal_page' => l10n.profile_card_title,
      'booking_page' => l10n.settings_section_enrol,
      'export' => l10n.export_screenTitle,
      'backup' => l10n.settings_backup,
      'feedback' => l10n.settings_more_feedback,
      'support' => l10n.settings_more_support,
      'team_accounts' => l10n.settings_section_team,
      'multi_centre' => l10n.settings_section_centres,
      'whatsapp_settings' => l10n.settings_wa_title,
      _ => key,
    };
