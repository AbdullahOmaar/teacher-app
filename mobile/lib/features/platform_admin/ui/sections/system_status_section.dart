import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/app_build_info.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم حالة النظام — مرآة `SystemStatusSection.tsx` في الويب:
/// الروابط الرسمية (نسخ للحافظة) + النسخة المنشورة (سطر الإصدار
/// من بيانات البناء) + الفحوص الحية + آخر نسخة. الفشل حالة
/// معروضة أبدًا — لا خطأ خام (الفحصان لا يرميان في طبقة البيانات).
class AdminSystemStatusSection extends ConsumerStatefulWidget {
  const AdminSystemStatusSection({super.key});

  @override
  ConsumerState<AdminSystemStatusSection> createState() =>
      _AdminSystemStatusSectionState();
}

class _AdminSystemStatusSectionState
    extends ConsumerState<AdminSystemStatusSection> {
  String? _copiedKey;
  bool _copyFailed = false;
  Timer? _copyTimer;

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy(String key, String url) async {
    final l10n = AppLocalizations.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      setState(() {
        _copiedKey = key;
        _copyFailed = false;
      });
      _copyTimer?.cancel();
      _copyTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _copiedKey = null);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _copyFailed = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.platform_admin_system_copy_failed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final panel = ref.watch(platformAdminViewModelProvider);
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    final links = ref.watch(platformAdminRepositoryProvider).systemLinks();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.platform_admin_system_status_title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.platform_admin_system_links_title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              _LinkRow(
                label: l10n.platform_admin_system_production_link,
                url: links.production,
                unpublishedText:
                    l10n.platform_admin_system_production_unpublished,
                copied: _copiedKey == 'production',
                onCopy: links.production == null
                    ? null
                    : () => _copy('production', links.production!),
              ),
              _LinkRow(
                label: l10n.platform_admin_system_demo_link,
                url: links.demo,
                unpublishedText:
                    l10n.platform_admin_system_production_unpublished,
                copied: _copiedKey == 'demo',
                onCopy: links.demo == null
                    ? null
                    : () => _copy('demo', links.demo!),
              ),
              _LinkRow(
                label: l10n.platform_admin_system_booking_link,
                url: links.booking,
                unpublishedText:
                    l10n.platform_admin_system_production_unpublished,
                copied: _copiedKey == 'booking',
                onCopy: links.booking == null
                    ? null
                    : () => _copy('booking', links.booking!),
              ),
              if (_copyFailed) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.platform_admin_system_copy_failed,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              Text(
                l10n.platform_admin_system_version_title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(AppBuildInfo.releaseLine),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.platform_admin_system_health_title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  AppButton(
                    label: l10n.platform_admin_system_recheck,
                    variant: AppButtonVariant.soft,
                    icon: Icons.refresh,
                    onPressed: vm.runHealthChecks,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _HealthRow(
                label: l10n.platform_admin_system_app_responds,
                result: panel.appHealth,
                showLatency: true,
              ),
              _HealthRow(
                label: l10n.platform_admin_system_db_responds,
                result: panel.dbHealth,
                showLatency: false,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.platform_admin_system_backup_title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (panel.backupLoading)
                Text(l10n.platform_admin_system_health_checking)
              else if (panel.backupFailed)
                Text(l10n.platform_admin_system_backup_read_error)
              else if (panel.backupAt != null)
                Text(
                  '${l10n.platform_admin_system_backup_last_label}: '
                  '${formatAdminDateTime(panel.backupAt)}',
                )
              else ...[
                Text(
                  l10n.platform_admin_system_backup_dormant,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.platform_admin_system_backup_dormant_hint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.label,
    required this.url,
    required this.unpublishedText,
    required this.copied,
    required this.onCopy,
  });

  final String label;
  final String? url;
  final String unpublishedText;
  final bool copied;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: theme.textTheme.titleSmall),
              ),
              if (onCopy != null)
                AppButton(
                  label: copied
                      ? l10n.platform_admin_system_copied
                      : l10n.platform_admin_system_copy_link,
                  variant: AppButtonVariant.ghost,
                  icon: copied ? Icons.check : Icons.copy_outlined,
                  onPressed: onCopy,
                ),
            ],
          ),
          if (url != null)
            Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  url!,
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.start,
                ),
              ),
            )
          else
            Text(unpublishedText, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _HealthRow extends StatelessWidget {
  const _HealthRow({
    required this.label,
    required this.result,
    required this.showLatency,
  });

  final String label;
  final HealthProbeResult? result;
  final bool showLatency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final (icon, color, text) = switch (result) {
      null => (
          Icons.hourglass_empty,
          colors.muted,
          l10n.platform_admin_system_health_checking,
        ),
      HealthProbeResult(ok: true) => (
          Icons.check_circle_outline,
          colors.okText,
          l10n.platform_admin_system_health_ok,
        ),
      _ => (
          Icons.error_outline,
          colors.badText,
          l10n.platform_admin_system_health_down,
        ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text(text, style: theme.textTheme.bodySmall),
          if (showLatency &&
              result != null &&
              result!.ok &&
              result!.latencyMs != null) ...[
            const SizedBox(width: 8),
            Text(
              l10n.platform_admin_system_health_latency(result!.latencyMs!),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
