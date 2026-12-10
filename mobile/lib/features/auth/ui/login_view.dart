import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/theme/appearance_providers.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/auth/data/google_provider_gate.dart';
import 'package:mister/features/auth/domain/login_throttle.dart';
import 'package:mister/features/auth/ui/login_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة تسجيل الدخول (F1-T5) — بريد + كلمة سر عبر AuthRepository،
/// واستعادة كلمة السر بالبريد من نفس الشاشة. بعد النجاح: الوجهة
/// المطلوبة أصلًا (`from` من حارس الجلسة) أو الرئيسية؛ والحارس
/// نفسه يعيد التقييم عند حدث الجلسة فلا ملاحة مزدوجة.
/// بلا عميل مهيأ (بناء دخاني) تعرض الشاشة ملاحظة «غير مربوط»
/// المصممة ويُعطَّل الإرسال — لا خطأ خام (نمط الويب).
/// تفاصيل مطابقة الويب: تحقق صيغة بريد عربي قبل أي شبكة، خنق
/// محاولات تصاعدي لكل بريد على الجهاز، زر تبديل مظهر أعلى الشاشة،
/// زر «إدخال كود التأكيد» بعد خطأ بريد غير مؤكد (شاشة الكود في
/// PR إنشاء الحساب #389 — نقطة ربط)، وزر جوجل محكوم ببوابة إعداد
/// المزود (معطّل + رسالة مصممة عند غياب التفعيل). دخول الهاتف/
/// واتساب OTP غائب افتراضيًا خلف علمَي بناء مقفولين كما في الويب.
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

  String? _emailFieldError(AppLocalizations l10n, String email) {
    return switch (validateLoginEmail(email)) {
      LoginEmailError.required => l10n.auth_err_email_required,
      LoginEmailError.invalid => l10n.auth_auth_api_invalid_email,
      null => null,
    };
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim();
    setState(() {
      _emailError = _emailFieldError(l10n, email);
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

  Future<void> _forgotPassword() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _emailError = l10n.auth_email_required_for_resend);
      return;
    }
    final formatError = _emailFieldError(l10n, email);
    if (formatError != null) {
      setState(() => _emailError = formatError);
      return;
    }
    final error = await ref
        .read(loginViewModelProvider.notifier)
        .sendPasswordReset(email);
    if (!mounted) return;
    if (error != null) {
      showAppToast(context, localizeAppError(l10n, error));
    } else {
      showAppSuccessToast(context, l10n.auth_password_reset_sent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(loginViewModelProvider);
    final configured = ref.watch(supabaseConfiguredProvider);
    final googleGate = ref.watch(googleGateProvider).valueOrNull ??
        GoogleGateState.checking;
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            // زر تبديل المظهر في شاشة الدخول نفسها (مرآة الويب
            // 3A-384): أعلى الطرف، شمس في الداكن وقمر في الفاتح.
            PositionedDirectional(
              top: 4,
              end: 4,
              child: IconButton(
                icon: Icon(
                  brightness == Brightness.dark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
                tooltip: l10n.shell_toggle_theme,
                onPressed: () {
                  ref.read(themeModeProvider.notifier).state =
                      brightness == Brightness.dark
                          ? ThemeMode.light
                          : ThemeMode.dark;
                },
              ),
            ),
            Center(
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
                  if (state.throttledSeconds != null) ...[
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
                  // بريد غير مؤكد ليس طريقاً مسدوداً (3A-904): زر
                  // إدخال كود التأكيد يظهر بعد هذا الخطأ فقط. شاشة
                  // الكود نفسها في PR إنشاء الحساب (#389 عند QA) —
                  // نقطة ربط: عند دمجه يُفتح CodeEntry لنفس البريد
                  // بدل التوست المصمم هنا.
                  if (state.showCodeCta) ...[
                    const SizedBox(height: 8),
                    AppButton(
                      label: l10n.auth_enter_confirmation_code,
                      variant: AppButtonVariant.soft,
                      full: true,
                      onPressed: () {
                        ref
                            .read(loginViewModelProvider.notifier)
                            .dismissCodeCta();
                        showAppToast(
                          context,
                          l10n.auth_email_not_confirmed,
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding:
                            const EdgeInsetsDirectional.symmetric(
                          horizontal: 12,
                        ),
                        child: Text(
                          l10n.auth_or_divider,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colors.muted),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // زر جوجل محكوم ببوابة إعداد المزود: معطّل قبل
                  // الحسم وعند غياب التفعيل، والرسالة المصممة تحت
                  // الزر عند «غير متاح» — لا خطأ خام أبدًا.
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
          ],
        ),
      ),
    );
  }
}
