import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/domain/auth_validation.dart';

/// حالة شاشة الدخول/إنشاء الحساب — قيم الحقول حالة View
/// (controllers)، والفيوموديل يملك الأوامر وحالاتها (نمط
/// StudentForm). [pendingConfirmEmail] غير null = شاشة كود
/// التأكيد معروضة بدل النموذج (مرآة `pendingConfirmEmail` في
/// الويب — التبويبات تختفي عندها).
import 'package:mister/features/auth/data/google_provider_gate.dart';
import 'package:mister/features/auth/domain/login_throttle.dart';

/// حالة شاشة الدخول — قيم الحقول حالة View (controllers)، والفيوموديل
/// يملك أوامر الدخول/الاستعادة/جوجل وحالاتها (نمط StudentForm).
class LoginState {
  const LoginState({
    this.submitting = false,
    this.error,
    this.resetSending = false,
    this.pendingConfirmEmail,
    this.pendingDisplayName = '',
    this.pendingPhone,
    this.throttledSeconds,
    this.showCodeCta = false,
    this.googleBusy = false,
  });

  final bool submitting;

  /// خطأ الدخول/الإنشاء الأخير — الـView تترجمه بمفتاحه (عقود §5).
  final AppError? error;
  final bool resetSending;

  /// بريد بانتظار كود التأكيد — شاشة الكود معروضة له.
  final String? pendingConfirmEmail;

  /// اسم/هاتف نموذج الإنشاء — عقد ما بعد التسجيل بعد تأكيد
  /// الكود يحتاجهما (مرآة حالة النموذج في الويب). فارغان في
  /// مسار «بريد غير مؤكد» من الدخول فتستكمل شاشة الإكمال.
  final String pendingDisplayName;
  final String? pendingPhone;

  /// ثواني قفل الخنق المتبقية عند آخر محاولة محجوبة (مرآة
  /// `errLoginThrottled` في الويب) — الـView تعرضها بصيغة الجمع.
  final int? throttledSeconds;

  /// إظهار زر «إدخال كود التأكيد» بعد خطأ «بريد غير مؤكد» فقط
  /// (3A-904 — مرآة `showCodeCta` في الويب). الشاشة نفسها في
  /// PR إنشاء الحساب (#389 عند QA) — هنا نقطة الربط.
  final bool showCodeCta;

  final bool googleBusy;

  LoginState copyWith({
    bool? submitting,
    AppError? error,
    bool clearError = false,
    bool? resetSending,
    String? pendingConfirmEmail,
    bool clearPendingConfirm = false,
    String? pendingDisplayName,
    String? pendingPhone,
    int? throttledSeconds,
    bool clearThrottled = false,
    bool? showCodeCta,
    bool? googleBusy,
  }) {
    return LoginState(
      submitting: submitting ?? this.submitting,
      error: clearError ? null : (error ?? this.error),
      resetSending: resetSending ?? this.resetSending,
      pendingConfirmEmail: clearPendingConfirm
          ? null
          : (pendingConfirmEmail ?? this.pendingConfirmEmail),
      pendingDisplayName: pendingDisplayName ?? this.pendingDisplayName,
      pendingPhone: pendingPhone ?? this.pendingPhone,
      throttledSeconds:
          clearThrottled ? null : (throttledSeconds ?? this.throttledSeconds),
      showCodeCta: showCodeCta ?? this.showCodeCta,
      googleBusy: googleBusy ?? this.googleBusy,
    );
  }
}

/// بوابة الدخول بجوجل للواجهة — «جارٍ الفحص» حتى تحسم، ثم «متاح»
/// أو «غير متاح» (مرآة `useGoogleProviderGate`). بلا عميل مهيأ لا
/// فحص أصلًا: «غير متاح» والرسالة المصممة، بلا لمس سلسلة المصادقة.
final googleGateProvider = FutureProvider<GoogleGateState>((ref) async {
  if (!ref.watch(supabaseConfiguredProvider)) {
    return GoogleGateState.unavailable;
  }
  return ref.watch(authRepositoryProvider).googleGateState();
});

