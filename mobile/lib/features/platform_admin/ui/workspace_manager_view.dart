import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/widgets/activate_teacher_control.dart';
import 'package:mister/features/platform_admin/ui/widgets/centre_excel_block.dart';
import 'package:mister/features/platform_admin/ui/widgets/workspace_usage_block.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_blocks.dart';
import 'package:mister/features/platform_admin/ui/workspace_manager_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إدارة مساحة عمل — مرآة `WorkspaceManager.tsx` في الويب
/// (عقود §9-4 v3.9 — F3-T7): تفعيل/إيقاف بحجة + باقة + تمديد
/// تجربة + تفعيل بالاختيارات الأربع + استحقاقات + تجاوزات +
/// تطبيق قالب. كل فعل بلا رجوع متسامح — فشله خطأ مصمم في بلوكه.
class WorkspaceManagerView extends ConsumerWidget {
  const WorkspaceManagerView({required this.teacherId, super.key});

  final String teacherId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(workspaceManagerViewModelProvider(teacherId));
    final vm =
        ref.read(workspaceManagerViewModelProvider(teacherId).notifier);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.platform_admin_manage_workspace),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: switch (state) {
        UiLoading<WorkspaceManagerData>() ||
        UiInitial<WorkspaceManagerData>() =>
          const LoadingState(),
        UiError<WorkspaceManagerData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<WorkspaceManagerData>(:final value) =>
          _ManagerBody(data: value),
      },
    );
  }
}

class _ManagerBody extends ConsumerWidget {
  const _ManagerBody({required this.data});

  final WorkspaceManagerData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final workspace = data.workspace;
    if (data.notFound || workspace == null) {
      return ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back),
              label: Text(l10n.platform_admin_back_to_teachers),
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Text(
              l10n.platform_admin_workspace_not_found,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => context.pop(),
            icon: const Icon(Icons.arrow_back),
            label: Text(l10n.platform_admin_back_to_teachers),
          ),
        ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      workspace.displayName,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  AppBadge(
                    label: planLabel(l10n, workspace.planSlug),
                    tone: AppBadgeTone.primary,
                  ),
                  if (workspace.planSlug == 'trial') ...[
                    const SizedBox(width: 6),
                    AppBadge(
                      label: l10n.platform_admin_trial_period_badge,
                      tone: AppBadgeTone.warn,
                    ),
                  ],
                  const SizedBox(width: 6),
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
              if (workspace.handle != null)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '@${workspace.handle}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
              Text(workspace.ownerEmail, style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(
                '${l10n.platform_admin_col_plan}: '
                '${planLabel(l10n, workspace.planSlug)} · '
                '${l10n.platform_admin_col_status}: '
                '${workspace.accountActivated ? l10n.platform_admin_status_activated : l10n.platform_admin_status_deactivated} · '
                '${l10n.platform_admin_col_students}: '
                '${workspace.studentsCount}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ActivationBlock(workspace: workspace),
        const SizedBox(height: 16),
        _PlanBlock(workspace: workspace),
        const SizedBox(height: 16),
        _TrialBlock(workspace: workspace),
        const SizedBox(height: 16),
        EntitlementsBlock(data: data),
        const SizedBox(height: 16),
        WorkspaceUsageBlock(
          usage: data.usage,
          onRetry: () => ref
              .read(
                workspaceManagerViewModelProvider(workspace.teacherId)
                    .notifier,
              )
              .load(),
        ),
        const SizedBox(height: 16),
        OverridesBlock(data: data),
        const SizedBox(height: 16),
        TemplateApplyBlock(data: data),
        const SizedBox(height: 16),
        CentreExcelBlock(teacherId: workspace.teacherId, data: data),
      ],
    );
  }
}

/// بلوك التفعيل/الإيقاف — مرآة `ActivationBlock`: زر يفتح حالة
/// تأكيد بسبب اختياري + تأكيد/إلغاء؛ الخطأ `actionError`.
class _ActivationBlock extends ConsumerStatefulWidget {
  const _ActivationBlock({required this.workspace});

  final PlatformWorkspace workspace;

  @override
  ConsumerState<_ActivationBlock> createState() => _ActivationBlockState();
}

