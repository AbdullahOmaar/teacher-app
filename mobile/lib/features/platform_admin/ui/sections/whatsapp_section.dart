import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_whatsapp.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم إعدادات واتساب المنصة (0119) — مرآة `WhatsappSection` في
/// الويب: بطاقة رقم المنصة (عرض المسجّل + نموذج التسجيل/التبديل/
/// المسح) ثم بطاقات السناتر (قناة + سقف إداري + استهلاك مقابل
/// السقف الفعّال). غياب 0119 = «قريباً» مصممة عبر
/// `whatsappSectionState`؛ وغياب الرقم المسجّل حالة مصممة داخل
/// القسم الجاهز لا قسم نائم. الإرسال الحي مقفول بقرار المالك ق4 —
/// لا زر إرسال هنا إطلاقًا.
class AdminWhatsappSection extends ConsumerWidget {
  const AdminWhatsappSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_whatsapp_title,
      state: sections.whatsapp.section,
      onRetry: vm.load,
      childBuilder: (context) {
        final overview = sections.whatsapp.value!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WhatsappNumberForm(
              key: ValueKey(overview.settings.updatedAt ?? 'unset'),
              settings: overview.settings,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.platform_admin_whatsapp_centres_title,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            if (overview.centres.isEmpty)
              AppCard(
                child: Text(
                  l10n.platform_admin_whatsapp_centres_empty,
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              for (var i = 0; i < overview.centres.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _WhatsappCentreCard(
                  key: ValueKey(overview.centres[i].teacherId),
                  row: overview.centres[i],
                ),
              ],
          ],
        );
      },
    );
  }
}

/// حقل نصي LTR بتسمية عربية — مرآة `Field` + `TextInput dir="ltr"`
/// في الويب (التسمية باتجاه الصفحة، والإدخال LTR).
class _LtrField extends StatelessWidget {
  const _LtrField({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return AppField(
      label: label,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(hintText: hint),
      ),
    );
  }
}

/// بطاقة رقم المنصة: عرض الرقم المسجّل + نموذج التسجيل/التبديل/المسح.
class _WhatsappNumberForm extends ConsumerStatefulWidget {
  const _WhatsappNumberForm({required this.settings, super.key});

  final PlatformWhatsappSettings settings;

  @override
  ConsumerState<_WhatsappNumberForm> createState() =>
      _WhatsappNumberFormState();
}

