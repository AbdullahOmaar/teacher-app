import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_plans.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم الخطط والفيتشرز — كتالوج الباقات (0100) + الحالات
/// العامة: التعديل يسري على كل مشتركي الباقة، وكل حفظ بسبب
/// إلزامي ويسجَّل خادميًا (العقد §9-4). غياب 0100 ⇒ قراءات
/// «قريبًا» وكتابات بخطأ مصمم — بلا رجوع متسامح.
class AdminPlansSection extends ConsumerWidget {
  const AdminPlansSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_plans_title,
      state: sections.plans.section,
      onRetry: vm.load,
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_plans_intro,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < sections.plans.value!.length; i++) ...[
            if (i > 0) const Divider(height: 24),
            _PlanEditor(
              key: ValueKey(sections.plans.value![i]),
              plan: sections.plans.value![i],
            ),
          ],
          const Divider(height: 24),
          _GlobalStatesEditor(
            key: ValueKey(sections.globalStates.value),
            section: sections.globalStates,
          ),
        ],
      ),
    );
  }
}

/// محرّر باقة واحدة: حالات الفيتشرز (مسودة كاملة — الغياب
/// working) + الحدود — حفظان منفصلان لكل منهما سببه الإلزامي.
class _PlanEditor extends ConsumerStatefulWidget {
  const _PlanEditor({required this.plan, super.key});

  final PlanDefinition plan;

