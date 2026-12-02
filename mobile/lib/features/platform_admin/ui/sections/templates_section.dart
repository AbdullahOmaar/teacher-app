import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_summaries.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم قوالب الأدوار — مرآة `TemplatesSection` + `TemplateForm`
/// في الويب: قائمة + إنشاء/تعديل (استبدال كامل) + تفعيل/تعطيل.
/// القالب نقطة بداية لا قفل؛ والسلاج بقاعدته الصارمة في العقد.
class AdminTemplatesSection extends ConsumerStatefulWidget {
  const AdminTemplatesSection({super.key});

  @override
  ConsumerState<AdminTemplatesSection> createState() =>
      _AdminTemplatesSectionState();
}

class _AdminTemplatesSectionState
    extends ConsumerState<AdminTemplatesSection> {
  bool _creating = false;
  RoleTemplate? _editing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(platformAdminSectionsViewModelProvider).templates;
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_templates_title,
      state: state.section,
      onRetry: vm.load,
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.value!.isEmpty)
            Text(
              l10n.platform_admin_templates_empty,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (var i = 0; i < state.value!.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _TemplateRow(
                template: state.value![i],
                onEdit: () => setState(() {
                  _editing = state.value![i];
                  _creating = false;
                }),
              ),
            ],
          const SizedBox(height: 14),
          if (_creating || _editing != null)
            _TemplateForm(
              initial: _editing,
              onDone: () => setState(() {
                _creating = false;
                _editing = null;
              }),
              onCancel: () => setState(() {
                _creating = false;
                _editing = null;
              }),
            )
          else
            AppButton(
              label: l10n.platform_admin_template_create,
              variant: AppButtonVariant.soft,
              icon: Icons.add,
              onPressed: () => setState(() => _creating = true),
            ),
        ],
      ),
    );
  }
}

class _TemplateRow extends ConsumerWidget {
  const _TemplateRow({required this.template, required this.onEdit});

  final RoleTemplate template;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                template.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Text('(${template.slug})', style: theme.textTheme.bodySmall),
            const SizedBox(width: 8),
            AppBadge(
              label: template.isActive
                  ? l10n.platform_admin_template_active
                  : l10n.platform_admin_template_inactive,
              tone: template.isActive
                  ? AppBadgeTone.ok
                  : AppBadgeTone.neutral,
            ),
          ],
        ),
        if (template.description.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(template.description, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 2),
        Text(
          templateEntriesSummary(l10n, template.entitlements),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppButton(
              label: l10n.platform_admin_template_edit,
              variant: AppButtonVariant.soft,
              onPressed: onEdit,
            ),
            AppButton(
              label: template.isActive
                  ? l10n.platform_admin_template_deactivate
                  : l10n.platform_admin_template_activate,
              variant: AppButtonVariant.ghost,
              onPressed: () => vm.toggleTemplateActive(template),
            ),
          ],
        ),
      ],
    );
  }
}

/// نموذج إنشاء/تعديل قالب — مرآة `TemplateForm` في الويب بحرفية
/// التحقق: سلاج (إنشاء بس) + اسم إلزامي + حدود صحيحة + حمولة
/// غير فارغة؛ والفشل المصمم `actionError`.
class _TemplateForm extends ConsumerStatefulWidget {
  const _TemplateForm({
    required this.initial,
    required this.onDone,
    required this.onCancel,
  });

  final RoleTemplate? initial;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  ConsumerState<_TemplateForm> createState() => _TemplateFormState();
}

