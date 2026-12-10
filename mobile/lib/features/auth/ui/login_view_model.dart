import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';

/// حالة شاشة الدخول — قيم الحقول حالة View (controllers)، والفيوموديل
/// يملك أمرَي الدخول وإرسال الاستعادة وحالتيهما (نمط StudentForm).
class LoginState {
  const LoginState({
    this.submitting = false,
    this.error,
    this.resetSending = false,
    this.demoSubmitting = false,
  });

  final bool submitting;

  /// خطأ الدخول الأخير — الـView تترجمه بمفتاحه (عقود §5).
  final AppError? error;
  final bool resetSending;

  /// دخول تجريبي جارٍ — يعطّل أزرار الدخول كلها (مرآة الويب).
  final bool demoSubmitting;

  LoginState copyWith({
    bool? submitting,
    AppError? error,
    bool clearError = false,
    bool? resetSending,
    bool? demoSubmitting,
  }) {
    return LoginState(
      submitting: submitting ?? this.submitting,
      error: clearError ? null : (error ?? this.error),
      resetSending: resetSending ?? this.resetSending,
      demoSubmitting: demoSubmitting ?? this.demoSubmitting,
    );
  }
}

/// فيوموديل الدخول (F1-T5) — الدخول بالبريد وكلمة السر عبر
/// AuthRepository (ادّعاء الدعوات المعلّقة داخله بعد النجاح)،
/// واختيار مساحة العمل يحله `currentTeacherIdProvider` في الشاشات
/// كما في بقية التطبيق. حلّ @handle لبريد غير موجود في طبقة
/// المصادقة أصلًا فلا سطح له هنا (لا اختراع قدرات).
class LoginViewModel extends Notifier<LoginState> {
  @override
  LoginState build() => const LoginState();

  /// تسجيل الدخول — true عند النجاح (الملاحة على الـView/الحارس).
  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(submitting: true, clearError: true);
    try {
      await ref.read(authRepositoryProvider).signInWithEmail(
            email: email.trim(),
            password: password,
          );
      state = state.copyWith(submitting: false);
      return true;
    } on AppError catch (e) {
      state = state.copyWith(submitting: false, error: e);
      return false;
    } catch (_) {
      state = state.copyWith(
        submitting: false,
        error: AppError.unknown(),
      );
      return false;
    }
  }

  /// الدخول التجريبي بضغطة واحدة — true عند النجاح؛ الفشل
  /// خطأ مصمم بمفتاحه (لا خام)، مرآة `handleDemo` في الويب.
  Future<bool> signInDemo() async {
    state = state.copyWith(demoSubmitting: true, clearError: true);
    try {
      await ref.read(authRepositoryProvider).signInDemo();
      state = state.copyWith(demoSubmitting: false);
      return true;
    } on AppError catch (e) {
      state = state.copyWith(demoSubmitting: false, error: e);
      return false;
    } catch (_) {
      state = state.copyWith(
        demoSubmitting: false,
        error: AppError.unknown(),
      );
      return false;
    }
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