  @override
  ConsumerState<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends ConsumerState<_PlanEditor> {
  late FeatureStateDraft _draft;
  late final Map<LimitKey, TextEditingController> _limitControllers;
  final _featuresReason = TextEditingController();
  final _limitsReason = TextEditingController();
  String? _featuresError;
  String? _limitsError;
  bool _featuresBusy = false;
  bool _limitsBusy = false;

  @override
  void initState() {
    super.initState();
    _draft = featureStateDraft(widget.plan.features);
    _limitControllers = {
      LimitKey.maxStudents: TextEditingController(
        text: widget.plan.limits.maxStudents?.toString() ?? '',
      ),
      LimitKey.maxMessagesMonth: TextEditingController(
        text: widget.plan.limits.maxMessagesMonth?.toString() ?? '',
      ),
      LimitKey.maxStorageMb: TextEditingController(
        text: widget.plan.limits.maxStorageMb?.toString() ?? '',
      ),
      LimitKey.maxTeamMembers: TextEditingController(
        text: widget.plan.limits.maxTeamMembers?.toString() ?? '',
      ),
      LimitKey.maxAiMessagesMonth: TextEditingController(
        text: widget.plan.limits.maxAiMessagesMonth?.toString() ?? '',
      ),
    };
  }

  @override
  void dispose() {
    for (final controller in _limitControllers.values) {
      controller.dispose();
    }
    _featuresReason.dispose();
    _limitsReason.dispose();
    super.dispose();
  }

  Future<void> _saveFeatures() async {
    final l10n = AppLocalizations.of(context);
    final reason = _featuresReason.text.trim();
    if (reason.isEmpty) {
      setState(
        () => _featuresError = l10n.platform_admin_plan_reason_required,
      );
      return;
    }
    final slug = PlanSlug.fromWire(widget.plan.slug);
    if (slug == null) {
      setState(() => _featuresError = l10n.platform_admin_action_error);
      return;
    }
    setState(() {
      _featuresBusy = true;
      _featuresError = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .savePlanFeatures(planSlug: slug, draft: _draft, reason: reason);
    if (!mounted) return;
    setState(() => _featuresBusy = false);
    if (ok) {
      _featuresReason.clear();
      showAppSuccessToast(context, l10n.platform_admin_plan_edit_saved);
    } else {
      setState(() => _featuresError = l10n.platform_admin_action_error);
    }
  }

  Future<void> _saveLimits() async {
    final l10n = AppLocalizations.of(context);
    final reason = _limitsReason.text.trim();
    if (reason.isEmpty) {
      setState(
        () => _limitsError = l10n.platform_admin_plan_reason_required,
      );
      return;
    }
    int? parse(LimitKey key) {
      final raw = _limitControllers[key]!.text.trim();
      return raw.isEmpty ? null : int.tryParse(raw);
    }

    for (final key in LimitKey.values) {
      final raw = _limitControllers[key]!.text.trim();
      if (raw.isNotEmpty && parse(key) == null) {
        setState(
          () => _limitsError = l10n.platform_admin_override_value_invalid,
        );
        return;
      }
    }
    final slug = PlanSlug.fromWire(widget.plan.slug);
    if (slug == null) {
      setState(() => _limitsError = l10n.platform_admin_action_error);
      return;
    }
    setState(() {
      _limitsBusy = true;
      _limitsError = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .savePlanLimits(
          planSlug: slug,
          limits: PlanLimits(
            maxStudents: parse(LimitKey.maxStudents),
            maxMessagesMonth: parse(LimitKey.maxMessagesMonth),
            maxStorageMb: parse(LimitKey.maxStorageMb),
            maxTeamMembers: parse(LimitKey.maxTeamMembers),
            maxAiMessagesMonth: parse(LimitKey.maxAiMessagesMonth),
          ),
          reason: reason,
        );
    if (!mounted) return;
    setState(() => _limitsBusy = false);
    if (ok) {
      _limitsReason.clear();
      showAppSuccessToast(context, l10n.platform_admin_plan_edit_saved);
    } else {
      setState(() => _limitsError = l10n.platform_admin_action_error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final plan = widget.plan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                plan.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              plan.subscribers == null
                  ? l10n.platform_admin_plan_subscribers_unknown
                  : l10n.platform_admin_plan_subscribers_count(
                      plan.subscribers!,
                    ),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          l10n.platform_admin_plan_features_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.platform_admin_plan_features_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final key in PageFeatureKey.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppSelectField<FeatureStateValue>(
              label: pageFeatureKeyLabel(l10n, key),
              value: _draft[key],
              items: [
                for (final value in FeatureStateValue.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(featureStateLabel(l10n, value)),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _draft = {..._draft, key: value});
                }
              },
            ),
          ),
        AppTextField(
          label: l10n.platform_admin_override_reason_label,
          controller: _featuresReason,
        ),
        if (_featuresError != null) ...[
          const SizedBox(height: 8),
          FormError(message: _featuresError!),
        ],
        const SizedBox(height: 10),
        AppButton(
          label: l10n.platform_admin_plan_features_save,
          loading: _featuresBusy,
          onPressed: _featuresBusy ? null : _saveFeatures,
        ),
        const SizedBox(height: 18),
        Text(
          l10n.platform_admin_plan_limits_title,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.platform_admin_plan_limits_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final key in LimitKey.values) ...[
          AppTextField(
            label: limitKeyLabel(l10n, key),
            controller: _limitControllers[key],
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 8),
        ],
        AppTextField(
          label: l10n.platform_admin_override_reason_label,
          controller: _limitsReason,
        ),
        if (_limitsError != null) ...[
          const SizedBox(height: 8),
          FormError(message: _limitsError!),
        ],
        const SizedBox(height: 10),
        AppButton(
          label: l10n.platform_admin_plan_limits_save,
          loading: _limitsBusy,
          onPressed: _limitsBusy ? null : _saveLimits,
        ),
      ],
    );
  }
}

/// محرّر الحالات العامة — مسودة كاملة من الصفوف الصريحة؛ الحفظ
/// يرسل الفروق بس (كل تغيير بسطر تدقيقه الخادمي).
class _GlobalStatesEditor extends ConsumerStatefulWidget {
  const _GlobalStatesEditor({required this.section, super.key});

  final SectionState<List<GlobalFeatureState>> section;

  @override
  ConsumerState<_GlobalStatesEditor> createState() =>
      _GlobalStatesEditorState();
}

class _GlobalStatesEditorState extends ConsumerState<_GlobalStatesEditor> {
  late FeatureStateDraft _draft;
  final _reason = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _draft = globalFeatureStateDraft(widget.section.value ?? const []);
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(
        () => _error = l10n.platform_admin_plan_reason_required,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .saveGlobalStates(
          saved: widget.section.value ?? const [],
          draft: _draft,
          reason: reason,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _reason.clear();
      showAppSuccessToast(context, l10n.platform_admin_plan_edit_saved);
    } else {
      setState(() => _error = l10n.platform_admin_action_error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_global_states_title,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          l10n.platform_admin_global_states_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        switch (widget.section.section) {
          PanelSectionState.loading => const SizedBox(
              height: 48,
              child: Center(child: CircularProgressIndicator()),
            ),
          PanelSectionState.comingSoon => const AdminComingSoon(),
          PanelSectionState.error => FormError(
              message: l10n.platform_admin_section_load_error,
            ),
          PanelSectionState.ready => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final key in PageFeatureKey.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppSelectField<FeatureStateValue>(
                      label: pageFeatureKeyLabel(l10n, key),
                      value: _draft[key],
                      items: [
                        for (final value in FeatureStateValue.values)
                          DropdownMenuItem(
                            value: value,
                            child: Text(featureStateLabel(l10n, value)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _draft = {..._draft, key: value});
                        }
                      },
                    ),
                  ),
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
                  label: l10n.platform_admin_global_states_save,
                  loading: _busy,
                  onPressed: _busy ? null : _save,
                ),
              ],
            ),
        },
      ],
    );
  }
}
