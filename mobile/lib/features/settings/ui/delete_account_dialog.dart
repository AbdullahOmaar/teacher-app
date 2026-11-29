import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/settings/ui/delete_account_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ترجمة خطأ الحذف لعرضه — مفاتيح الحذف من ملحق v2.2؛ وأي خطأ
/// آخر يمرّ عبر `localizeAppError` كالمعتاد.
/// (مفتاح `settings_delete_account_password_empty` بلا مقابل في
/// الملحق — دفاعي فقط، والحوار يمنع الإرسال بكلمة فارغة أصلًا.)
String deleteAccountErrorMessage(AppLocalizations l10n, AppError error) {
  return switch (error.arbKey) {
    'settings_delete_account_demo_blocked' =>
      l10n.settings_delete_account_demo_blocked,
    'settings_delete_account_mismatch' =>
      l10n.settings_delete_account_mismatch,
    'settings_delete_account_already_deleted' =>
      l10n.settings_delete_account_already_deleted,
    'settings_delete_account_no_profile' =>
      l10n.settings_delete_account_no_profile,
    'settings_delete_account_not_authenticated' =>
      l10n.settings_delete_account_not_authenticated,
    'settings_delete_account_bad_report' =>
      l10n.settings_delete_account_bad_report,
    'settings_delete_account_failed' =>
      l10n.settings_delete_account_failed,
    _ => localizeAppError(l10n, error),
  };
}

/// حوار حذف الحساب — التأكيد المزدوج الإلزامي (عقود §8-4):
/// زر مسلّح ← كتابة بريد الحساب كاملاً + كلمة السر ← تأكيد نهائي.
/// النصوص من مفاتيح ARB (ملحق v2.2)؛ وتلميح النسخة الاحتياطية
/// يربط لشاشة `/backup` (عقد v2.3 بند 8 — الرابط يُفعَّل عند بناء
/// الشاشة).
/// بعد النجاح: رسالة تأكيد + انتقال لصفحة الدخول (الجلسة مقطوعة
/// خادميًا أصلاً — كما في `DeleteAccountCard.tsx`).
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({this.onOpenBackup, super.key});

  /// فتح شاشة النسخ الاحتياطي من تلميح النسخة (يغلق الحوار أولًا).
  final VoidCallback? onOpenBackup;

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState
    extends ConsumerState<DeleteAccountDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _canConfirm = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    final canConfirm = _emailController.text.trim().isNotEmpty &&
        _passwordController.text.isNotEmpty;
    if (canConfirm != _canConfirm) {
      setState(() => _canConfirm = canConfirm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(deleteAccountViewModelProvider);
    final viewModel = ref.read(deleteAccountViewModelProvider.notifier);

    return AlertDialog(
      title: Text(l10n.settings_delete_account_title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.done) ...[
              Text(
                l10n.settings_delete_account_done,
              ),
            ] else if (!state.armed) ...[
              Text(
                l10n.settings_delete_account_body,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.settings_delete_account_backup_hint,
              ),
              if (widget.onOpenBackup != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: widget.onOpenBackup,
                    child: Text(l10n.settings_delete_account_backup_link),
                  ),
                ),
            ] else ...[
              Text(
                l10n.settings_delete_account_armed_note,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: l10n.settings_delete_account_confirm_email_label,
                controller: _emailController,
                hint: l10n.settings_delete_account_confirm_email_placeholder,
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) => _onFieldChanged(),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: l10n.settings_delete_account_password_label,
                controller: _passwordController,
                hint: l10n.settings_delete_account_password_placeholder,
                obscureText: true,
                onChanged: (_) => _onFieldChanged(),
              ),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 12),
              FormError(
                message: deleteAccountErrorMessage(l10n, state.error!),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (state.done)
          AppButton(
            label: l10n.settings_delete_account_done_action,
            onPressed: () => context.go('/login'),
          )
        else if (!state.armed) ...[
          TextButton(
            onPressed: () => context.pop(),
            child: Text(l10n.settings_cancel),
          ),
          AppButton(
            label: l10n.settings_delete_account_start,
            variant: AppButtonVariant.danger,
            onPressed: viewModel.arm,
          ),
        ] else ...[
          TextButton(
            onPressed: state.busy ? null : viewModel.disarm,
            child: Text(l10n.settings_cancel),
          ),
          AppButton(
            label: state.busy
                ? l10n.settings_delete_account_deleting
                : l10n.settings_delete_account_confirm,
            variant: AppButtonVariant.danger,
            loading: state.busy,
            onPressed: _canConfirm && !state.busy
                ? () => viewModel.confirm(
                      password: _passwordController.text,
                      confirmationEmail: _emailController.text,
                    )
                : null,
          ),
        ],
      ],
    );
  }
}
