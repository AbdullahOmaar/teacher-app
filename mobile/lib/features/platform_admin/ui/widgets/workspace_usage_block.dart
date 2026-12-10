import 'package:flutter/material.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_usage.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بلوك استخدام مساحة العمل — مرآة `UsageBlock` في الويب:
/// شهر العدّ، ولكل حد: مستهلَك/حد/متبقٍ وشريط تقدم، و«بلا حد»
/// عند غياب الحد، وشارة «بلغ الحد» عند بلوغه، وحالة فارغة مصممة
/// عند صفر استهلاك. غياب 0062 = «قريبًا» عبر غلاف القسم.
class WorkspaceUsageBlock extends StatelessWidget {
  const WorkspaceUsageBlock({
    required this.usage,
    required this.onRetry,
    super.key,
  });

  final SectionState<AdminUsageSummary> usage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AdminPanelSection(
      title: l10n.platform_admin_usage_title,
      state: usage.section,
      onRetry: onRetry,
      childBuilder: (_) => _UsageBody(summary: usage.value!),
    );
  }
}

class _UsageBody extends StatelessWidget {
  const _UsageBody({required this.summary});

  final AdminUsageSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = buildAdminUsageRows(summary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${l10n.platform_admin_usage_period_label}: ',
              style: theme.textTheme.bodySmall,
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                summary.periodMonth.isEmpty ? '—' : summary.periodMonth,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        if (isAdminUsageEmpty(summary)) ...[
          const SizedBox(height: 8),
          Text(
            l10n.platform_admin_usage_empty,
            style: theme.textTheme.bodySmall,
          ),
        ],
        for (final row in rows) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  limitKeyLabel(l10n, row.key),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              if (row.atLimit)
                AppBadge(
                  label: l10n.platform_admin_usage_at_limit,
                  tone: AppBadgeTone.bad,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            row.limit == null
                ? '${row.used} · ${l10n.platform_admin_limit_unlimited}'
                : '${row.used} / ${row.limit} · '
                      '${l10n.platform_admin_usage_remaining_label}: '
                      '${row.remaining}',
            style: theme.textTheme.bodySmall,
          ),
          if (row.percentUsed != null) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: row.percentUsed,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              color: row.atLimit
                  ? theme.colorScheme.error
                  : theme.colorScheme.primary,
            ),
          ],
        ],
      ],
    );
  }
}
