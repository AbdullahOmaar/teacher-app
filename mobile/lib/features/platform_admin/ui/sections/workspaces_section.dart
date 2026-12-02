import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_dashboard.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم مساحات العمل (المدرسون) — مرآة `WorkspacesSection` في
/// الويب + بحث القائمة (الدالة النقية `filterWorkspaces`) +
/// نموذج تسجيل مدرّس جديد (الدالة الحدّية — النتيجة مصنّفة).
class AdminWorkspacesSection extends ConsumerStatefulWidget {
  const AdminWorkspacesSection({super.key});

  @override
  ConsumerState<AdminWorkspacesSection> createState() =>
      _AdminWorkspacesSectionState();
}

class _AdminWorkspacesSectionState
    extends ConsumerState<AdminWorkspacesSection> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(platformAdminViewModelProvider).workspaces;
    final vm = ref.read(platformAdminViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_workspaces_title,
      state: state.section,
      onRetry: () => vm.load(force: true),
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: l10n.platform_admin_teachers_search_placeholder,
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 12),
          _WorkspaceList(
            workspaces: state.value!,
            query: _query,
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 12),
          const _RegisterTeacherForm(),
        ],
      ),
    );
  }
}

class _WorkspaceList extends StatelessWidget {
  const _WorkspaceList({required this.workspaces, required this.query});

  final List<PlatformWorkspace> workspaces;
  final String query;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (workspaces.isEmpty) {
      return Text(
        l10n.platform_admin_workspaces_empty,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    final filtered = filterWorkspaces(workspaces, query);
    if (filtered.isEmpty) {
      return Text(
        l10n.platform_admin_teachers_no_match,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Column(
      children: [
        for (var i = 0; i < filtered.length; i++) ...[
          if (i > 0) const Divider(height: 20),
          _WorkspaceRow(workspace: filtered[i]),
        ],
      ],
    );
  }
}

/// صف مساحة — مرآة `WorkspaceRow` في الويب: الاسم + الهاندل +
/// الإيميل، وسطر فرعي (باقة · حالة · طلاب · آخر نشاط · تجربة).
class _WorkspaceRow extends StatelessWidget {
  const _WorkspaceRow({required this.workspace});

  final PlatformWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final subLine = <String>[
      '${l10n.platform_admin_col_plan}: ${planLabel(l10n, workspace.planSlug)}',
      workspace.accountActivated
          ? l10n.platform_admin_status_activated
          : l10n.platform_admin_status_deactivated,
      '${l10n.platform_admin_col_students}: ${workspace.studentsCount}',
      '${l10n.platform_admin_col_last_activity}: '
          '${workspace.lastActivityAt == null ? l10n.platform_admin_no_activity : formatAdminDate(workspace.lastActivityAt)}',
      if (workspace.trialEndsAt != null)
        '${l10n.platform_admin_trial_ends_label}: '
            '${formatAdminDate(workspace.trialEndsAt)}',
    ].join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      workspace.displayName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (workspace.handle != null) ...[
                    const SizedBox(width: 6),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '@${workspace.handle}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ],
              ),
              Text(workspace.ownerEmail, style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(subLine, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AppButton(
          label: l10n.platform_admin_manage,
          variant: AppButtonVariant.soft,
          onPressed: () => context.push(
            '/platform-admin/workspace/${workspace.teacherId}',
          ),
        ),
      ],
    );
  }
}

/// نموذج تسجيل مدرّس جديد — الحساب يولد مفعّلًا بباقته (الدالة
/// الحدّية `admin-register-teacher` عبر الريبو؛ النتيجة مصنّفة:
/// ok/بريد موجود/مرفوض/فشل — بلا خطأ خام).
class _RegisterTeacherForm extends ConsumerStatefulWidget {
  const _RegisterTeacherForm();

  @override
  ConsumerState<_RegisterTeacherForm> createState() =>
      _RegisterTeacherFormState();
}

class _RegisterTeacherFormState extends ConsumerState<_RegisterTeacherForm> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  ActivationChoice _choice = ActivationChoice.proTrial;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final name = _name.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    if (name.isEmpty || email.isEmpty || password.length < 8) {
      setState(() => _error = l10n.platform_admin_register_invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .registerTeacher(
          RegisterTeacherInput(
            displayName: name,
            email: email,
            phone: _phone.text.trim(),
            password: password,
            choice: _choice,
          ),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case RegisterTeacherOk():
        _name.clear();
        _email.clear();
        _phone.clear();
        _password.clear();
        showAppSuccessToast(
          context,
          l10n.platform_admin_register_done,
        );
      case RegisterTeacherEmailExists():
        setState(
          () => _error = l10n.platform_admin_register_email_exists,
        );
      case RegisterTeacherForbidden() || RegisterTeacherFailed():
        setState(() => _error = l10n.platform_admin_register_error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.platform_admin_register_teacher,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_register_name_label,
          controller: _name,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_register_email_label,
          controller: _email,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_register_phone_label,
          controller: _phone,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_register_password_label,
          controller: _password,
          obscureText: true,
        ),
        const SizedBox(height: 10),
        AppSelectField<ActivationChoice>(
          label: l10n.platform_admin_activation_plan_label,
          value: _choice,
          items: [
            for (final choice in ActivationChoice.values)
              DropdownMenuItem(
                value: choice,
                child: Text(activationChoiceLabel(l10n, choice)),
              ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _choice = value);
          },
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          FormError(message: _error!),
        ],
        const SizedBox(height: 12),
        AppButton(
          label: l10n.platform_admin_register_submit,
          loading: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}
