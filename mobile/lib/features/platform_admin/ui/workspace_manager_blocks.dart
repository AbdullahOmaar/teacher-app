import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_states.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/admin_summaries.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بلوك الاستحقاقات الفعّالة (قراءة) — مرآة `EntitlementsBlock`
/// في الويب: حدود + خصائص مفعّلة + تأكيد + تجاوزات مطبّقة؛
/// غياب الحمولة ⇒ تلميح «قريبًا» داخل البلوك (لا قسم كامل).
class EntitlementsBlock extends StatelessWidget {
  const EntitlementsBlock({required this.data, super.key});

  final WorkspaceManagerData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entitlements = data.entitlements;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_entitlements,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 10),
          switch (entitlements.section) {
            PanelSectionState.loading => const SkeletonRows(count: 3),
            PanelSectionState.error => Text(
                l10n.platform_admin_section_load_error,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            PanelSectionState.comingSoon => Text(
                l10n.platform_admin_coming_soon_hint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            PanelSectionState.ready =>
              _EntitlementsBody(entitlements: entitlements.value!),
          },
        ],
      ),
    );
  }
}

class _EntitlementsBody extends StatelessWidget {
  const _EntitlementsBody({required this.entitlements});

  final EffectiveEntitlements entitlements;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final limits = entitlements.limits;
    final limitValues = <LimitKey, int?>{
      LimitKey.maxStudents: limits.maxStudents,
      LimitKey.maxMessagesMonth: limits.maxMessagesMonth,
      LimitKey.maxStorageMb: limits.maxStorageMb,
      LimitKey.maxTeamMembers: limits.maxTeamMembers,
      LimitKey.maxAiMessagesMonth: limits.maxAiMessagesMonth,
    };
    final activeFeatures = [
      for (final key in FeatureKey.values)
        if (entitlements.features[key.wire] == true) key,
    ];
    final confirmationRequired =
        entitlements.confirmation['required'] == true ||
            entitlements.features[FeatureKey.confirmationRequired.wire] ==
                true;
    final channelRaw = entitlements.confirmation['channel'] ??
        entitlements.settings[SettingKey.confirmationChannel.wire];
    final channel = ConfirmationChannel.fromWire(channelRaw);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_entitlements_limits,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        for (final key in LimitKey.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(child: Text(limitKeyLabel(l10n, key))),
                Text(
                  limitValues[key]?.toString() ??
                      l10n.platform_admin_limit_unlimited,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          l10n.platform_admin_entitlements_features,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        if (activeFeatures.isEmpty)
          Text(
            l10n.platform_admin_no_features,
            style: theme.textTheme.bodySmall,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in activeFeatures)
                AppBadge(
                  label: featureKeyLabel(l10n, key),
                  tone: AppBadgeTone.primary,
                ),
            ],
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.platform_admin_entitlements_confirmation,
                style: theme.textTheme.titleSmall,
              ),
            ),
            Text(
              confirmationRequired
                  ? l10n.platform_admin_confirmation_required_on
                  : l10n.platform_admin_confirmation_required_off,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (channel != null) ...[
              const SizedBox(width: 8),
              Text(
                '${l10n.platform_admin_confirmation_channel_label}: '
                '${confirmationChannelLabel(l10n, channel)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
        if (entitlements.overridesApplied.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            '${l10n.platform_admin_overrides_applied_label}: '
            '${[
              for (final entry in entitlements.overridesApplied)
                _appliedLabel(l10n, entry),
            ].join(l10n.format_days_separator)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  /// إدخال `kind:key` ⇒ اسم مفتاحه المعروض (المجهول كما هو).
  String _appliedLabel(AppLocalizations l10n, String entry) {
    final split = entry.indexOf(':');
    if (split <= 0) return entry;
    final kind = OverrideKind.fromWire(entry.substring(0, split));
    if (kind == null) return entry;
    return overrideKeyLabel(l10n, kind, entry.substring(split + 1));
  }
}

/// بلوك التجاوزات الفردية — مرآة `OverridesBlock` في الويب:
/// قائمة (قيمة + سبب + انتهاء + شارة نشط/منتهٍ + إلغاء للنشط)
/// + نموذج إضافة بسبب إلزامي.
class OverridesBlock extends ConsumerWidget {
  const OverridesBlock({required this.data, super.key});

  final WorkspaceManagerData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final overrides = data.overrides;
    final now = ref.watch(nowProvider)();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_overrides_title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 10),
          switch (overrides.section) {
            PanelSectionState.loading => const SkeletonRows(count: 2),
            PanelSectionState.error => ErrorState(
                message: l10n.platform_admin_section_load_error,
                onRetry: () => ref
                    .read(
                      workspaceManagerViewModelProvider(
                        data.workspace!.teacherId,
                      ).notifier,
                    )
                    .load(),
              ),
            PanelSectionState.comingSoon => Text(
                l10n.platform_admin_coming_soon_hint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            PanelSectionState.ready => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (overrides.value!.isEmpty)
                    Text(
                      l10n.platform_admin_overrides_empty,
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else
                    for (var i = 0; i < overrides.value!.length; i++) ...[
                      if (i > 0) const Divider(height: 18),
                      _OverrideRow(
                        row: overrides.value![i],
                        teacherId: data.workspace!.teacherId,
                        now: now,
                      ),
                    ],
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 10),
                  _OverrideAddForm(teacherId: data.workspace!.teacherId),
                ],
              ),
          },
        ],
      ),
    );
  }
}

