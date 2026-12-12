import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/recovery_link.dart';

/// مراحل شاشة تعيين كلمة مرور جديدة — مرآة تفرّع الويب
/// (ResetPasswordPage): تجهيز قصير لالتقاط جلسة الاستعادة، ثم
/// نموذج كلمة جديدة إن وُجدت جلسة، وإلا طلب كود/إدخاله — الشاشة
/// مكتفية ذاتيًا ولا ترمي المستخدم لصفحة الدخول.
enum ResetPasswordPhase { preparing, requestCode, enterCode, setPassword, done }

class ResetPasswordState {
  const ResetPasswordState({
    this.phase = ResetPasswordPhase.preparing,
    this.email = '',
    this.busy = false,
    this.error,
    this.linkError = false,
  });

  final ResetPasswordPhase phase;

  /// البريد الذي طُلب له الكود (محمول من «نسيت كلمة المرور» أو
  /// مكتوب هنا) — يُعرض في خطوة إدخال الكود كما في الويب.
  final String email;
  final bool busy;

  /// خطأ النموذج الأخير — الـView تترجمه بمفتاحه (عقود §5).
  final AppError? error;

  /// هبوط من رابط قديم منتهٍ/مستخدم (مقطع الرابط يحمل خطأً
  /// صريحًا) — بانر مصمم فوق نموذج طلب الكود كما في الويب.
  final bool linkError;

  ResetPasswordState copyWith({
    ResetPasswordPhase? phase,
    String? email,
    bool? busy,
    AppError? error,
    bool clearError = false,
  }) {
    return ResetPasswordState(
      phase: phase ?? this.phase,
      email: email ?? this.email,
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
      linkError: linkError,
    );
  }
}

/// وسيط إنشاء الشاشة: بريد محمول من الدخول (الكود طُلب هناك
/// أصلًا فتُفتح خطوة إدخاله مباشرة) وعلامة خطأ رابط هابط.
typedef ResetPasswordArgs = ({String email, bool linkError});

