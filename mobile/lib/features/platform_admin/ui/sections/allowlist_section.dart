import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم قائمة السماح وقفل التسجيل — مرآة `AllowlistSection` في
/// الويب: بطاقة التسجيل العام (قلب القفل فعل موثّق) + الصفوف +
/// نموذج الإضافة (بريد و/أو هاتف — واحد على الأقل).
class AdminAllowlistSection extends ConsumerWidget {
  const AdminAllowlistSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_allowlist_title,
      state: sections.allowlist.section,
      onRetry: vm.load,
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RegistrationCard(registration: sections.registration),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),
          if (sections.allowlist.value!.isEmpty)
            Text(
              l10n.platform_admin_allowlist_empty,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (var i = 0; i < sections.allowlist.value!.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              _AllowlistRow(entry: sections.allowlist.value![i]),
            ],
          const SizedBox(height: 16),
          const _AllowlistAddForm(),
        ],
      ),
    );
  }
}

/// بطاقة التسجيل العام — القيمة الغائبة (جدول/مفتاح غير مطبّق)
/// تظهر «—» بلا زر قلب (سلوك الويب حرفيًا).
class _RegistrationCard extends ConsumerStatefulWidget {
  const _RegistrationCard({required this.registration});

  final SectionState<bool> registration;

  @override
  ConsumerState<_RegistrationCard> createState() =>
      _RegistrationCardState();
}

class _RegistrationCardState extends ConsumerState<_RegistrationCard> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _toggle() async {
    final current = widget.registration.value;
    if (current == null) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .setRegistrationOpen(!current);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final registration = widget.registration;
    final valueText = switch (registration.section) {
      PanelSectionState.ready => registration.value == true
          ? l10n.platform_admin_registration_open
          : l10n.platform_admin_registration_closed,
      PanelSectionState.error => l10n.platform_admin_section_load_error,
      _ => l10n.platform_admin_revenue_unknown,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.platform_admin_registration_open_label,
                style: theme.textTheme.titleSmall,
              ),
            ),
            Text(valueText, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.platform_admin_registration_toggle_note,
          style: theme.textTheme.bodySmall,
        ),
        if (registration.isReady && registration.value != null) ...[
          const SizedBox(height: 10),
          AppButton(
            label: registration.value == true
                ? l10n.platform_admin_registration_close_action
                : l10n.platform_admin_registration_open_action,
            variant: AppButtonVariant.soft,
            loading: _busy,
            onPressed: _busy ? null : _toggle,
          ),
        ],
        if (_failed) ...[
          const SizedBox(height: 8),
          FormError(message: l10n.platform_admin_action_error),
        ],
      ],
    );
  }
}

class _AllowlistRow extends ConsumerWidget {
  const _AllowlistRow({required this.entry});

  final AllowlistEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    final title = entry.email ?? entry.phone ?? '';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (entry.email != null && entry.phone != null)
                Text(entry.phone!, style: theme.textTheme.bodySmall),
              if (entry.note != null && entry.note!.isNotEmpty)
                Text(entry.note!, style: theme.textTheme.bodySmall),
              Text(
                '${l10n.platform_admin_allowlist_added_at}: '
                '${formatAdminDate(entry.createdAt)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        AppButton(
          label: l10n.platform_admin_allowlist_remove,
          variant: AppButtonVariant.ghost,
          onPressed: () => vm.removeAllowlistEntry(entry.id),
        ),
      ],
    );
  }
}

class _AllowlistAddForm extends ConsumerStatefulWidget {
  const _AllowlistAddForm();

  @override
  ConsumerState<_AllowlistAddForm> createState() =>
      _AllowlistAddFormState();
}

class _AllowlistAddFormState extends ConsumerState<_AllowlistAddForm> {
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim();
    final phone = _phone.text.trim();
    if (email.isEmpty && phone.isEmpty) {
      setState(
        () => _error = l10n.platform_admin_allowlist_contact_required,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .addAllowlistEntry(
          email: email,
          phone: phone,
          note: _note.text.trim(),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _email.clear();
      _phone.clear();
      _note.clear();
    } else {
      setState(() => _error = l10n.platform_admin_action_error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: l10n.platform_admin_allowlist_email_label,
          controller: _email,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_allowlist_phone_label,
          controller: _phone,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: l10n.platform_admin_allowlist_note_label,
          controller: _note,
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          FormError(message: _error!),
        ],
        const SizedBox(height: 12),
        AppButton(
          label: l10n.platform_admin_allowlist_add,
          loading: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}
