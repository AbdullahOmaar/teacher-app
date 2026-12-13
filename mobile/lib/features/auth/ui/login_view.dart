import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/auth/domain/recovery_link.dart';
import 'package:mister/features/auth/ui/login_view_model.dart';
import 'package:mister/features/auth/ui/portal_entry_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة تسجيل الدخول (F1-T5) — بريد + كلمة سر عبر AuthRepository،
/// واستعادة كلمة السر بالبريد من نفس الشاشة. بعد النجاح: الوجهة
/// المطلوبة أصلًا (`from` من حارس الجلسة) أو الرئيسية؛ والحارس
/// نفسه يعيد التقييم عند حدث الجلسة فلا ملاحة مزدوجة.
/// بلا عميل مهيأ (بناء دخاني) تعرض الشاشة ملاحظة «غير مربوط»
/// المصممة ويُعطَّل الإرسال — لا خطأ خام (نمط الويب).
class LoginView extends ConsumerStatefulWidget {
  const LoginView({super.key});

  @override
  ConsumerState<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends ConsumerState<LoginView> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim();
    setState(() {
      _emailError = email.isEmpty ? l10n.auth_err_email_required : null;
      _passwordError =
          _password.text.isEmpty ? l10n.auth_err_password_required : null;
    });
    if (_emailError != null || _passwordError != null) return;
    final ok = await ref.read(loginViewModelProvider.notifier).signIn(
          email: email,
          password: _password.text,
        );
    if (!ok || !mounted) return;
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    context.go(
      from != null && from.startsWith('/') ? from : '/home',
    );
  }

  /// «نسيت كلمة المرور» — مرآة handleForgot في الويب: فحص البريد
  /// بالعربية، إرسال الكود (الرد محايد)، ثم الانتقال لشاشة
  /// الاستعادة بالبريد محمولًا في الحالتين لإدخال الكود هناك.
  Future<void> _forgotPassword() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _emailError = l10n.auth_email_required_for_resend);
      return;
    }
    if (validateEmailFieldKey(email) != null) {
      setState(() => _emailError = l10n.auth_auth_api_invalid_email);
      return;
    }
    setState(() => _emailError = null);
    final error = await ref
        .read(loginViewModelProvider.notifier)
        .sendPasswordReset(email);
    if (!mounted) return;
    if (error != null) {
      showAppToast(context, localizeAppError(l10n, error));
    } else {
      context.go(
        Uri(
          path: '/reset-password',
          queryParameters: {'email': email},
        ).toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(loginViewModelProvider);
    final configured = ref.watch(supabaseConfiguredProvider);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.fromSTEB(24, 24, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AppLogo(size: 64)),
                  const SizedBox(height: 16),
                  Text(
                    l10n.auth_app_title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.auth_sign_in_subtitle,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: colors.muted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: l10n.auth_email_label,
                    controller: _email,
                    error: _emailError,
                    keyboardType: TextInputType.emailAddress,
                    enabled: configured && !state.submitting,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: l10n.auth_password_label,
                    controller: _password,
                    hint: l10n.auth_password_placeholder,
                    error: _passwordError,
                    obscureText: true,
                    enabled: configured && !state.submitting,
                  ),
                  if (state.error != null) ...[
                    const SizedBox(height: 16),
                    FormError(
                      message: localizeAppError(l10n, state.error!),
                    ),
                  ],
                  const SizedBox(height: 20),
                  AppButton(
                    label: state.submitting
                        ? l10n.auth_signing_in
                        : l10n.auth_sign_in_submit,
                    full: true,
                    loading: state.submitting,
                    onPressed:
                        configured && !state.submitting ? _submit : null,
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: l10n.auth_forgot_password_link,
                    variant: AppButtonVariant.ghost,
                    full: true,
                    loading: state.resetSending,
                    onPressed: configured && !state.resetSending
                        ? _forgotPassword
                        : null,
                  ),
                  const SizedBox(height: 8),
                  // مدخل ولي الأمر/الطالب (مزامنة 2026-12-10): رابط
                  // موقّع أو حساب — الأسطح قائمة، ده طريق الوصول.
                  AppButton(
                    label: l10n.auth_portal_entry,
                    variant: AppButtonVariant.soft,
                    full: true,
                    onPressed: () => showPortalEntrySheet(context),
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