class _TemplateFormState extends ConsumerState<_TemplateForm> {
  late final TextEditingController _slug;
  late final TextEditingController _name;
  late final TextEditingController _description;
  late Map<FeatureKey, bool> _features;
  late final Map<LimitKey, TextEditingController> _limitControllers;
  late final Map<LimitKey, bool> _unlimited;
  ConfirmationChannel? _channel;
  String? _error;
  bool _failed = false;
  bool _busy = false;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _slug = TextEditingController(text: initial?.slug ?? '');
    _name = TextEditingController(text: initial?.name ?? '');
    _description = TextEditingController(text: initial?.description ?? '');
    _features = {...?initial?.entitlements.features};
    _limitControllers = {
      for (final key in LimitKey.values)
        key: TextEditingController(
          text: initial?.entitlements.limits[key]?.toString() ?? '',
        ),
    };
    _unlimited = {
      for (final key in LimitKey.values)
        key: initial != null &&
            initial.entitlements.limits.containsKey(key) &&
            initial.entitlements.limits[key] == null,
    };
    final rawChannel =
        initial?.entitlements.settings[SettingKey.confirmationChannel];
    _channel = rawChannel == null
        ? null
        : ConfirmationChannel.fromWire(rawChannel);
  }

  @override
  void dispose() {
    _slug.dispose();
    _name.dispose();
    _description.dispose();
    for (final controller in _limitControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _error = null;
      _failed = false;
    });
    if (!_editing &&
        !RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$')
            .hasMatch(_slug.text.trim())) {
      setState(() => _error = l10n.platform_admin_template_slug_invalid);
      return;
    }
    if (_name.text.trim().isEmpty) {
      setState(() => _error = l10n.platform_admin_template_name_required);
      return;
    }
    final limits = <LimitKey, int?>{};
    for (final key in LimitKey.values) {
      if (_unlimited[key] == true) {
        limits[key] = null;
        continue;
      }
      final raw = _limitControllers[key]!.text.trim();
      if (raw.isEmpty) continue;
      final parsed = int.tryParse(raw);
      if (parsed == null || parsed < 0) {
        setState(
          () => _error = l10n.platform_admin_override_value_invalid,
        );
        return;
      }
      limits[key] = parsed;
    }
    final entitlements = TemplateEntitlements(
      features: _features,
      limits: limits,
      settings: {
        if (_channel != null)
          SettingKey.confirmationChannel: _channel!.wire,
      },
    );
    if (entitlements.isEmpty) {
      setState(
        () => _error = l10n.platform_admin_template_empty_entitlements,
      );
      return;
    }
    setState(() => _busy = true);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    final ok = _editing
        ? await vm.updateTemplate(
            RoleTemplateUpdate(
              templateId: widget.initial!.id,
              name: _name.text.trim(),
              description: _description.text.trim(),
              entitlements: entitlements,
              isActive: widget.initial!.isActive,
            ),
          )
        : await vm.createTemplate(
            RoleTemplateInput(
              slug: _slug.text.trim(),
              name: _name.text.trim(),
              description: _description.text.trim(),
              entitlements: entitlements,
            ),
          );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onDone();
    } else {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editing) ...[
          AppTextField(
            label: l10n.platform_admin_template_slug_label,
            controller: _slug,
          ),
          const SizedBox(height: 10),
        ],
        AppTextField(
          label: l10n.platform_admin_template_name_label,
          controller: _name,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_template_description_label,
          controller: _description,
        ),
        const SizedBox(height: 14),
        Text(
          l10n.platform_admin_template_features_label,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        AppChipRow(
          children: [
            for (final key in FeatureKey.values)
              AppChip(
                label: featureKeyLabel(l10n, key),
                selected: _features[key] == true,
                onSelected: (selected) => setState(
                  () => _features = {..._features, key: selected},
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          l10n.platform_admin_template_limits_label,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        for (final key in LimitKey.values) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: limitKeyLabel(l10n, key),
                  controller: _limitControllers[key],
                  keyboardType: TextInputType.number,
                  enabled: _unlimited[key] != true,
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _unlimited[key] == true,
                      onChanged: (value) => setState(
                        () => _unlimited[key] = value ?? false,
                      ),
                    ),
                    Text(l10n.platform_admin_template_unlimited_label),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        AppSelectField<ConfirmationChannel?>(
          label: l10n.platform_admin_template_channel_label,
          value: _channel,
          items: [
            DropdownMenuItem(
              value: null,
              child: Text(l10n.platform_admin_template_channel_none),
            ),
            for (final channel in ConfirmationChannel.values)
              DropdownMenuItem(
                value: channel,
                child: Text(confirmationChannelLabel(l10n, channel)),
              ),
          ],
          onChanged: (value) => setState(() => _channel = value),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          FormError(message: _error!),
        ],
        if (_failed) ...[
          const SizedBox(height: 10),
          FormError(message: l10n.platform_admin_action_error),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            AppButton(
              label: _editing
                  ? l10n.platform_admin_template_save
                  : l10n.platform_admin_template_create,
              loading: _busy,
              onPressed: _busy ? null : _submit,
            ),
            const SizedBox(width: 8),
            AppButton(
              label: l10n.platform_admin_cancel,
              variant: AppButtonVariant.ghost,
              onPressed: widget.onCancel,
            ),
          ],
        ),
      ],
    );
  }
}