/// فيوموديل الدخول وإنشاء الحساب — مرآة `LoginPage` في الويب:
/// دخول بالبريد وكلمة السر، إنشاء حساب ببوابة دعوة + كود تأكيد
/// عند تفعيله، واستعادة كلمة السر بالبريد، وبوابة جوجل. حلّ @handle
/// لبريد غير موجود في طبقة المصادقة أصلًا فلا سطح له هنا.
class LoginViewModel extends Notifier<LoginState> {
  @override
  LoginState build() => const LoginState();

  /// تسجيل الدخول — true عند النجاح (الملاحة على الـView/الحارس).
  /// خنق العميل (F2 — مرآة الويب): القفل التصاعدي لنفس البريد على
  /// هذا الجهاز يُفحص قبل أي نداء شبكة، وكل فشل يُسجَّل، والنجاح
  /// يصفّر العدّاد.
  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    final throttle = ref.read(loginThrottleStoreProvider);
    final nowMs = ref.read(nowProvider)().millisecondsSinceEpoch;
    final waitSec = loginThrottleWaitSeconds(
      await throttle.stateFor(email, nowMs),
      nowMs,
    );
    if (waitSec > 0) {
      state = state.copyWith(
        clearError: true,
        throttledSeconds: waitSec,
        showCodeCta: false,
      );
      return false;
    }
    state = state.copyWith(
      submitting: true,
      clearError: true,
      clearThrottled: true,
      showCodeCta: false,
    );
    try {
      await ref.read(authRepositoryProvider).signInWithEmail(
            email: email.trim(),
            password: password,
          );
      await throttle.clear(email);
      state = state.copyWith(submitting: false);
      return true;
    } on AppError catch (e) {
      await throttle.saveFailure(
        email,
        ref.read(nowProvider)().millisecondsSinceEpoch,
      );
      state = state.copyWith(
        submitting: false,
        error: e,
        // بريد غير مؤكد ليس طريقاً مسدوداً (3A-904): زر يفتح شاشة
        // إدخال كود التأكيد لنفس البريد.
        showCodeCta: e.arbKey == 'auth_email_not_confirmed',
      );
      return false;
    } catch (_) {
      await throttle.saveFailure(
        email,
        ref.read(nowProvider)().millisecondsSinceEpoch,
      );
      state = state.copyWith(
        submitting: false,
        error: AppError.unknown(),
      );
      return false;
    }
  }

  /// إنشاء حساب — التحقق بترتيب الويب حرفيًا (اسم ← بريد ←
  /// طول كلمة السر ← تطابقها) قبل أي نداء؛ اسم المستخدم مقفول
  /// في النموذج (يُولّد بعد التفعيل — MR-D121) فلا فحص له.
  /// يرجع النتيجة أو null عند خطأ معروض في الحالة.
  Future<SignUpOutcome?> signUp({
    required String displayName,
    String? phone,
    required String email,
    required String password,
    required String passwordConfirm,
  }) async {
    AppError? validation;
    if (displayName.trim().isEmpty) {
      validation = const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'auth_name_required',
      );
    } else {
      final emailKey = validateEmailFieldKey(email);
      if (emailKey != null) {
        validation = AppError(kind: AppErrorKind.validation, arbKey: emailKey);
      } else if (password.length < 8) {
        validation = const AppError(
          kind: AppErrorKind.validation,
          arbKey: 'auth_password_too_short',
        );
      } else if (password != passwordConfirm) {
        validation = const AppError(
          kind: AppErrorKind.validation,
          arbKey: 'auth_password_mismatch',
        );
      }
    }
    if (validation != null) {
      state = state.copyWith(error: validation);
      return null;
    }
    state = state.copyWith(submitting: true, clearError: true);
    try {
      final outcome = await ref.read(authRepositoryProvider).signUpWithEmail(
            email: email.trim(),
            password: password,
            displayName: displayName.trim(),
            phone: (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
          );
      state = state.copyWith(
        submitting: false,
        pendingConfirmEmail:
            outcome == SignUpOutcome.needsCode ? email.trim() : null,
        clearPendingConfirm: outcome == SignUpOutcome.entered,
        pendingDisplayName: displayName.trim(),
        pendingPhone: (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
      );
      return outcome;
    } on AppError catch (e) {
      state = state.copyWith(submitting: false, error: e);
      return null;
    } catch (_) {
      state = state.copyWith(
        submitting: false,
        error: const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'auth_sign_up_failed',
        ),
      );
      return null;
    }
  }

  /// فتح شاشة كود التأكيد لبريد غير مؤكّد من مسار الدخول —
  /// بلا اسم معروض فإنشاء الملف لشاشة الإكمال (مرآة الويب).
  void openCodeEntry(String email) {
    state = state.copyWith(
      pendingConfirmEmail: email.trim(),
      pendingDisplayName: '',
      clearError: true,
    );
  }

  /// الرجوع من شاشة الكود لتعديل البريد/النموذج.
  void closeCodeEntry() {
    state = state.copyWith(clearPendingConfirm: true, clearError: true);
  }

  Future<bool> confirmCode(String code) => _runCodeAction(
        'auth_err_otp_invalid',
        (repo, email) => repo.confirmSignUpCode(
          email: email,
          code: code,
          displayName: state.pendingDisplayName,
          phone: state.pendingPhone,
        ),
      );

  Future<bool> resendCode() => _runCodeAction(
        'auth_resend_failed',
        (repo, email) => repo.resendSignUpConfirmation(email),
      );

  Future<bool> _runCodeAction(
    String fallbackKey,
    Future<void> Function(AuthRepository repo, String email) action,
  ) async {
    final email = state.pendingConfirmEmail;
    if (email == null || state.submitting) return false;
    state = state.copyWith(submitting: true, clearError: true);
    try {
      await action(ref.read(authRepositoryProvider), email);
      state = state.copyWith(submitting: false);
      return true;
    } on AppError catch (error) {
      state = state.copyWith(submitting: false, error: error);
      return false;
    } catch (_) {
      state = state.copyWith(
        submitting: false,
        error: AppError(kind: AppErrorKind.unknown, arbKey: fallbackKey),
      );
      return false;
    }
  }

  /// الدخول بجوجل (3A-931): النجاح يفتح المتصفح الخارجي فلا تُصفّى
  /// حالة الانتظار فورًا (الصفحة تُترك) — والفشل قبل التحويل يظهر
  /// برسالة مصممة وتتصفّر الحالة فيبقى المسار قابلًا للمحاولة.
  Future<void> signInWithGoogle() async {
    state = state.copyWith(
      googleBusy: true,
      clearError: true,
      clearThrottled: true,
    );
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } on AppError catch (e) {
      state = state.copyWith(googleBusy: false, error: e);
    } catch (_) {
      state = state.copyWith(
        googleBusy: false,
        error: const AppError(
          kind: AppErrorKind.auth,
          arbKey: 'auth_err_google_failed',
        ),
      );
    }
  }

  /// ضغط زر كود التأكيد: يخفي الزر والخطأ (مرآة الويب) — فتح شاشة
  /// الكود نفسها نقطة ربط PR إنشاء الحساب (#389).
  void dismissCodeCta() {
    state = state.copyWith(showCodeCta: false, clearError: true);
  }

  /// إرسال رسالة استعادة كلمة السر — يعيد AppError عند الفشل
  /// وnull عند النجاح (الرد محايد خادميًا كما في الويب).
  Future<AppError?> sendPasswordReset(String email) async {
    state = state.copyWith(resetSending: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .requestPasswordResetEmail(email.trim());
      state = state.copyWith(resetSending: false);
      return null;
    } on AppError catch (e) {
      state = state.copyWith(resetSending: false);
      return e;
    } catch (_) {
      state = state.copyWith(resetSending: false);
      return AppError.unknown();
    }
  }
}

final loginViewModelProvider =
    NotifierProvider<LoginViewModel, LoginState>(LoginViewModel.new);
