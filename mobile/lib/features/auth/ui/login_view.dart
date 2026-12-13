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
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/data/google_provider_gate.dart';
import 'package:mister/features/auth/ui/code_entry.dart';
import 'package:mister/features/auth/ui/handle_field.dart';
import 'package:mister/features/auth/ui/login_view_model.dart';
import 'package:mister/features/auth/ui/portal_entry_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

enum _AuthMode { signIn, signUp }

/// شاشة الدخول وإنشاء الحساب — مرآة `LoginPage` في الويب:
/// تبويبا «تسجيل الدخول/حساب جديد» (تختفي أثناء انتظار كود
/// التأكيد)، نموذج إنشاء كامل (اسم، موبايل اختياري، بريد، اسم
/// مستخدم مقفول بملاحظة توليد تلقائي MR-D121، كلمة سر وتأكيدها)،
/// وشاشة كود 6 أرقام بعدّاد إعادة إرسال. بعد النجاح: الوجهة
/// المطلوبة أصلًا (`from` من حارس الجلسة) أو الرئيسية.
/// بلا عميل مهيأ تعرض الشاشة ملاحظة «غير مربوط» المصممة
/// ويُعطَّل الإرسال — لا خطأ خام (نمط الويب).
class LoginView extends ConsumerStatefulWidget {
  const LoginView({super.key});

  @override
  ConsumerState<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends ConsumerState<LoginView> {
  _AuthMode _mode = _AuthMode.signIn;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _handle = TextEditingController();
  final _passwordConfirm = TextEditingController();
  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _phone.dispose();
    _handle.dispose();
    _passwordConfirm.dispose();
    super.dispose();
  }

  void _goHome() {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    context.go(
      from != null && from.startsWith('/') ? from : '/home',
    );
  }

