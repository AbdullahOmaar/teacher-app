import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/auth/ui/code_entry.dart';
import 'package:mister/features/auth/ui/reset_password_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة تعيين كلمة مرور جديدة داخل جلسة استعادة — مرآة
/// `ResetPasswordPage` في الويب: الجلسة تصل بكود استعادة يُدخَل
/// هنا (المسار الأساسي) أو برابط إيميل ملصوق، وبوجودها نموذج
/// كلمة جديدة ثم نجاح ومتابعة للتطبيق. بلا جلسة: طلب الكود نفسه
/// (بريد + إرسال) ثم إدخاله — مكتفية ذاتيًا كالويب.
/// قناة واتساب في الويب خلف علم بناء مطفأ افتراضيًا، وفي فلاتر
/// خلف FeatureFlags.whatsappOtp المطفأ — لا سطح لها هنا حتى
/// بوابة التفعيل (طبقة البيانات جاهزة، الواجهة بند تفعيل).
/// بلا عميل مهيأ (بناء دخاني) ملاحظة «غير مربوط» المصممة وتعطيل
/// الإرسال — نمط شاشة الدخول، لا خطأ خام أبدًا.
class ResetPasswordView extends ConsumerStatefulWidget {
  const ResetPasswordView({
    this.carriedEmail = '',
    this.linkError = false,
    super.key,
  });

  /// بريد محمول من «نسيت كلمة المرور» في الدخول — الكود طُلب
  /// هناك أصلًا فتُفتح خطوة إدخاله مباشرة على هذا البريد.
  final String carriedEmail;

  /// هبوط من رابط قديم منتهٍ/مستخدم يحمل خطأً صريحًا.
  final bool linkError;

  @override
  ConsumerState<ResetPasswordView> createState() => _ResetPasswordViewState();
}

class _ResetPasswordViewState extends ConsumerState<ResetPasswordView> {
  final _email = TextEditingController();
  final _link = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  ResetPasswordArgs get _args =>
      (email: widget.carriedEmail, linkError: widget.linkError);

  @override
  void initState() {
    super.initState();
    _email.text = widget.carriedEmail;
  }

  @override
  void dispose() {
    _email.dispose();
    _link.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(resetPasswordViewModelProvider(_args));
    final vm = ref.read(resetPasswordViewModelProvider(_args).notifier);
    final configured = ref.watch(supabaseConfiguredProvider);
    final busy = state.busy || !configured;
    final errorMessage =
        state.error == null ? null : localizeAppError(l10n, state.error!);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 56, 24, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _ResetLogo()),
                  const SizedBox(height: 16),
                  Text(
                    l10n.auth_reset_title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  AppCard(
                    child: switch (state.phase) {
                      ResetPasswordPhase.preparing => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            l10n.auth_preparing_page,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.muted,
                            ),
                          ),
                        ),
                      ResetPasswordPhase.done => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: colors.soft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                l10n.auth_reset_success,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.6,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            AppButton(
                              label: l10n.auth_continue_to_app,
                              full: true,
                              icon: Icons.check,
                              onPressed: () => context.go('/home'),
                            ),
                          ],
                        ),
                      ResetPasswordPhase.enterCode => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            CodeEntry(
                              email: state.email,
                              hint: l10n.auth_recovery_code_sent_notice,
                              verifyLabel: l10n.auth_verify_recovery_code,
                              busy: busy,
                              errorMessage: errorMessage,
                              onVerify: vm.verifyCode,
                              onResend: vm.resendCode,
                              onBack: vm.backToRequest,
                              backLabel: l10n.auth_change_email,
                            ),
                            const SizedBox(height: 16),
                            Divider(color: colors.border, height: 1),
                            const SizedBox(height: 16),
                            AppTextField(
                              label: l10n.auth_recovery_link_paste_hint,
                              controller: _link,
                              textDirection: TextDirection.ltr,
                              enabled: !busy,
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 8),
                            AppButton(
                              label: l10n.auth_recovery_link_paste_cta,
                              full: true,
                              loading: state.busy,
                              onPressed: busy || _link.text.trim().isEmpty
                                  ? null
                                  : () => vm.adoptPastedLink(_link.text),
                            ),
                          ],
                        ),
                      ResetPasswordPhase.requestCode => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (state.linkError) ...[
                              FormError(message: l10n.auth_reset_link_invalid),
                              const SizedBox(height: 12),
                            ],
                            if (errorMessage != null) ...[
                              FormError(message: errorMessage),
                              const SizedBox(height: 12),
                            ],
                            Text(
                              l10n.auth_reset_code_intro,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.6,
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 16),
                            AppTextField(
                              label: l10n.auth_email_label,
                              controller: _email,
                              hint: 'you@example.com',
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              enabled: !busy,
                            ),
                            const SizedBox(height: 16),
                            AppButton(
                              label: state.busy
                                  ? l10n.auth_sending
                                  : l10n.auth_send_reset_code,
                              full: true,
                              loading: state.busy,
                              icon: Icons.send,
                              onPressed: busy
                                  ? null
                                  : () => vm.requestCode(_email.text),
                            ),
                            const SizedBox(height: 8),
                            AppButton(
                              label: l10n.auth_back_to_sign_in,
                              variant: AppButtonVariant.ghost,
                              full: true,
                              onPressed: () => context.go('/login'),
                            ),
                          ],
                        ),
                      ResetPasswordPhase.setPassword => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (errorMessage != null) ...[
                              FormError(message: errorMessage),
                              const SizedBox(height: 12),
                            ],
                            AppTextField(
                              label: l10n.auth_new_password_label,
                              controller: _password,
                              hint: l10n.auth_password_placeholder,
                              obscureText: true,
                              textDirection: TextDirection.ltr,
                              enabled: !busy,
                            ),
                            const SizedBox(height: 16),
                            AppTextField(
                              label: l10n.auth_password_confirm_label,
                              controller: _confirm,
                              hint: '••••••••',
                              obscureText: true,
                              textDirection: TextDirection.ltr,
                              enabled: !busy,
                            ),
                            const SizedBox(height: 16),
                            AppButton(
                              label: state.busy
                                  ? l10n.auth_saving
                                  : l10n.auth_save_password,
                              full: true,
                              loading: state.busy,
                              icon: Icons.check,
                              onPressed: busy
                                  ? null
                                  : () => vm.savePassword(
                                        password: _password.text,
                                        confirm: _confirm.text,
                                      ),
                            ),
                          ],
                        ),
                    },
                  ),
                  if (!configured) ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.auth_not_configured_note,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colors.muted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شعار صفحة الاستعادة — نظير `ResetPasswordPage.tsx`: أيقونة دُفّي
/// `src/assets/mascot/icon.webp` بمقاس ٨٤ وزوايا ٢٢ وظل البطاقة،
/// بدل علامة `AppLogo` النصية (الويب يستخدم الأيقونة نفسها).
class _ResetLogo extends StatelessWidget {
  const _ResetLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/mascot/icon.webp',
        width: 84,
        height: 84,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
    );
  }
}
