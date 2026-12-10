import 'package:flutter/material.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/l10n/app_localizations.dart';

/// كنترول تفعيل مدرس معلّق — مرآة `ActivateTeacherControl.tsx`:
/// زر يفتح اختيار الباقة (افتراضي تجربة Pro) وسببًا اختياريًا
/// وتأكيدًا/إلغاءً؛ الفشل يبقي النموذج مفتوحًا برسالة مصممة.
/// مشترك بين لوحة القيادة وصفحة إدارة المدرس كما في الويب.
class ActivateTeacherControl extends StatefulWidget {
  const ActivateTeacherControl({required this.onActivate, super.key});

  /// ينفّذ التفعيل ويرجع نجاحه.
  final Future<bool> Function(ActivationChoice choice, String reason)
  onActivate;

  @override
  State<ActivateTeacherControl> createState() => _ActivateTeacherControlState();
}

class _ActivateTeacherControlState extends State<ActivateTeacherControl> {
  bool _open = false;
  bool _saving = false;
  bool _failed = false;
  ActivationChoice _choice = ActivationChoice.proTrial;
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final ok = await widget.onActivate(_choice, _reason.text.trim());
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = !ok;
      if (ok) _open = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (!_open) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppButton(
          label: l10n.platform_admin_activate_short,
          onPressed: () => setState(() => _open = true),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
          onChanged: _saving
              ? null
              : (v) => setState(() => _choice = v ?? _choice),
        ),
        const SizedBox(height: 8),
        AppTextField(
          label: l10n.platform_admin_reason_activate_label,
          controller: _reason,
        ),
        if (_failed) ...[
          const SizedBox(height: 8),
          Text(
            l10n.platform_admin_action_error,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: l10n.platform_admin_activate_short,
                loading: _saving,
                onPressed: _saving ? null : _confirm,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton(
                label: l10n.platform_admin_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _open = false;
                        _failed = false;
                      }),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