class _OverrideRow extends ConsumerWidget {
  const _OverrideRow({
    required this.row,
    required this.teacherId,
    required this.now,
  });

  final AccountOverrideRow row;
  final String teacherId;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final active = isOverrideActive(expiresAt: row.expiresAt, now: now);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${overrideKeyLabel(l10n, row.kind, row.key)} — '
                '${overrideValueText(l10n, row.kind, row.value)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                '(${row.reason}'
                '${row.expiresAt != null ? ' — ${formatAdminDate(row.expiresAt)}' : ''})',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        AppBadge(
          label: active
              ? l10n.platform_admin_override_active
              : l10n.platform_admin_override_expired,
          tone: active ? AppBadgeTone.ok : AppBadgeTone.neutral,
        ),
        if (active) ...[
          const SizedBox(width: 6),
          AppButton(
            label: l10n.platform_admin_override_revoke,
            variant: AppButtonVariant.ghost,
            onPressed: () => ref
                .read(
                  workspaceManagerViewModelProvider(teacherId).notifier,
                )
                .revokeOverride(row.id),
          ),
        ],
      ],
    );
  }
}

class _OverrideAddForm extends ConsumerStatefulWidget {
  const _OverrideAddForm({required this.teacherId});

  final String teacherId;

  @override
  ConsumerState<_OverrideAddForm> createState() => _OverrideAddFormState();
}