/// فيوموديل الاستعادة — حارس إرسال مكرر واحد لكل الأوامر (نمط
/// busyRef في الويب 3A-914: القفل متزامن داخل المعالج نفسه
/// والإفراج دائمًا بعد أي مصير فلا تحميل عالق).
class ResetPasswordViewModel
    extends FamilyNotifier<ResetPasswordState, ResetPasswordArgs> {
  Timer? _prepareTimer;
  StreamSubscription<bool>? _sessionSub;
  bool _signedIn = false;

  /// مهلة التقاط جلسة الاستعادة قبل إعلان غيابها — نفس 2.5ث الويب.
  static const prepareDelay = Duration(milliseconds: 2500);

  @override
  ResetPasswordState build(ResetPasswordArgs arg) {
    final repo = ref.read(authRepositoryProvider);
    _signedIn = repo.isSignedIn;
    _sessionSub = repo.authStateChanges.listen(
      (value) {
        _signedIn = value;
        // جلسة وصلت (كود/رابط ملصوق/رابط هابط) ← نموذج كلمة
        // جديدة فورًا، إلا بعد الإتمام فلا رجوع للخلف.
        if (value && state.phase != ResetPasswordPhase.done) {
          state = state.copyWith(
            phase: ResetPasswordPhase.setPassword,
            clearError: true,
          );
        }
      },
      onError: (Object _) {},
    );
    _prepareTimer = Timer(prepareDelay, () {
      if (state.phase != ResetPasswordPhase.preparing) return;
      state = state.copyWith(phase: _initialPhase(arg.email));
    });
    ref.onDispose(() {
      _prepareTimer?.cancel();
      _sessionSub?.cancel();
    });
    return ResetPasswordState(email: arg.email, linkError: arg.linkError);
  }

  ResetPasswordPhase _initialPhase(String carriedEmail) {
    if (_signedIn) return ResetPasswordPhase.setPassword;
    return carriedEmail.trim().isNotEmpty
        ? ResetPasswordPhase.enterCode
        : ResetPasswordPhase.requestCode;
  }

  bool _beginBusy() {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearError: true);
    return true;
  }

  void _endBusy() => state = state.copyWith(busy: false);

  AppError _fallback(Object e, String arbKey) => e is AppError &&
          e.arbKey != 'common_unexpected_error'
      ? e
      : AppError(kind: AppErrorKind.auth, arbKey: arbKey);

  /// طلب كود الاستعادة — الرد محايد: الانتقال لإدخال الكود في
  /// الحالتين (مسجل/غير مسجل) كما في الويب.
  Future<void> requestCode(String email) async {
    final emailKey = validateEmailFieldKey(email);
    if (emailKey != null) {
      state = state.copyWith(
        error: AppError(kind: AppErrorKind.validation, arbKey: emailKey),
      );
      return;
    }
    if (!_beginBusy()) return;
    try {
      await ref
          .read(authRepositoryProvider)
          .requestPasswordResetEmail(email.trim());
      state = state.copyWith(
        phase: ResetPasswordPhase.enterCode,
        email: email.trim(),
      );
    } catch (e) {
      state = state.copyWith(
        error: _fallback(e, 'auth_password_reset_failed'),
      );
    } finally {
      _endBusy();
    }
  }

  /// تأكيد كود الاستعادة ← جلسة ← نموذج كلمة جديدة (التيار
  /// يؤكدها أيضًا؛ الانتقال هنا مباشر فلا انتظار لحدث متأخر).
  Future<void> verifyCode(String code) async {
    if (!_beginBusy()) return;
    try {
      await ref.read(authRepositoryProvider).confirmRecoveryWithCode(
            email: state.email,
            code: code,
          );
      _signedIn = true;
      state = state.copyWith(phase: ResetPasswordPhase.setPassword);
    } catch (e) {
      state = state.copyWith(error: _fallback(e, 'auth_err_otp_invalid'));
    } finally {
      _endBusy();
    }
  }

  /// إعادة إرسال كود لنفس البريد — true عند النجاح (العدّاد
  /// والملاحظة عند مكوّن إدخال الكود كما في الويب).
  Future<bool> resendCode() async {
    if (!_beginBusy()) return false;
    try {
      await ref
          .read(authRepositoryProvider)
          .requestPasswordResetEmail(state.email);
      return true;
    } catch (e) {
      state = state.copyWith(error: _fallback(e, 'auth_resend_failed'));
      return false;
    } finally {
      _endBusy();
    }
  }

  /// تبنّي رابط إيميل ملصوق (OS-19) — نجاحه جلسة فيُعاد الرسم
  /// لنموذج كلمة المرور؛ فشله رسالة الرابط المصممة.
  Future<void> adoptPastedLink(String rawLink) async {
    if (!_beginBusy()) return;
    try {
      await ref.read(authRepositoryProvider).adoptRecoveryLink(rawLink);
      _signedIn = true;
      state = state.copyWith(phase: ResetPasswordPhase.setPassword);
    } catch (e) {
      state = state.copyWith(error: _fallback(e, 'auth_reset_link_invalid'));
    } finally {
      _endBusy();
    }
  }

  /// رجوع من إدخال الكود لتعديل البريد (زر «تغيير البريد»).
  void backToRequest() {
    state = state.copyWith(
      phase: ResetPasswordPhase.requestCode,
      clearError: true,
    );
  }

  /// تعيين كلمة المرور الجديدة — قواعد الويب: 8 أحرف على الأقل
  /// وتطابق التأكيد، ثم حفظ داخل جلسة الاستعادة.
  Future<void> savePassword({
    required String password,
    required String confirm,
  }) async {
    if (password.length < 8) {
      state = state.copyWith(
        error: const AppError(
          kind: AppErrorKind.validation,
          arbKey: 'auth_password_too_short',
        ),
      );
      return;
    }
    if (password != confirm) {
      state = state.copyWith(
        error: const AppError(
          kind: AppErrorKind.validation,
          arbKey: 'auth_password_mismatch',
        ),
      );
      return;
    }
    if (!_beginBusy()) return;
    try {
      await ref.read(authRepositoryProvider).updatePassword(password);
      state = state.copyWith(phase: ResetPasswordPhase.done);
    } catch (e) {
      state = state.copyWith(error: _fallback(e, 'auth_reset_failed'));
    } finally {
      _endBusy();
    }
  }
}

final resetPasswordViewModelProvider = NotifierProvider.family<
    ResetPasswordViewModel, ResetPasswordState, ResetPasswordArgs>(
  ResetPasswordViewModel.new,
);
