import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/settings/ui/advanced_settings_view.dart'
    show deleteEntryVisibleProvider;
import 'package:mister/features/settings/ui/delete_account_dialog.dart'
    show deleteAccountErrorMessage;
import 'package:mister/features/settings/ui/delete_account_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// صفحة «حذف الحساب» — مرآة مسار الويب `/settings/delete-account`
/// (`DeleteAccountPage` + `DeleteAccountCard` في `CardPages.tsx` و
/// `DeleteAccountCard.tsx`): نفس الكارت ونفس التدفق، بس صفحة مستقلة
/// بدل حوار. الويب بيوصلها من «منطقة الخطر» في «إعدادات متقدمة».
///
/// التدفق زي الويب حرفيًا: زر مسلّح ← كتابة بريد الحساب كاملًا +
/// كلمة السر ← تأكيد نهائي. الشروط: مساحة مالك + بريد غير تجريبي.
class SettingsDeleteAccountView extends ConsumerStatefulWidget {
  const SettingsDeleteAccountView({super.key});

  @override
  ConsumerState<SettingsDeleteAccountView> createState() =>
      _SettingsDeleteAccountViewState();
}

class _SettingsDeleteAccountViewState
    extends ConsumerState<SettingsDeleteAccountView> {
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
    final visible = ref.watch(deleteEntryVisibleProvider);
    return Scaffold(
      body: SafeArea(
        child: visible.when(
          loading: () => const LoadingState(),
          error: (_, __) => _OwnerOnly(title: l10n.settings_delete_account_title),
          data: (isOwner) => isOwner
              ? _content(context, l10n)
              : _OwnerOnly(title: l10n.settings_delete_account_title),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final state = ref.watch(deleteAccountViewModelProvider);
    final viewModel = ref.read(deleteAccountViewModelProvider.notifier);

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.delete_outline, size: 20, color: colors.badText),
              const SizedBox(width: 6),
              Expanded(
                child: PageToolBar(title: l10n.settings_delete_account_title),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.delete_forever_outlined,
                      size: 22,
                      color: colors.badText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.settings_delete_account_title,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.settings_delete_account_body,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.muted),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.settings_delete_account_backup_hint,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.muted),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () => context.push('/backup'),
                    child: Text(l10n.settings_delete_account_backup_link),
                  ),
                ),
                const SizedBox(height: 8),
                if (state.done) ...[
                  Text(l10n.settings_delete_account_done),
                  const SizedBox(height: 16),
                  AppButton(
                    label: l10n.settings_delete_account_done_action,
                    onPressed: () => context.go('/login'),
                  ),
                ] else if (!state.armed) ...[
                  AppButton(
                    label: l10n.settings_delete_account_start,
                    variant: AppButtonVariant.danger,
                    icon: Icons.delete_outline,
                    full: true,
                    onPressed: viewModel.arm,
                  ),
                ] else ...[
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
                  const SizedBox(height: 12),
                  Text(
                    l10n.settings_delete_account_armed_note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.badText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (state.error != null) ...[
                    const SizedBox(height: 12),
                    FormError(
                      message:
                          deleteAccountErrorMessage(l10n, state.error!),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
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
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextButton(
                          onPressed: state.busy ? null : viewModel.disarm,
                          child: Text(l10n.settings_cancel),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة «للمالك فقط» — نظير `OwnerOnlyCard` في الويب.
class _OwnerOnly extends StatelessWidget {
  const _OwnerOnly({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageToolBar(title: title),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: EmptyState(
                icon: Icons.lock_outline,
                title: l10n.settings_plan_owner_only_title,
                hint: l10n.settings_plan_owner_only_body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