class _OverrideAddFormState extends ConsumerState<_OverrideAddForm> {
  OverrideKind _kind = OverrideKind.feature;
  FeatureKey _featureKey = FeatureKey.personalPage;
  LimitKey _limitKey = LimitKey.maxStudents;
  bool _featureValue = true;
  ConfirmationChannel _channel = ConfirmationChannel.mobile;
  final _limitValue = TextEditingController();
  final _reason = TextEditingController();
  DateTime? _expiresAt;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _limitValue.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(
        () => _error = l10n.platform_admin_override_reason_required,
      );
      return;
    }
    final (key, value) = switch (_kind) {
      OverrideKind.feature => (_featureKey.wire, _featureValue),
      OverrideKind.setting => (
          SettingKey.confirmationChannel.wire,
          _channel.wire,
        ),
      OverrideKind.limit => (_limitKey.wire, _limitParsed()),
    };
    if (value == _invalidLimit) {
      setState(
        () => _error = l10n.platform_admin_override_value_invalid,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(workspaceManagerViewModelProvider(widget.teacherId).notifier)
        .addOverride(
          OverrideInput(
            teacherId: widget.teacherId,
            kind: _kind,
            key: key,
            value: value,
            reason: reason,
            expiresAt:
                _expiresAt == null ? null : dateInputToIso(_expiresAt!),
          ),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _reason.clear();
      setState(() => _expiresAt = null);
    } else {
      setState(() => _error = l10n.platform_admin_action_error);
    }
  }

  static const Object _invalidLimit = Object();

  /// قيمة الحد: فارغ = بلا حد (null)؛ غير الصحيح/السالب = علامة
  /// خطأ مميزة؛ الصحيح ≥ ٠ = قيمته.
  Object? _limitParsed() {
    final raw = _limitValue.text.trim();
    if (raw.isEmpty) return null;
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < 0) return _invalidLimit;
    return parsed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelectField<OverrideKind>(
          label: l10n.platform_admin_override_kind_label,
          value: _kind,
          items: [
            DropdownMenuItem(
              value: OverrideKind.feature,
              child: Text(l10n.platform_admin_override_kind_feature),
            ),
            DropdownMenuItem(
              value: OverrideKind.limit,
              child: Text(l10n.platform_admin_override_kind_limit),
            ),
            DropdownMenuItem(
              value: OverrideKind.setting,
              child: Text(l10n.platform_admin_override_kind_setting),
            ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _kind = value);
          },
        ),
        const SizedBox(height: 10),
        if (_kind == OverrideKind.feature) ...[
          AppSelectField<FeatureKey>(
            label: l10n.platform_admin_override_key_label,
            value: _featureKey,
            items: [
              for (final key in FeatureKey.values)
                DropdownMenuItem(
                  value: key,
                  child: Text(featureKeyLabel(l10n, key)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _featureKey = value);
            },
          ),
          const SizedBox(height: 10),
          AppSelectField<bool>(
            label: l10n.platform_admin_override_value_label,
            value: _featureValue,
            items: [
              DropdownMenuItem(
                value: true,
                child: Text(l10n.platform_admin_override_value_on),
              ),
              DropdownMenuItem(
                value: false,
                child: Text(l10n.platform_admin_override_value_off),
              ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _featureValue = value);
            },
          ),
        ],
        if (_kind == OverrideKind.limit) ...[
          AppSelectField<LimitKey>(
            label: l10n.platform_admin_override_key_label,
            value: _limitKey,
            items: [
              for (final key in LimitKey.values)
                DropdownMenuItem(
                  value: key,
                  child: Text(limitKeyLabel(l10n, key)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _limitKey = value);
            },
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: l10n.platform_admin_override_value_label,
            controller: _limitValue,
            keyboardType: TextInputType.number,
          ),
        ],
        if (_kind == OverrideKind.setting) ...[
          AppSelectField<ConfirmationChannel>(
            label: l10n.platform_admin_override_value_label,
            value: _channel,
            items: [
              for (final channel in ConfirmationChannel.values)
                DropdownMenuItem(
                  value: channel,
                  child: Text(confirmationChannelLabel(l10n, channel)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _channel = value);
            },
          ),
        ],
        const SizedBox(height: 10),
        AdminDateField(
          label: l10n.platform_admin_override_expires_label,
          value: _expiresAt,
          onChanged: (value) => setState(() => _expiresAt = value),
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_override_reason_label,
          controller: _reason,
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          FormError(message: _error!),
        ],
        const SizedBox(height: 10),
        AppButton(
          label: l10n.platform_admin_override_add,
          loading: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}

/// بلوك تطبيق قالب جاهز — مرآة `TemplateApplyBlock` في الويب:
/// القوالب النشطة بس + سبب إلزامي + انتهاء اختياري.
class TemplateApplyBlock extends ConsumerStatefulWidget {
  const TemplateApplyBlock({required this.data, super.key});

  final WorkspaceManagerData data;

  @override
  ConsumerState<TemplateApplyBlock> createState() =>
      _TemplateApplyBlockState();
}

class _TemplateApplyBlockState extends ConsumerState<TemplateApplyBlock> {
  final _reason = TextEditingController();
  String? _selectedId;
  DateTime? _expiresAt;
  String? _error;
  bool _busy = false;
  bool _applied = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final l10n = AppLocalizations.of(context);
    final reason = _reason.text.trim();
    if (_selectedId == null) return;
    if (reason.isEmpty) {
      setState(
        () => _error = l10n.platform_admin_template_apply_reason_required,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _applied = false;
    });
    final written = await ref
        .read(
          workspaceManagerViewModelProvider(
            widget.data.workspace!.teacherId,
          ).notifier,
        )
        .applyTemplate(
          templateId: _selectedId!,
          reason: reason,
          expiresAt: _expiresAt == null ? null : dateInputToIso(_expiresAt!),
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _applied = written != null;
      if (written == null) _error = l10n.platform_admin_action_error;
    });
    if (written != null) {
      showAppSuccessToast(
        context,
        AppLocalizations.of(context).platform_admin_template_applied,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final active = [
      for (final template in widget.data.templates)
        if (template.isActive) template,
    ];
    RoleTemplate? selected;
    for (final template in active) {
      if (template.id == _selectedId) selected = template;
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_template_apply_title,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 10),
          if (active.isEmpty)
            Text(
              l10n.platform_admin_template_apply_empty,
              style: theme.textTheme.bodySmall,
            )
          else ...[
            AppSelectField<String>(
              label: l10n.platform_admin_template_apply_label,
              value: _selectedId,
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(
                    l10n.platform_admin_template_apply_select_placeholder,
                  ),
                ),
                for (final template in active)
                  DropdownMenuItem(
                    value: template.id,
                    child: Text(template.name),
                  ),
              ],
              onChanged: (value) => setState(() => _selectedId = value),
            ),
            if (selected != null) ...[
              const SizedBox(height: 8),
              Text(
                selected.description.isNotEmpty
                    ? selected.description
                    : templateEntriesSummary(
                        l10n,
                        selected.entitlements,
                      ),
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            AdminDateField(
              label: l10n.platform_admin_template_apply_expires_label,
              value: _expiresAt,
              onChanged: (value) => setState(() => _expiresAt = value),
            ),
            const SizedBox(height: 10),
            AppTextField(
              label: l10n.platform_admin_template_apply_reason_label,
              controller: _reason,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              FormError(message: _error!),
            ],
            if (_applied) ...[
              const SizedBox(height: 8),
              Text(
                l10n.platform_admin_template_applied,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            AppButton(
              label: l10n.platform_admin_template_apply,
              loading: _busy,
              onPressed: _busy || _selectedId == null ? null : _apply,
            ),
          ],
        ],
      ),
    );
  }
}
