import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/google_provider_gate.dart';
import 'package:mister/features/auth/domain/login_throttle.dart';

/// حالة شاشة الدخول — قيم الحقول حالة View (controllers)، والفيوموديل
/// يملك أوامر الدخول/الاستعادة/جوجل وحالاتها (نمط StudentForm).
class LoginState {
  const LoginState({
    this.submitting = false,
    this.error,
    this.resetSending = false,
    this.throttledSeconds,
    this.showCodeCta = false,
    this.googleBusy = false,
  });

  final bool submitting;

  /// خطأ الدخول الأخير — الـView تترجمه بمفتاحه (عقود §5).
  final AppError? error;
  final bool resetSending;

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
    int? throttledSeconds,
    bool clearThrottled = false,
    bool? showCodeCta,
    bool? googleBusy,
  }) {
    return LoginState(
      submitting: submitting ?? this.submitting,
      error: clearError ? null : (error ?? this.error),
      resetSending: resetSending ?? this.resetSending,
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

/// فيوموديل الدخول (F1-T5) — الدخول بالبريد وكلمة السر عبر
/// AuthRepository (ادّعاء الدعوات المعلّقة داخله بعد النجاح)،
/// واختيار مساحة العمل يحله `currentTeacherIdProvider` في الشاشات
/// كما في بقية التطبيق. حلّ @handle لبريد غير موجود في طبقة
/// المصادقة أصلًا فلا سطح له هنا (لا اختراع قدرات).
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
            kind: AppErrorKind.auth, arbKey: 'auth_err_google_failed',),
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