  Future<void> _submitSignIn() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim();
    setState(() {
      _emailError = email.isEmpty ? l10n.auth_err_email_required : null;
      _passwordError =
          _password.text.isEmpty ? l10n.auth_err_password_required : null;
    });
    if (_emailError != null || _passwordError != null) return;
    if (validateEmailFieldKey(email) != null) {
      setState(() => _emailError = l10n.auth_auth_api_invalid_email);
      return;
    }
    final ok = await ref.read(loginViewModelProvider.notifier).signIn(
          email: email,
          password: _password.text,
        );
    if (!ok || !mounted) return;
    _goHome();
  }

  Future<void> _submitSignUp() async {
    final outcome = await ref.read(loginViewModelProvider.notifier).signUp(
          displayName: _name.text,
          phone: _phone.text,
          email: _email.text,
          password: _password.text,
          passwordConfirm: _passwordConfirm.text,
        );
    if (!mounted) return;
    if (outcome == SignUpOutcome.entered) {
      _goHome();
    } else if (outcome == SignUpOutcome.needsCode) {
      // كلمات السر تُمسح عند الانتقال لشاشة الكود (مرآة الويب).
      _password.clear();
      _passwordConfirm.clear();
    }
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
    final googleGate =
        ref.watch(googleGateProvider).valueOrNull ?? GoogleGateState.checking;
    final pendingEmail = state.pendingConfirmEmail;
    final enabled = configured && !state.submitting;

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
                    _mode == _AuthMode.signUp
                        ? l10n.auth_sign_up_subtitle
                        : l10n.auth_sign_in_subtitle,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: colors.muted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (pendingEmail != null)
                    CodeEntry(
                      email: pendingEmail,
                      hint: l10n.auth_email_code_sent_notice,
                      verifyLabel: l10n.auth_verify_code,
                      busy: state.submitting,
                      errorMessage: state.error == null
                          ? null
                          : localizeAppError(l10n, state.error!),
                      onVerify: (code) async {
                        final ok = await ref
                            .read(loginViewModelProvider.notifier)
                            .confirmCode(code);
                        if (ok && mounted) _goHome();
                      },
                      onResend:
                          ref.read(loginViewModelProvider.notifier).resendCode,
                      onBack: () => ref
                          .read(loginViewModelProvider.notifier)
                          .closeCodeEntry(),
                      backLabel: l10n.auth_change_email,
                    )
                  else ...[
                    _ModeTabs(
                      mode: _mode,
                      enabled: enabled,
                      onChanged: (mode) => setState(() => _mode = mode),
                    ),
                    const SizedBox(height: 20),
                    if (_mode == _AuthMode.signUp) ...[
                      AppTextField(
                        label: l10n.auth_teacher_name_label,
                        controller: _name,
                        hint: l10n.auth_teacher_name_placeholder,
                        enabled: enabled,
                      ),
                      const SizedBox(height: 16),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: AppTextField(
                          label: l10n.auth_phone_label,
                          controller: _phone,
                          hint: '01xxxxxxxxx',
                          keyboardType: TextInputType.phone,
                          enabled: enabled,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: AppTextField(
                        label: l10n.auth_email_label,
                        controller: _email,
                        error: _emailError,
                        keyboardType: TextInputType.emailAddress,
                        enabled: enabled,
                      ),
                    ),
                    if (_mode == _AuthMode.signUp) ...[
                      const SizedBox(height: 16),
                      HandleField(controller: _handle, disabled: true),
                    ],
                    const SizedBox(height: 16),
                    AppTextField(
                      label: l10n.auth_password_label,
                      controller: _password,
                      hint: l10n.auth_password_placeholder,
                      error: _passwordError,
                      obscureText: true,
                      enabled: enabled,
                    ),
                    if (_mode == _AuthMode.signUp) ...[
                      const SizedBox(height: 16),
                      AppTextField(
                        label: l10n.auth_password_confirm_label,
                        controller: _passwordConfirm,
                        obscureText: true,
                        enabled: enabled,
                      ),
                    ],
                    if (_mode == _AuthMode.signIn &&
                        state.throttledSeconds != null) ...[
                      const SizedBox(height: 16),
                      FormError(
                        message: l10n.auth_err_login_throttled(
                          state.throttledSeconds!,
                        ),
                      ),
                    ],
                    if (state.error != null) ...[
                      const SizedBox(height: 16),
                      FormError(
                        message: localizeAppError(l10n, state.error!),
                      ),
                      // بريد غير مؤكّد: زر إدخال كود التأكيد لنفس
                      // البريد (مرآة الويب) — لا طريق مسدود.
                      if (_mode == _AuthMode.signIn &&
                          state.error!.arbKey ==
                              'auth_email_not_confirmed') ...[
                        const SizedBox(height: 8),
                        AppButton(
                          label: l10n.auth_enter_confirmation_code,
                          variant: AppButtonVariant.soft,
                          full: true,
                          onPressed: enabled
                              ? () => ref
                                  .read(loginViewModelProvider.notifier)
                                  .openCodeEntry(_email.text)
                              : null,
                        ),
                      ],
                    ],
                    const SizedBox(height: 20),
                    if (_mode == _AuthMode.signIn) ...[
                      AppButton(
                        // مفتاح ثابت للتستات: نص «دخول» بقى موجود في
                        // تبويب الدخول كمان فالبحث بالنص ملتبس.
                        key: const Key('login-submit'),
                        label: state.submitting
                            ? l10n.auth_signing_in
                            : l10n.auth_sign_in_submit,
                        full: true,
                        loading: state.submitting,
                        onPressed: enabled ? _submitSignIn : null,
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
                    ] else ...[
                      AppButton(
                        label: state.submitting
                            ? l10n.auth_creating_account
                            : l10n.auth_create_account,
                        full: true,
                        loading: state.submitting,
                        onPressed: enabled ? _submitSignUp : null,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.auth_sign_up_note,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: colors.muted),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  // مدخل ولي الأمر/الطالب (مزامنة 2026-12-10): رابط
                  // موقّع أو حساب — الأسطح قائمة، ده طريق الوصول.
                  AppButton(
                    label: l10n.auth_portal_entry,
                    variant: AppButtonVariant.soft,
                    full: true,
                    onPressed: () => showPortalEntrySheet(context),
                  ),
                  // زر جوجل محكوم ببوابة إعداد المزود: معطّل قبل الحسم
                  // وعند غياب التفعيل، والرسالة المصممة تحت الزر عند
                  // «غير متاح» — لا خطأ خام أبدًا.
                  AppButton(
                    label: state.googleBusy
                        ? l10n.auth_google_redirecting
                        : l10n.auth_google_cta,
                    variant: AppButtonVariant.ghost,
                    full: true,
                    loading: state.googleBusy,
                    onPressed: configured &&
                            !state.googleBusy &&
                            !state.submitting &&
                            googleGate == GoogleGateState.enabled
                        ? () => ref
                            .read(loginViewModelProvider.notifier)
                            .signInWithGoogle()
                        : null,
                  ),
                  if (googleGate == GoogleGateState.unavailable) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.auth_err_google_not_enabled,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colors.muted),
                      textAlign: TextAlign.center,
                    ),
                  ],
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

/// تبويبا الدخول/إنشاء الحساب — حاوية ناعمة وبطاقة مختارة
/// (مرآة تبويبات `LoginPage` في الويب).
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.mode,
    required this.enabled,
    required this.onChanged,
  });

  final _AuthMode mode;
  final bool enabled;
  final ValueChanged<_AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    Widget tab(_AuthMode value, String label) {
      final selected = mode == value;
      return Expanded(
        child: Material(
          color: selected ? colors.card : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: enabled ? () => onChanged(value) : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.primaryDark : colors.muted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab(_AuthMode.signIn, l10n.auth_sign_in_tab),
          tab(_AuthMode.signUp, l10n.auth_sign_up_tab),
        ],
      ),
    );
  }
}