class _WhatsappNumberFormState extends ConsumerState<_WhatsappNumberForm> {
  late final TextEditingController _displayNumber;
  late final TextEditingController _phoneNumberId;
  late final TextEditingController _wabaId;
  late bool _channelEnabled;
  bool _pairError = false;
  bool _saveFailed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _displayNumber =
        TextEditingController(text: widget.settings.displayNumber ?? '');
    _phoneNumberId =
        TextEditingController(text: widget.settings.phoneNumberId ?? '');
    _wabaId = TextEditingController(text: widget.settings.wabaId ?? '');
    _channelEnabled = widget.settings.channelEnabled;
  }

  @override
  void dispose() {
    _displayNumber.dispose();
    _phoneNumberId.dispose();
    _wabaId.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final validation = validateWhatsappNumberInput(
      displayNumber: _displayNumber.text,
      phoneNumberId: _phoneNumberId.text,
    );
    if (validation != WhatsappNumberValidation.ok) {
      setState(() => _pairError = true);
      return;
    }
    String? trimmed(String value) =>
        value.trim().isEmpty ? null : value.trim();
    setState(() {
      _pairError = false;
      _saveFailed = false;
      _busy = true;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .setPlatformWhatsappNumber(
          displayNumber: trimmed(_displayNumber.text),
          phoneNumberId: trimmed(_phoneNumberId.text),
          wabaId: trimmed(_wabaId.text),
          channelEnabled: _channelEnabled,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saveFailed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final settings = widget.settings;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                l10n.platform_admin_whatsapp_number_title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              AppBadge(
                label: settings.registered
                    ? l10n.platform_admin_whatsapp_registered_badge
                    : l10n.platform_admin_whatsapp_not_registered_badge,
                tone:
                    settings.registered ? AppBadgeTone.ok : AppBadgeTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (settings.registered) ...[
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                settings.displayNumber ?? '',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                '${settings.phoneNumberId ?? ''}'
                '${settings.wabaId != null ? ' · ${settings.wabaId}' : ''}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.muted),
              ),
            ),
          ] else ...[
            Text(
              l10n.platform_admin_whatsapp_no_number,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.platform_admin_whatsapp_no_number_hint,
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          _LtrField(
            label: l10n.platform_admin_whatsapp_display_number_label,
            controller: _displayNumber,
            hint: '+20 ...',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 10),
          _LtrField(
            label: l10n.platform_admin_whatsapp_phone_number_id_label,
            controller: _phoneNumberId,
          ),
          const SizedBox(height: 10),
          _LtrField(
            label: l10n.platform_admin_whatsapp_waba_id_label,
            controller: _wabaId,
          ),
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                l10n.platform_admin_whatsapp_channel_enabled_label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              AppChip(
                label: l10n.platform_admin_whatsapp_channel_on,
                selected: _channelEnabled,
                onSelected: (_) => setState(() => _channelEnabled = true),
              ),
              AppChip(
                label: l10n.platform_admin_whatsapp_channel_off,
                selected: !_channelEnabled,
                onSelected: (_) => setState(() => _channelEnabled = false),
              ),
            ],
          ),
          if (_pairError) ...[
            const SizedBox(height: 10),
            FormError(message: l10n.platform_admin_whatsapp_pair_error),
          ],
          if (_saveFailed) ...[
            const SizedBox(height: 10),
            FormError(message: l10n.platform_admin_action_error),
          ],
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                label: l10n.platform_admin_whatsapp_save_number,
                loading: _busy,
                onPressed: _busy ? null : _submit,
              ),
              Text(
                l10n.platform_admin_whatsapp_clear_hint,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.muted),
              ),
            ],
          ),
          if (!settings.autoSendEnabled) ...[
            const SizedBox(height: 10),
            Text(
              l10n.platform_admin_whatsapp_sending_gate_note,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// بطاقة سنتر: قناته وسقفه الإداري واستهلاكه مقابل السقف الفعّال.
class _WhatsappCentreCard extends ConsumerStatefulWidget {
  const _WhatsappCentreCard({required this.row, super.key});

  final WhatsappCentreRow row;

  @override
  ConsumerState<_WhatsappCentreCard> createState() =>
      _WhatsappCentreCardState();
}

class _WhatsappCentreCardState extends ConsumerState<_WhatsappCentreCard> {
  late final TextEditingController _capText;
  bool _capError = false;
  bool _saveFailed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _capText = TextEditingController(
      text: widget.row.monthlyCap?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _capText.dispose();
    super.dispose();
  }

  Future<void> _mutate(WhatsappCentreSettingsInput input) async {
    setState(() {
      _busy = true;
      _saveFailed = false;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .setWhatsappCentreSettings(input);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saveFailed = !ok;
    });
  }

  void _toggleChannel() {
    _mutate(
      WhatsappCentreSettingsInput(
        teacherId: widget.row.teacherId,
        channelEnabled: !widget.row.channelEnabled,
        monthlyCap: widget.row.monthlyCap,
      ),
    );
  }

  void _saveCap() {
    final parsed = parseMonthlyCapInput(_capText.text);
    if (!parsed.ok) {
      setState(() => _capError = true);
      return;
    }
    setState(() => _capError = false);
    _mutate(
      WhatsappCentreSettingsInput(
        teacherId: widget.row.teacherId,
        channelEnabled: widget.row.channelEnabled,
        monthlyCap: parsed.value,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final row = widget.row;
    final cap = effectiveMonthlyCap(row);
    final usage = capUsageState(messagesUsed: row.messagesUsed, cap: cap);
    final ownNumberNote = row.ownNumberConfigured
        ? l10n.platform_admin_whatsapp_own_number_yes +
            (row.ownChannelEnabled
                ? ' — ${l10n.platform_admin_whatsapp_own_channel_on}'
                : '')
        : l10n.platform_admin_whatsapp_own_number_no;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: row.displayName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (row.handle != null)
                      TextSpan(
                        text: ' @${row.handle}',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                ownNumberNote,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                l10n.platform_admin_whatsapp_centre_channel_label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              AppChip(
                label: l10n.platform_admin_whatsapp_channel_on,
                selected: row.channelEnabled,
                onSelected: _busy ? (_) {} : (_) => _toggleChannel(),
              ),
              AppChip(
                label: l10n.platform_admin_whatsapp_channel_off,
                selected: !row.channelEnabled,
                onSelected: _busy ? (_) {} : (_) => _toggleChannel(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _LtrField(
                  label: l10n.platform_admin_whatsapp_cap_label,
                  controller: _capText,
                  hint: l10n.platform_admin_whatsapp_cap_placeholder,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: l10n.platform_admin_whatsapp_cap_save,
                variant: AppButtonVariant.ghost,
                loading: _busy,
                onPressed: _busy ? null : _saveCap,
              ),
            ],
          ),
          if (_capError) ...[
            const SizedBox(height: 10),
            FormError(message: l10n.platform_admin_whatsapp_cap_invalid),
          ],
          if (_saveFailed) ...[
            const SizedBox(height: 10),
            FormError(message: l10n.platform_admin_action_error),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                l10n.platform_admin_whatsapp_usage_label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                cap != null
                    ? l10n.platform_admin_whatsapp_usage_of_cap(
                        row.messagesUsed,
                        cap,
                      )
                    : l10n.platform_admin_whatsapp_usage_no_cap(
                        row.messagesUsed,
                      ),
                style: const TextStyle(fontSize: 13.5),
              ),
            ],
          ),
          if (usage.percent != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (usage.percent! > 100 ? 100 : usage.percent!) / 100,
                minHeight: 8,
                backgroundColor: colors.soft,
                valueColor: AlwaysStoppedAnimation(
                  switch (usage.level) {
                    CapUsageLevel.full => colors.bad,
                    CapUsageLevel.warn => colors.warn,
                    CapUsageLevel.ok => colors.ok,
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (row.planMessagesLimit != null)
                Text(
                  l10n.platform_admin_whatsapp_plan_limit_note(
                    row.planMessagesLimit!,
                  ),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.muted),
                ),
              if (row.monthlyCap != null)
                Text(
                  l10n.platform_admin_whatsapp_admin_cap_note(
                    row.monthlyCap!,
                  ),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.muted),
                ),
              if (usage.level == CapUsageLevel.warn)
                Text(
                  '${l10n.platform_admin_whatsapp_cap_warn} '
                  '(${usage.percent}%)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.warnText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (usage.level == CapUsageLevel.full)
                Text(
                  l10n.platform_admin_whatsapp_cap_full,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.badText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
