import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/domain/auth_validation.dart';

/// حالة شاشة الدخول/إنشاء الحساب — قيم الحقول حالة View
/// (controllers)، والفيوموديل يملك الأوامر وحالاتها (نمط
/// StudentForm). [pendingConfirmEmail] غير null = شاشة كود
/// التأكيد معروضة بدل النموذج (مرآة `pendingConfirmEmail` في
/// الويب — التبويبات تختفي عندها).
class LoginState {
  const LoginState({
    this.submitting = false,
    this.error,
    this.resetSending = false,
    this.pendingConfirmEmail,
    this.pendingDisplayName = '',
    this.pendingPhone,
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

  LoginState copyWith({
    bool? submitting,
    AppError? error,
    bool clearError = false,
    bool? resetSending,
    String? pendingConfirmEmail,
    bool clearPendingConfirm = false,
    String? pendingDisplayName,
    String? pendingPhone,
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
    );
  }
}

/// فيوموديل الدخول وإنشاء الحساب — مرآة `LoginPage` في الويب:
/// دخول بالبريد وكلمة السر، إنشاء حساب ببوابة دعوة + كود تأكيد
/// عند تفعيله، واستعادة كلمة السر بالبريد. حلّ @handle لبريد
/// غير موجود في طبقة المصادقة أصلًا فلا سطح له هنا.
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
          kind: AppErrorKind.validation, arbKey: 'auth_name_required',);
    } else {
      final emailKey = validateEmailFieldKey(email);
      if (emailKey != null) {
        validation =
            AppError(kind: AppErrorKind.validation, arbKey: emailKey);
      } else if (password.length < 8) {
        validation = const AppError(
            kind: AppErrorKind.validation,
            arbKey: 'auth_password_too_short',);
      } else if (password != passwordConfirm) {
        validation = const AppError(
            kind: AppErrorKind.validation,
            arbKey: 'auth_password_mismatch',);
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
            kind: AppErrorKind.unknown, arbKey: 'auth_sign_up_failed',),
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

  /// تأكيد كود التسجيل — يرمي AppError مصممًا عند الفشل
  /// (ودجت الكود يعرضه)؛ النجاح يصدر الجلسة فيعيد الحارس
  /// التوجيه للرئيسية.
  Future<void> confirmCode(String code) async {
    final email = state.pendingConfirmEmail;
    if (email == null) return;
    await ref.read(authRepositoryProvider).confirmSignUpCode(
          email: email,
          code: code,
          displayName: state.pendingDisplayName,
          phone: state.pendingPhone,
        );
  }

  /// إعادة إرسال كود التأكيد — يرمي AppError عند الفشل.
  Future<void> resendCode() async {
    final email = state.pendingConfirmEmail;
    if (email == null) return;
    await ref.read(authRepositoryProvider).resendSignUpConfirmation(email);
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
