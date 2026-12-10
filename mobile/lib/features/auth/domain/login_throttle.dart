/// خنق محاولات الدخول الفاشلة في العميل — مرآة `src/lib/loginThrottle.ts`
/// في الويب حرفيًا (F2 من اختبار سند الأمني).
///
/// حدّ صادق للنطاق: خنق **طبقة عميل** يبطئ التخمين اليدوي والأدوات
/// البسيطة على نفس الجهاز، وليس بديلًا عن حدود Supabase Auth الخادمية.
/// السياسة: أول فشلين بلا انتظار؛ من الفشل الثالث قفل تصاعدي
/// 15ث → 30ث → 60ث → 120ث → 240ث (سقف). النجاح يصفّر العدّاد.
/// الحالة لكل بريد (مفتاح مُطبَّع: trim + lowercase) وتُنسى بعد
/// 24 ساعة من آخر فشل حتى لا يعاقَب مالك شرعي على محاولات قديمة.
class LoginThrottleState {
  const LoginThrottleState({
    required this.failures,
    required this.lockedUntilMs,
    required this.lastFailureAtMs,
  });

  static const empty = LoginThrottleState(
    failures: 0,
    lockedUntilMs: 0,
    lastFailureAtMs: 0,
  );

  final int failures;

  /// طابع ms لانتهاء القفل الحالي (0 = لا قفل).
  final int lockedUntilMs;

  /// طابع ms لآخر فشل — أساس نسيان الحالة القديمة.
  final int lastFailureAtMs;

  Map<String, dynamic> toJson() => {
        'failures': failures,
        'lockedUntil': lockedUntilMs,
        'lastFailureAt': lastFailureAtMs,
      };

  /// حالة فاسدة الشكل = «لا خنق» (مرآة `isValidState` في الويب).
  static LoginThrottleState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final failures = raw['failures'];
    final lockedUntil = raw['lockedUntil'];
    final lastFailureAt = raw['lastFailureAt'];
    if (failures is! num || lockedUntil is! num || lastFailureAt is! num) {
      return null;
    }
    return LoginThrottleState(
      failures: failures.toInt(),
      lockedUntilMs: lockedUntil.toInt(),
      lastFailureAtMs: lastFailureAt.toInt(),
    );
  }
}

/// نسيان الحالة بعد 24 ساعة بلا فشل جديد.
const loginThrottleForgetMs = 24 * 60 * 60 * 1000;

/// أول قفل عند الفشل رقم 3.
const _firstLockFailures = 3;
const _baseLockSeconds = 15;
const _maxLockSeconds = 240;

/// مدة القفل (ثوانٍ) بعد عدد فشل معيّن — 0 قبل عتبة القفل.
int loginLockSecondsForFailures(int failures) {
  if (failures < _firstLockFailures) return 0;
  final steps = failures - _firstLockFailures;
  final seconds = _baseLockSeconds * (1 << steps);
  return seconds > _maxLockSeconds ? _maxLockSeconds : seconds;
}

/// تسجيل فشل جديد على حالة قائمة ← الحالة الجديدة (نقية).
LoginThrottleState recordLoginFailure(LoginThrottleState state, int nowMs) {
  final failures = state.failures + 1;
  final lockSec = loginLockSecondsForFailures(failures);
  return LoginThrottleState(
    failures: failures,
    lockedUntilMs: lockSec > 0 ? nowMs + lockSec * 1000 : 0,
    lastFailureAtMs: nowMs,
  );
}

/// الثواني المتبقية من القفل (0 = غير مقفل) — تُقرأ قبل كل محاولة.
int loginThrottleWaitSeconds(LoginThrottleState state, int nowMs) {
  if (state.lockedUntilMs <= nowMs) return 0;
  return ((state.lockedUntilMs - nowMs) / 1000).ceil();
}

/// حالة منسيّة (أقدم من 24 ساعة) تعني «لا خنق».
LoginThrottleState forgetStaleThrottle(LoginThrottleState state, int nowMs) {
  if (state.lastFailureAtMs > 0 &&
      nowMs - state.lastFailureAtMs > loginThrottleForgetMs) {
    return LoginThrottleState.empty;
  }
  return state;
}

/// مفتاح الحالة لكل بريد — قصّ + أحرف صغيرة كما في الويب.
String normalizeLoginEmail(String email) => email.trim().toLowerCase();

/// خطأ حقل البريد في نماذج المصادقة — مرآة `validateEmailField`
/// في الويب (3A-911): الفحص هنا هو طبقة التحقق الوحيدة قبل الإرسال.
enum LoginEmailError { required, invalid }

/// صيغة بريد مقبولة — نفس نمط قيد القاعدة في الويب (`INVITE_EMAIL_RE`).
final _loginEmailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// يرجع نوع الخطأ أو null عند السلامة.
LoginEmailError? validateLoginEmail(String raw) {
  final email = raw.trim();
  if (email.isEmpty) return LoginEmailError.required;
  if (!_loginEmailRe.hasMatch(email)) return LoginEmailError.invalid;
  return null;
}
