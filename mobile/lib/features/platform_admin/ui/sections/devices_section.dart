import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شريط جهاز جديد غير موثوق — مرآة `NewDeviceBanner` في الويب:
/// **بلا زر تجاهل إطلاقًا** (قرار العقد) — يختفي بالتوثيق أو
/// الإلغاء فقط. يعرض أول جهاز غير موثوق في القائمة.
class AdminNewDeviceBanner extends ConsumerStatefulWidget {
  const AdminNewDeviceBanner({super.key});

  @override
  ConsumerState<AdminNewDeviceBanner> createState() =>
      _AdminNewDeviceBannerState();
}

class _AdminNewDeviceBannerState
    extends ConsumerState<AdminNewDeviceBanner> {
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final panel = ref.watch(platformAdminViewModelProvider);
    final device = panel.untrustedDevice;
    if (device == null) return const SizedBox.shrink();
    final colors = context.appColors;
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.phonelink_ring_outlined, color: colors.warnText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.platform_admin_device_new_title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.platform_admin_device_new_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            deviceLabelText(l10n, device.label),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (_failed) ...[
            const SizedBox(height: 8),
            FormError(message: l10n.platform_admin_action_error),
          ],
          const SizedBox(height: 10),
          AppButton(
            label: l10n.platform_admin_device_trust,
            loading: panel.deviceBusy,
            onPressed: panel.deviceBusy
                ? null
                : () async {
                    final ok = await vm.trustDevice(device.id);
                    if (mounted) setState(() => _failed = !ok);
                  },
          ),
        ],
      ),
    );
  }
}

/// قسم الأجهزة — مرآة `DevicesSection` في الويب: التسمية
/// مترجمة من رمزيها الثابتين، والتوثيق مباشر، والإلغاء بخطوتين
/// (زر ثم تأكيد/إلغاء في نفس الصف).
class AdminDevicesSection extends ConsumerWidget {
  const AdminDevicesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(platformAdminViewModelProvider).devices;
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_devices_title,
      state: state.section,
      onRetry: () => vm.load(force: true),
      childBuilder: (context) => state.value!.isEmpty
          ? Text(
              l10n.platform_admin_devices_empty,
              style: Theme.of(context).textTheme.bodySmall,
            )
          : Column(
              children: [
                for (var i = 0; i < state.value!.length; i++) ...[
                  if (i > 0) const Divider(height: 20),
                  _DeviceRow(device: state.value![i]),
                ],
              ],
            ),
    );
  }
}

class _DeviceRow extends ConsumerStatefulWidget {
  const _DeviceRow({required this.device});

  final AdminDevice device;

  @override
  ConsumerState<_DeviceRow> createState() => _DeviceRowState();
}

class _DeviceRowState extends ConsumerState<_DeviceRow> {
  bool _confirmingRevoke = false;
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final panel = ref.watch(platformAdminViewModelProvider);
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    final device = widget.device;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                deviceLabelText(l10n, device.label),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            AppBadge(
              label: device.trusted
                  ? l10n.platform_admin_device_trusted
                  : l10n.platform_admin_device_untrusted,
              tone: device.trusted
                  ? AppBadgeTone.ok
                  : AppBadgeTone.warn,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${l10n.platform_admin_device_first_seen}: '
          '${formatAdminDateTime(device.firstSeenAt)} · '
          '${l10n.platform_admin_device_last_seen}: '
          '${formatAdminDateTime(device.lastSeenAt)}',
          style: theme.textTheme.bodySmall,
        ),
        if (_failed) ...[
          const SizedBox(height: 6),
          FormError(message: l10n.platform_admin_action_error),
        ],
        const SizedBox(height: 8),
        if (_confirmingRevoke)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                label: l10n.platform_admin_confirm,
                variant: AppButtonVariant.danger,
                loading: panel.deviceBusy,
                onPressed: panel.deviceBusy
                    ? null
                    : () async {
                        final ok = await vm.revokeDevice(device.id);
                        if (mounted) {
                          setState(() {
                            _failed = !ok;
                            _confirmingRevoke = false;
                          });
                        }
                      },
              ),
              AppButton(
                label: l10n.platform_admin_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: () =>
                    setState(() => _confirmingRevoke = false),
              ),
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!device.trusted)
                AppButton(
                  label: l10n.platform_admin_device_trust,
                  variant: AppButtonVariant.soft,
                  loading: panel.deviceBusy,
                  onPressed: panel.deviceBusy
                      ? null
                      : () async {
                          final ok = await vm.trustDevice(device.id);
                          if (mounted) setState(() => _failed = !ok);
                        },
                ),
              AppButton(
                label: l10n.platform_admin_device_revoke,
                variant: AppButtonVariant.ghost,
                onPressed: () =>
                    setState(() => _confirmingRevoke = true),
              ),
            ],
          ),
      ],
    );
  }
}
