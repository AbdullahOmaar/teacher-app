import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_dashboard.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/activate_teacher_control.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم النظرة العامة — مرآة `OverviewSection` في الويب (حالاته
/// الخاصة: خطأه بمفتاح `loadError` لا خطأ القسم العام).
class AdminOverviewSection extends ConsumerWidget {
  const AdminOverviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(platformAdminViewModelProvider).overview;
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_overview_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          switch (state.section) {
            PanelSectionState.loading => const SkeletonCards(count: 1),
            PanelSectionState.error => ErrorState(
                message: l10n.platform_admin_load_error,
                onRetry: () => vm.load(force: true),
              ),
            _ => _OverviewStats(overview: state.value!),
          },
        ],
      ),
    );
  }
}

class _OverviewStats extends StatelessWidget {
  const _OverviewStats({required this.overview});

  final PlatformOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AdminStatCard(
            value: '${overview.teachersTotal}',
            label: l10n.platform_admin_teachers_total,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AdminStatCard(
            value: '${overview.teachersActivated}',
            label: l10n.platform_admin_teachers_activated,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AdminStatCard(
            value: '${overview.studentsTotal}',
            label: l10n.platform_admin_students_total,
          ),
        ),
      ],
    );
  }
}

/// قسم لوحة القيادة (0090) — مرآة `dashboard.ts` في طبقة بيانات
/// الويب (الويب لا يعرضه بعد؛ الموبايل يعرضه بقرار نطاق F3-T7):
/// عدّادات شهرية باتجاه MoM + منحنى نمو + تفعيلات معلّقة + أحدث
/// المسجلين. غياب 0090 ⇒ «قريبًا» (null من الريبو).
class AdminDashboardSection extends ConsumerWidget {
  const AdminDashboardSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final panel = ref.watch(platformAdminViewModelProvider);
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    final dashboard = panel.dashboard;
    return AdminPanelSection(
      title: l10n.platform_admin_nav_dashboard,
      state: dashboard.section,
      onRetry: () => vm.load(force: true),
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _KpiGrid(dashboard: dashboard.value!),
          const SizedBox(height: 16),
          _GrowthBlock(growth: dashboard.value!.growth),
          const SizedBox(height: 16),
          _PendingBlock(workspaces: panel.workspaces),
          const SizedBox(height: 16),
          _LatestBlock(workspaces: panel.workspaces),
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.dashboard});

  final PlatformDashboard dashboard;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AdminStatCard(
                value: '${dashboard.teachersTotal}',
                label: l10n.platform_admin_teachers_total,
                footer: _MomLine(
                  change: momChange(
                    dashboard.teachersNewThisMonth,
                    dashboard.teachersNewLastMonth,
                  ),
                  newThisMonth: dashboard.teachersNewThisMonth,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AdminStatCard(
                value: '${dashboard.studentsTotal}',
                label: l10n.platform_admin_students_total,
                footer: _MomLine(
                  change: momChange(
                    dashboard.studentsNewThisMonth,
                    dashboard.studentsNewLastMonth,
                  ),
                  newThisMonth: dashboard.studentsNewThisMonth,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AdminStatCard(
                value: '${dashboard.subscriptionsActive}',
                label: l10n.platform_admin_kpi_active_subscriptions,
                footer: _MomLine(
                  change: momChange(
                    dashboard.subscriptionsNewThisMonth,
                    dashboard.subscriptionsNewLastMonth,
                  ),
                  newThisMonth: dashboard.subscriptionsNewThisMonth,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AdminStatCard(
                // الإيراد null قسرًا في العقد — لا رقم مخترع أبدًا.
                value: l10n.platform_admin_revenue_unknown,
                label: l10n.platform_admin_kpi_monthly_revenue,
                footer: Text(
                  l10n.platform_admin_revenue_note,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// سطر اتجاه الشهر — «{n} جديد هذا الشهر» + نسبة التغير أو
/// حالاتها المصممة (ثبات/بداية نمو بلا نسبة).
class _MomLine extends StatelessWidget {
  const _MomLine({required this.change, required this.newThisMonth});

  final MomChange change;
  final int newThisMonth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (icon, text) = switch (change.direction) {
      MomChangeDirection.flat => (
          Icons.remove,
          l10n.platform_admin_mom_flat,
        ),
      MomChangeDirection.up => (
          Icons.trending_up,
          change.pct == null
              ? l10n.platform_admin_mom_new
              : '+${change.pct}% ${l10n.platform_admin_mom_vs}',
        ),
      MomChangeDirection.down => (
          Icons.trending_down,
          '-${change.pct}% ${l10n.platform_admin_mom_vs}',
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$newThisMonth ${l10n.platform_admin_mom_new_this_month}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Icon(icon, size: 14),
            const SizedBox(width: 4),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        ),
      ],
    );
  }
}

/// منحنى النمو — رسم من نقاط `growthPolyline` النقية في طبقة
/// البيانات (خط التراكمي + مساحة تحته) — بلا مكتبة رسوم.
class _GrowthBlock extends StatelessWidget {
  const _GrowthBlock({required this.growth});

  final List<GrowthDay> growth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_growth_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (growth.isEmpty)
          Text(
            l10n.platform_admin_growth_empty,
            style: theme.textTheme.bodySmall,
          )
        else ...[
          SizedBox(
            height: 96,
            child: CustomPaint(
              painter: _GrowthPainter(
                growth: growth,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.platform_admin_growth_total_now(growth.last.cumulative),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _GrowthPainter extends CustomPainter {
  const _GrowthPainter({required this.growth, required this.color});

  final List<GrowthDay> growth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final polyline = growthPolyline(growth, size.width, size.height, 6);
    final points = [
      for (final pair in polyline.line.split(' '))
        if (pair.contains(','))
          Offset(
            double.parse(pair.split(',')[0]),
            double.parse(pair.split(',')[1]),
          ),
    ];
    if (points.isEmpty) return;
    final areaPath = Path()
      ..moveTo(points.first.dx, size.height - 6)
      ..lineTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      areaPath.lineTo(point.dx, point.dy);
    }
    areaPath
      ..lineTo(points.last.dx, size.height - 6)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()..color = color.withValues(alpha: 0.15),
    );
    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_GrowthPainter oldDelegate) =>
      oldDelegate.growth != growth || oldDelegate.color != color;
}

/// طلبات التفعيل المعلّقة (الأقدم أولًا — الدالة النقية) — كل
/// صف: الاسم والإيميل والباقة وتاريخ التسجيل وكنترول تفعيل
/// مضمّن بباقة وسبب (مرآة لوحة الويب حرفيًا).
class _PendingBlock extends ConsumerWidget {
  const _PendingBlock({required this.workspaces});

  final SectionState<List<PlatformWorkspace>> workspaces;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_pending_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (!workspaces.isReady)
          const SkeletonRows(count: 2)
        else
          _rows(context, ref, pendingActivations(workspaces.value!)),
      ],
    );
  }

  Widget _rows(
    BuildContext context,
    WidgetRef ref,
    List<PlatformWorkspace> pending,
  ) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (pending.isEmpty) {
      return Text(
        l10n.platform_admin_pending_empty,
        style: theme.textTheme.bodySmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final workspace in pending) ...[
          Text(
            workspace.displayName,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(workspace.ownerEmail, style: theme.textTheme.bodySmall),
          Text(
            '${l10n.platform_admin_col_plan}: '
            '${planLabel(l10n, workspace.planSlug)} · '
            '${l10n.platform_admin_registered_on} '
            '${formatAdminDate(workspace.createdAt)}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          ActivateTeacherControl(
            onActivate: (choice, reason) => ref
                .read(platformAdminViewModelProvider.notifier)
                .activateTeacher(workspace.teacherId, choice, reason),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// أحدث المسجلين (٥ — الدالة النقية).
class _LatestBlock extends StatelessWidget {
  const _LatestBlock({required this.workspaces});

  final SectionState<List<PlatformWorkspace>> workspaces;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_latest_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (!workspaces.isReady)
          const SkeletonRows(count: 2)
        else if (workspaces.value!.isEmpty)
          Text(
            l10n.platform_admin_latest_empty,
            style: theme.textTheme.bodySmall,
          )
        else
          for (final workspace in latestRegistrants(workspaces.value!, 5))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          workspace.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      AppBadge(
                        label: workspace.accountActivated
                            ? l10n.platform_admin_status_activated
                            : l10n.platform_admin_status_deactivated,
                        tone: workspace.accountActivated
                            ? AppBadgeTone.ok
                            : AppBadgeTone.warn,
                      ),
                    ],
                  ),
                  Text(
                    workspace.ownerEmail,
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    '${l10n.platform_admin_col_plan}: '
                    '${planLabel(l10n, workspace.planSlug)} · '
                    '${l10n.platform_admin_registered_on} '
                    '${formatAdminDate(workspace.createdAt)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// قسم المؤشرات — مرآة `IndicatorsSection` في الويب.
class AdminIndicatorsSection extends ConsumerWidget {
  const AdminIndicatorsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(platformAdminViewModelProvider).indicators;
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_indicators_title,
      state: state.section,
      onRetry: () => vm.load(force: true),
      childBuilder: (context) => _IndicatorsBody(indicators: state.value!),
    );
  }
}

class _IndicatorsBody extends StatelessWidget {
  const _IndicatorsBody({required this.indicators});

  final PlatformIndicators indicators;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AdminStatCard(
                value: '${indicators.teachersNew7d}',
                label: l10n.platform_admin_teachers_new7d,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AdminStatCard(
                value: '${indicators.teachersNew30d}',
                label: l10n.platform_admin_teachers_new30d,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AdminStatCard(
                // الإيراد المتوقع null قسرًا في العقد.
                value: l10n.platform_admin_revenue_unknown,
                label: l10n.platform_admin_expected_revenue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          l10n.platform_admin_revenue_note,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        Text(
          l10n.platform_admin_subscriptions_by_plan,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final slug in PlanSlug.values)
              AppBadge(
                label: '${planLabel(l10n, slug.wire)}: '
                    '${indicators.subscriptionsByPlan[slug] ?? 0}',
              ),
          ],
        ),
      ],
    );
  }
}
