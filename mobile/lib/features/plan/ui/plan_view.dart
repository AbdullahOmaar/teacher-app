import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';
import 'package:mister/features/plan/domain/page_features.dart';
import 'package:mister/features/plan/ui/plan_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تنسيق عدد صحيح بتجميع إنجليزي وأرقام لاتينية (مرآة الويب:
/// `toLocaleString('en-US')` في `lib/format.ts` + قاعدة البيت
/// في `core/ui/format.dart` — `ar-EG-u-nu-latn`). دالة نقية
/// بلا اعتماد على بيانات locale (تتفادى فشل `DateFormat('ar')`
/// في اختبارات الوحدة — درس #142).
String formatPlanNumber(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return negative ? '-$buffer' : buffer.toString();
}

/// شاشة الباقة — مرآة `PlanPage` في الويب: بطاقة الاشتراك
/// (`SubscriptionCard`) ثم بطاقة الصفحة الشخصية
/// (`ProfileSettingsCard`). قراءة فقط: الترقية عبر الدعم،
/// بلا دفع داخل التطبيق (v1).
class PlanView extends ConsumerWidget {
  const PlanView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(planViewModelProvider);
    final vm = ref.read(planViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_section_plan)),
      body: switch (state) {
        UiLoading<PlanData>() || UiInitial<PlanData>() =>
          const LoadingState(),
        UiError<PlanData>(:final error) => error.kind == AppErrorKind.noTeacher
            ? const Center(child: NoTeacherProfile())
            : Center(
                child: ErrorState(
                  message: localizeAppError(l10n, error),
                  onRetry: vm.load,
                ),
              ),
        UiData<PlanData>(:final value) => _PlanBody(data: value),
      },
    );
  }
}

class _PlanBody extends StatelessWidget {
  const _PlanBody({required this.data});

  final PlanData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!data.isOwner) {
      // مرآة `ownerOnly` في `CardPages` — زوج الويب
      // `settings.subOwnerOnlyTitle/Body` حرفيًا (مفاتيح
      // `settings_plan_owner_only_*`)؛ مفاتيح الملف الشخصي
      // `profile_owner_only_*` مرجع غلط هنا (QA #186 حاجب 2).
      return Center(
        child: EmptyState(
          icon: Icons.lock_outline,
          title: l10n.settings_plan_owner_only_title,
          hint: l10n.settings_plan_owner_only_body,
        ),
      );
    }
    final subscription = data.subscription;
    // غياب الاشتراك يخفي بطاقة الاشتراك بأدب (مرآة الويب:
    // `if (!sub) return null` — لا باقة افتراضية مخترعة ولا
    // حالة «لا باقة»)؛ بطاقة الصفحة الشخصية مستقلة عنها.
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        if (subscription != null) ...[
          _SubscriptionCard(data: data, subscription: subscription),
          const SizedBox(height: 16),
        ],
        if (_profileCardVisible(data)) _ProfileCard(data: data),
      ],
    );
  }
}

/// بطاقة الصفحة الشخصية تظهر للمالك فقط وعند وصول حمولة
/// الاستحقاقات، وتختفي كليًا إن كانت الفيتشر `hidden`
/// (مرآة `ProfileSettingsCard`).
bool _profileCardVisible(PlanData data) {
  final entitlements = data.entitlements;
  if (entitlements == null) return false;
  return personalPageState(
        statesAvailable: entitlements.statesAvailable,
        states: entitlements.states,
        personalPageFeature: entitlements.personalPage,
      ) !=
      'hidden';
}

/// بطاقة الاشتراك — مرآة `SubscriptionCard.tsx` حرفيًا: ترويسة
/// (تاج + اسم الباقة + حالة + شارة طيار)، مقدمة، سطر تجربة
/// بأيام متبقية، سطر تفعيل خاص، استخدام مقابل حدود بأشرطة
/// تقدّم، تنبيه الوصول للحد، قسم «مزايا باقتك» (0100)، ثم
/// طريق الترقية عبر الدعم (يُخفى لأعلى باقة `center`).
class _SubscriptionCard extends ConsumerWidget {
  const _SubscriptionCard({required this.data, required this.subscription});

