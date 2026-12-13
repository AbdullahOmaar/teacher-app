import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/entitlements/domain/feature_registry.dart';
import 'package:mister/features/entitlements/ui/feature_gate.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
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

/// شاشة الباقة — مرآة `SubscriptionCard` + `PlanPage` في الويب
/// (§9-10 v3.4 — F3-T12). قراءة فقط: لا دفع داخل التطبيق في v1
/// (بوابة الدفع دراسة عند المالك — 3A-422)؛ طريق الترقية الوحيد
/// إدارة المنصة عبر الدعم، كما الويب حرفيًا.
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
        UiLoading<PlanData>() || UiInitial<PlanData>() => const LoadingState(),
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
    if (subscription == null) {
      return Center(
        child: EmptyState(
          icon: Icons.workspace_premium_outlined,
          title: l10n.settings_plan_no_plan,
        ),
      );
    }
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [_SubscriptionCard(data: data, subscription: subscription)],
    );
  }
}

/// بطاقة الاشتراك، مع المزايا المحسومة من حمولة الاستحقاقات نفسها.
class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.data, required this.subscription});

  final PlanData data;
  final Subscription subscription;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final limits = data.limits;
    final usage = data.usage;
    final entitlements = data.entitlements;
    final colors = context.appColors;
    final statusLabel = switch (subscription.status) {
      'active' => l10n.settings_plan_status_active,
      'past_due' => l10n.settings_plan_status_past_due,
      'cancelled' => l10n.settings_plan_status_cancelled,
      _ => l10n.settings_plan_status_trial,
    };
    final statusTone = switch (subscription.status) {
      'active' => AppBadgeTone.ok,
      'trial' => AppBadgeTone.primary,
      'past_due' => AppBadgeTone.warn,
      'cancelled' => AppBadgeTone.bad,
      _ => AppBadgeTone.neutral,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.settings_plan_card_title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppBadge(label: statusLabel, tone: statusTone),
              if (subscription.isPilot) ...[
                const SizedBox(width: 6),
                AppBadge(
                  label: l10n.settings_plan_pilot_badge,
                  tone: AppBadgeTone.primary,
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subscription.planName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(l10n.settings_plan_card_intro),
          const SizedBox(height: 16),
          _LimitRow(
            label: l10n.settings_plan_limit_students,
            value: _limitValue(
              l10n,
              limit: limits.maxStudents,
              used: usage?.students.used,
            ),
          ),
          _LimitRow(
            label: l10n.settings_plan_limit_messages,
            value: _limitValue(
              l10n,
              limit: limits.maxMessagesMonth,
              used: usage?.messagesMonth.used,
            ),
          ),
          _LimitRow(
            label: l10n.settings_plan_limit_storage,
            value: _limitValue(
              l10n,
              limit: limits.maxStorageMb,
              used: usage?.storageMb.used,
              unit: l10n.settings_plan_unit_mb,
            ),
          ),
          _LimitRow(
            label: l10n.settings_plan_limit_team,
            value: _limitValue(
              l10n,
              limit: limits.maxTeamMembers,
              used: usage?.teamMembers.used,
            ),
          ),
          _LimitRow(
            label: l10n.settings_plan_limit_ai,
            value: _limitValue(
              l10n,
              limit: limits.maxAiMessagesMonth,
              used: usage?.aiMessagesMonth.used,
            ),
          ),
          if (subscription.status == 'trial' &&
              subscription.trialEndsAt != null) ...[
            const SizedBox(height: 12),
            _LimitRow(
              label: l10n.settings_plan_trial_ends,
              value: formatFullDate(l10n, subscription.trialEndsAt!),
            ),
          ],
          if (data.hasOverride) ...[
            const SizedBox(height: 12),
            _NoteRow(
              icon: Icons.verified_outlined,
              text: l10n.settings_plan_override_note,
              tone: AppBadgeTone.primary,
            ),
          ],
          if (data.anyAtLimit) ...[
            const SizedBox(height: 12),
            _NoteRow(
              icon: Icons.warning_amber_outlined,
              text: l10n.settings_plan_usage_reached,
              tone: AppBadgeTone.warn,
            ),
          ],
          if (entitlements != null && entitlements.statesAvailable) ...[
            const SizedBox(height: 16),
            Text(
              l10n.feat_planFeatures_cardFeaturesTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.feat_planFeatures_cardFeaturesIntro,
              style: TextStyle(fontSize: 13.5, color: colors.muted),
            ),
            const SizedBox(height: 8),
            for (final feature in featureRegistry)
              if (entitlements.states[feature.key] != 'hidden')
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(
                        entitlements.states[feature.key] == 'plan_locked'
                            ? Icons.lock_outline
                            : Icons.check,
                        size: 16,
                        color: entitlements.states[feature.key] == 'plan_locked'
                            ? colors.warnText
                            : colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(featureLabel(l10n, feature.key))),
                      if (entitlements.states[feature.key] == 'plan_locked')
                        FeaturePlanBadge(
                          plan: entitlements.unlockPlans[feature.key],
                        ),
                    ],
                  ),
                ),
          ],
          // طريق الترقية مرآة الويب حرفيًا: التفعيل عند إدارة
          // المنصة عبر الدعم (لا دفع داخل التطبيق في v1)؛
          // أعلى باقة بلا قسم ترقية.
          if (subscription.planSlug != 'center') ...[
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),
            Text(
              l10n.settings_plan_upgrade_title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.settings_plan_upgrade_body,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.settings_plan_upgrade_cta,
                onPressed: () => context.push('/support'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// قيمة صف حد — مرآة الويب: مع ملخص «مستخدَم / حد»، وإلا الحد
  /// وحده؛ null ⇒ «غير محدود». التخزين يُلحق وحدة م.ب.
  String _limitValue(
    AppLocalizations l10n, {
    required int? limit,
    required int? used,
    String? unit,
  }) {
    final suffix = unit == null ? '' : ' $unit';
    if (limit == null) return l10n.settings_plan_unlimited;
    if (used == null) return '${formatPlanNumber(limit)}$suffix';
    return '${formatPlanNumber(used)} / ${formatPlanNumber(limit)}$suffix';
  }
}

class _LimitRow extends StatelessWidget {
  const _LimitRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.icon,
    required this.text,
    required this.tone,
  });

  final IconData icon;
  final String text;
  final AppBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fg = switch (tone) {
      AppBadgeTone.warn => colors.warnText,
      AppBadgeTone.primary => colors.primaryDark,
      AppBadgeTone.ok => colors.okText,
      AppBadgeTone.bad => colors.badText,
      AppBadgeTone.neutral => colors.muted,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: fg),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: fg))),
      ],
    );
  }
}