class _ActivationBlockState extends ConsumerState<_ActivationBlock> {
  final _reason = TextEditingController();
  bool _confirming = false;
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await ref
        .read(
          workspaceManagerViewModelProvider(widget.workspace.teacherId)
              .notifier,
        )
        .setAccountActivated(
          !widget.workspace.accountActivated,
          _reason.text.trim(),
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
      if (ok) _confirming = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final workspace = widget.workspace;
    final activating = !workspace.accountActivated;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.platform_admin_col_status,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                workspace.accountActivated
                    ? l10n.platform_admin_status_activated
                    : l10n.platform_admin_status_deactivated,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (activating)
            ActivateTeacherControl(
              onActivate: (choice, reason) => ref
                  .read(
                    workspaceManagerViewModelProvider(
                      widget.workspace.teacherId,
                    ).notifier,
                  )
                  .activateTeacher(choice, reason),
            )
          else if (!_confirming)
            AppButton(
              label: l10n.platform_admin_deactivate,
              variant: AppButtonVariant.danger,
              onPressed: () => setState(() => _confirming = true),
            )
          else ...[
            AppTextField(
              label: l10n.platform_admin_reason_deactivate_label,
              controller: _reason,
            ),
            if (_failed) ...[
              const SizedBox(height: 8),
              FormError(message: l10n.platform_admin_action_error),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AppButton(
                  label: l10n.platform_admin_confirm,
                  loading: _busy,
                  onPressed: _busy ? null : _confirm,
                ),
                AppButton(
                  label: l10n.platform_admin_cancel,
                  variant: AppButtonVariant.ghost,
                  onPressed: () => setState(() => _confirming = false),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// بلوك تعيين الباقة — مرآة `PlanBlock`: اختيار باقة + نهاية
/// تجربة اختيارية (تاريخ ⇒ نهاية اليوم المحلي ISO).
class _PlanBlock extends ConsumerStatefulWidget {
  const _PlanBlock({required this.workspace});

  final PlatformWorkspace workspace;

  @override
  ConsumerState<_PlanBlock> createState() => _PlanBlockState();
}

class _PlanBlockState extends ConsumerState<_PlanBlock> {
  late PlanSlug _plan;
  late DateTime? _trialEnd;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _plan = PlanSlug.fromWire(widget.workspace.planSlug) ?? PlanSlug.trial;
    _trialEnd = isoToDate(widget.workspace.trialEndsAt);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await ref
        .read(
          workspaceManagerViewModelProvider(widget.workspace.teacherId)
              .notifier,
        )
        .assignPlan(_plan, _trialEnd == null ? null : dateInputToIso(_trialEnd!));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_assign_plan,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 10),
          AppSelectField<PlanSlug>(
            label: l10n.platform_admin_plan_select_label,
            value: _plan,
            items: [
              for (final slug in PlanSlug.values)
                DropdownMenuItem(
                  value: slug,
                  child: Text(planLabel(l10n, slug.wire)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _plan = value);
            },
          ),
          const SizedBox(height: 10),
          AdminDateField(
            label: l10n.platform_admin_trial_ends_at_label,
            value: _trialEnd,
            onChanged: (value) => setState(() => _trialEnd = value),
          ),
          if (_failed) ...[
            const SizedBox(height: 8),
            FormError(message: l10n.platform_admin_action_error),
          ],
          const SizedBox(height: 10),
          AppButton(
            label: l10n.platform_admin_save,
            loading: _busy,
            onPressed: _busy ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// بلوك تمديد التجربة (0090) — النهاية الحالية + أيام + سبب
/// اختياري؛ النجاح يعرض النهاية الجديدة. غياب 0090 ⇒ خطأ مصمم.
class _TrialBlock extends ConsumerStatefulWidget {
  const _TrialBlock({required this.workspace});

  final PlatformWorkspace workspace;

  @override
  ConsumerState<_TrialBlock> createState() => _TrialBlockState();
}

class _TrialBlockState extends ConsumerState<_TrialBlock> {
  final _days = TextEditingController(text: '30');
  final _reason = TextEditingController();
  String? _newEnd;
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _days.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _extend() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days <= 0) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
      _newEnd = null;
    });
    final newEnd = await ref
        .read(
          workspaceManagerViewModelProvider(widget.workspace.teacherId)
              .notifier,
        )
        .extendTrial(days, _reason.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = newEnd == null;
      _newEnd = newEnd;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.platform_admin_trial_title,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Text(
            '${l10n.platform_admin_trial_current_end}: '
            '${widget.workspace.trialEndsAt == null ? l10n.platform_admin_trial_no_end : formatAdminDate(widget.workspace.trialEndsAt)}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: l10n.platform_admin_trial_days_label,
            controller: _days,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: l10n.platform_admin_trial_reason_label,
            controller: _reason,
          ),
          if (_failed) ...[
            const SizedBox(height: 8),
            FormError(message: l10n.platform_admin_action_error),
          ],
          if (_newEnd != null) ...[
            const SizedBox(height: 8),
            Text(
              '${l10n.platform_admin_trial_ends_label}: '
              '${formatAdminDate(_newEnd)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 10),
          AppButton(
            label: l10n.platform_admin_trial_extend,
            variant: AppButtonVariant.soft,
            loading: _busy,
            onPressed: _busy ? null : _extend,
          ),
        ],
      ),
    );
  }
}
/// حقل تاريخ اختياري — زر يعرض القيمة أو التسمية ويفتح المنتقي،
/// وزر مسح عند وجود قيمة.
class AdminDateField extends StatelessWidget {
  const AdminDateField({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: AppButton(
            label: value == null
                ? label
                : formatAdminDate(value!.toIso8601String()),
            variant: AppButtonVariant.soft,
            icon: Icons.event_outlined,
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? now,
                firstDate: DateTime(now.year - 2),
                lastDate: DateTime(now.year + 5),
              );
              if (picked != null) onChanged(picked);
            },
          ),
        ),
        if (value != null)
          IconButton(
            icon: const Icon(Icons.clear, size: 18),
            tooltip: l10n.platform_admin_cancel,
            onPressed: () => onChanged(null),
          ),
      ],
    );
  }
}