  final PlanData data;
  final Subscription subscription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final limits = data.limits;
    final usage = data.usage;
    final statusLabel = switch (subscription.status) {
      'active' => l10n.settings_plan_status_active,
      'past_due' => l10n.settings_plan_status_past_due,
      'cancelled' => l10n.settings_plan_status_cancelled,
      _ => l10n.settings_plan_status_trial,
    };
    final trialEndsAt = subscription.trialEndsAt;
    // أيام التجربة المتبقية — مرآة الويب: ceil للفرق بالأيام،
    // وتُعرض فقط إن لم تنقضِ (trialDaysLeft >= 0).
    final trialDaysLeft = trialEndsAt == null
        ? null
        : (trialEndsAt.difference(ref.read(nowProvider)()).inMilliseconds /
                Duration.millisecondsPerDay)
            .ceil();
    final rows = <({String label, int? limit, UsageEntry? entry, String? unit})>[
      (
        label: l10n.settings_plan_limit_students,
        limit: limits.maxStudents,
        entry: usage?.students,
        unit: null,
      ),
      (
        label: l10n.settings_plan_limit_messages,
        limit: limits.maxMessagesMonth,
        entry: usage?.messagesMonth,
        unit: null,
      ),
      (
        label: l10n.settings_plan_limit_storage,
        limit: limits.maxStorageMb,
        entry: usage?.storageMb,
        unit: l10n.settings_plan_unit_mb,
      ),
      (
        label: l10n.settings_plan_limit_team,
        limit: limits.maxTeamMembers,
        entry: usage?.teamMembers,
        unit: null,
      ),
      (
        label: l10n.settings_plan_limit_ai,
        limit: limits.maxAiMessagesMonth,
        entry: usage?.aiMessagesMonth,
        unit: null,
      ),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.workspace_premium, size: 22, color: colors.primary),
              Text(
                subscription.planName,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              AppBadge(label: statusLabel, tone: AppBadgeTone.primary),
              if (subscription.isPilot)
                AppBadge(
                  label: l10n.settings_plan_pilot_badge,
                  tone: AppBadgeTone.primary,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.settings_plan_card_intro,
            style: TextStyle(color: colors.muted, fontSize: 13.5),
          ),
          if (trialEndsAt != null) ...[
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                children: [
                  TextSpan(
                    text:
                        '${l10n.settings_plan_trial_ends}: ${formatFullDate(l10n, trialEndsAt)}',
                  ),
                  if (trialDaysLeft != null && trialDaysLeft >= 0)
                    TextSpan(
                      text:
                          ' (${l10n.settings_plan_trial_days_left(trialDaysLeft)})',
                      style: TextStyle(
                        color: colors.muted,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (data.hasOverride) ...[
            const SizedBox(height: 12),
            Text(
              l10n.settings_plan_override_note,
              style: TextStyle(
                color: colors.primary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            l10n.settings_plan_usage_title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final row in rows)
            _UsageRow(
              label: row.label,
              limit: row.limit,
              entry: row.entry,
              unit: row.unit,
            ),
          if (data.anyAtLimit) ...[
            const SizedBox(height: 12),
            Text(
              l10n.settings_plan_usage_reached,
              style: TextStyle(
                color: colors.warnText,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (data.entitlements?.statesAvailable ?? false) ...[
            const SizedBox(height: 16),
            _FeaturesSection(data: data),
          ],
          if (subscription.planSlug != 'center') ...[
            const SizedBox(height: 20),
            Divider(color: colors.border, height: 1),
            const SizedBox(height: 16),
            Text(
              l10n.settings_plan_upgrade_title,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.settings_plan_upgrade_body,
              style: TextStyle(color: colors.muted, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.settings_plan_upgrade_cta,
                onPressed: () => context.go('/support'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// صف استخدام واحد — «المستخدم / الحد» عند توفر الملخص (وغير
/// المحدود يعرض المستخدَم: «12 / غير محدود») وإلا الحد وحده؛
/// وشريط تقدّم عند وجود استخدام وحدّ موجب (تحذيري عند الحد).
class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.label,
    required this.limit,
    required this.entry,
    required this.unit,
  });

  final String label;
  final int? limit;
  final UsageEntry? entry;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final entry = this.entry;
    final pct = entry != null && entry.limit != null && entry.limit! > 0
        ? math.min(100, (entry.used / entry.limit! * 100).round())
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: colors.muted, fontSize: 13),
                ),
              ),
              Text(
                _value(l10n),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (pct != null) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: pct / 100,
                minHeight: 6,
                backgroundColor: colors.soft,
                valueColor: AlwaysStoppedAnimation<Color>(
                  entry!.atLimit ? colors.warn : colors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _value(AppLocalizations l10n) {
    final suffix = unit == null ? '' : ' $unit';
    final entry = this.entry;
    if (entry == null) {
      if (limit == null) return l10n.settings_plan_unlimited;
      return '${formatPlanNumber(limit!)}$suffix';
    }
    final used = formatPlanNumber(entry.used);
    if (entry.limit == null) {
      return '$used / ${l10n.settings_plan_unlimited}';
    }
    return '$used / ${formatPlanNumber(entry.limit!)}$suffix';
  }
}

/// قسم «مزايا باقتك» (0100) — الشغالة بعلامة صح، والمقفولة
/// بقفل وشارة الباقة التي تفتحها؛ المخفية لا تُذكر أصلًا.
class _FeaturesSection extends StatelessWidget {
  const _FeaturesSection({required this.data});

  final PlanData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final entitlements = data.entitlements!;
    final visible = [
      for (final key in pageFeatureKeys)
        if (featureStateOf(entitlements.states, key) != 'hidden') key,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.plan_features_card_title,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.plan_features_card_intro,
          style: TextStyle(color: colors.muted, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        for (final key in visible)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                if (featureStateOf(entitlements.states, key) == 'working')
                  Icon(Icons.check, size: 16, color: colors.primary)
                else
                  Icon(Icons.lock_outline, size: 16, color: colors.warnText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _featureLabel(l10n, key),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                if (featureStateOf(entitlements.states, key) ==
                    'plan_locked')
                  _PlanBadge(plan: entitlements.unlockPlans[key]),
              ],
            ),
          ),
      ],
    );
  }
}

/// تسميات الفيتشرز — نفس مفاتيح قاموس الويب في سجلّه
/// (`FEATURE_DEFS`) بمقابلاتها القائمة في ARB.
String _featureLabel(AppLocalizations l10n, String key) => switch (key) {
      'home' => l10n.shell_nav_home,
      'attendance' => l10n.platform_admin_page_feature_attendance,
      'students' => l10n.shell_nav_students,
      'groups' => l10n.settings_more_groups,
      'schedule' => l10n.settings_more_schedule,
      'homework' => l10n.settings_more_homework,
      'grades' => l10n.settings_more_grades,
      'invoices' => l10n.shell_title_invoices,
      'money' => l10n.settings_more_money,
      'analytics' => l10n.settings_more_analytics,
      'at_risk' => l10n.plan_features_label_at_risk,
      'activity_log' => l10n.settings_more_activity,
      'ai_assistant' => l10n.assistant_title,
      'portal_links' => l10n.settings_more_portal,
      'notifications' => l10n.shell_title_notifications,
      'announcements' => l10n.support_announcements_title,
      'personal_page' => l10n.profile_card_title,
      'booking_page' => l10n.settings_section_enrol,
      'export' => l10n.settings_more_export,
      'backup' => l10n.settings_backup,
      'feedback' => l10n.feedback_page_title,
      'support' => l10n.support_tickets_title,
      'team_accounts' => l10n.settings_section_team,
      'multi_centre' => l10n.settings_section_centres,
      'whatsapp_settings' => l10n.settings_wa_title,
      _ => key,
    };

/// شارة قفل الباقة — مرآة `PlanBadge` في الويب: تاج + اسم
/// الباقة التي تفتح الفيتشر، وإلا «باقة أعلى» العامة.
class _PlanBadge extends StatelessWidget {
  const _PlanBadge({required this.plan});

  final String? plan;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final label = switch (plan) {
      'basic' => l10n.platform_admin_plan_basic,
      'pro' => l10n.platform_admin_plan_pro,
      'pilot' => l10n.platform_admin_plan_pilot,
      'trial' => l10n.platform_admin_plan_trial,
      'free' => l10n.platform_admin_plan_free,
      'center' => l10n.platform_admin_plan_center,
      null => l10n.plan_features_badge_higher,
      _ => l10n.platform_admin_no_plan,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.workspace_premium, size: 13, color: colors.warnText),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.5,
              color: colors.warnText,
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة دخول الصفحة الشخصية العامة — مرآة
/// `ProfileSettingsCard`: شارة «برو» وتلميح قفل لمن لا
/// استحقاق له، وزر ينقل لشاشات الإدارة.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.data});

  final PlanData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final entitlements = data.entitlements!;
    final entitled = personalPageState(
          statesAvailable: entitlements.statesAvailable,
          states: entitlements.states,
          personalPageFeature: entitlements.personalPage,
        ) ==
        'working';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.soft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.dashboard_customize_outlined,
                  size: 20,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.profile_card_title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (!entitled)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.warnSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.workspace_premium,
                                  size: 13,
                                  color: colors.warnText,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  l10n.profile_pro_badge,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    height: 1.5,
                                    color: colors.warnText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entitled
                          ? l10n.profile_card_hint
                          : l10n.profile_card_locked_hint,
                      style: TextStyle(color: colors.muted, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.profile_manage_title,
            variant: AppButtonVariant.soft,
            full: true,
            icon: Icons.arrow_back,
            onPressed: () => context.go('/profile-page'),
          ),
        ],
      ),
    );
  }
}
