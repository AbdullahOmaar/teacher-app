import 'package:mister/core/data/network_policy.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// بريد الحساب التجريبي المشترك — نظير `DEMO_EMAIL` في الويب
/// (0081 — قفل التكاملات).
const demoEmail = 'demo@teacher-app.com';

/// هل هذا البريد هو الحساب التجريبي المشترك؟ (0081 — نظير
/// `isDemoEmail` في الويب).
bool isDemoEmail(String? email) => email == demoEmail;

/// بوابة GoTrue الضيقة — تُعزل المصادقة عن بقية طبقة البيانات لتُختبَر
/// بوهمي، وكل أخطائها تخرج AppError بمفتاح ARB (عقود §5).
abstract class AuthGateway {
  Future<void> signInWithPassword({required String email, required String password});
  Future<void> signOut();
  Future<void> resetPasswordForEmail(String email);

  /// طلب كود دخول بالهاتف — التوصيل عبر Send SMS Hook خادميًا
  /// (دالة `send-whatsapp-otp`)؛ `shouldCreateUser: false` عمدًا:
  /// الدخول لحساب قائم ربط رقمه فقط، فلا تُنشأ حسابات شبحية
  /// (عقود §9-11-ب — مرآة `requestPhoneOtp` في الويب).
  Future<void> signInWithPhoneOtp(String phoneE164);

  /// تأكيد كود الدخول بالهاتف (نوع sms) ← جلسة.
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  });

  /// طلب ربط رقم هاتف بالحساب القائم (`updateUser`) — كود التأكيد
  /// يصل عبر نفس الـ Hook؛ بلا الربط لا يعمل الدخول بالهاتف.
  Future<void> linkPhone(String phoneE164);

  /// تأكيد كود ربط الهاتف (نوع phone_change) — يكمل الربط لنفس
  /// الحساب (مرآة `confirmPhoneLink` في الويب).
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  });

  /// true عند وجود جلسة، false عند غيابها/انتهائها.
  Stream<bool> get authStateChanges;
  String? get currentUserId;

  /// بريد المستخدم الحالي من جلسة Auth (null = لا جلسة) — لكشف
  /// حساب الديمو (`isDemoEmail`)؛ نظير `user.email` في الويب.
  String? get currentUserEmail;

  /// تاريخ إنشاء حساب المستخدم الحالي (null = لا جلسة/بلا
  /// تاريخ) — لنافذة سماح الحساب الجديد 45ث (§9-9 v3.4 —
  /// `useCurrentTeacher` يقرأ `user.created_at`)؛ نظير
  /// `user.created_at` في الويب.
  DateTime? get currentUserCreatedAt;

  /// بريد المستخدم الحالي غير مؤكَّد؟ — مرآة `isEmailUnconfirmed`
  /// في الويب (3A-904): مصدر الحقيقة `email_confirmed_at` عند
  /// GoTrue؛ غيابه = لم يُؤكَّد، وبلا مستخدم = false. القراءة من
  /// نسخة الجلسة؛ والحالة الطازجة عبر [fetchEmailConfirmed].
  bool get currentUserEmailUnconfirmed;

  /// حالة تأكيد البريد الطازجة من الخادم (`getUser` — مرآة
  /// `fetchAuthUser`): true = مؤكَّد، false = غير مؤكَّد،
  /// null = فشلت القراءة (السقوط لنسخة الجلسة).
  Future<bool?> fetchEmailConfirmed();

  /// إعادة إرسال كود تأكيد التسجيل — مرآة `resendConfirmation`
  /// في الويب (`auth.resend` نوع signup).
  Future<void> resendConfirmation(String email);

  /// تأكيد التسجيل بكود 6 أرقام — مرآة `confirmSignUpWithCode`
  /// في الويب (`verifyOtp` نوع signup).
  Future<void> confirmSignUpWithCode({
    required String email,
    required String code,
  });
}

/// تنفيذ Supabase — نظير features/auth/api.ts في الويب (GoTrue، PKCE).
/// نداءاتها محكومة بمهلة الكتابة من [NetworkPolicy] (إصلاح OFF-02) —
/// انقضاؤها يخرج `AppError.timeout()` عبر [mapSupabaseError].
class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._auth);

  final GoTrueClient _auth;

  @override
  Future<void> signInWithPassword({required String email, required String password}) async {
    try {
      await _auth
          .signInWithPassword(email: email, password: password)
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut().withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> resetPasswordForEmail(String email) async {
    try {
      await _auth.resetPasswordForEmail(email).withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async {
    try {
      await _auth.signInWithOtp(phone: phoneE164, shouldCreateUser: false);
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async {
    try {
      await _auth.verifyOTP(
        phone: phoneE164,
        token: code,
        type: OtpType.sms,
      );
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> linkPhone(String phoneE164) async {
    try {
      await _auth.updateUser(UserAttributes(phone: phoneE164));
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async {
    try {
      await _auth.verifyOTP(
        phone: phoneE164,
        token: code,
        type: OtpType.phoneChange,
      );
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Stream<bool> get authStateChanges =>
      _auth.onAuthStateChange.map((data) => data.session != null);

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  String? get currentUserEmail => _auth.currentUser?.email;

  @override
  bool get currentUserEmailUnconfirmed {
    final user = _auth.currentUser;
    if (user == null) return false;
    return user.emailConfirmedAt == null;
  }

  @override
  Future<bool?> fetchEmailConfirmed() async {
    try {
      final res = await _auth.getUser().withReadTimeout();
      final user = res.user;
      if (user == null) return null;
      return user.emailConfirmedAt != null;
    } catch (_) {
      // فشل القراءة الطازجة = سقوط لنسخة الجلسة (مرآة الويب).
      return null;
    }
  }

  @override
  Future<void> resendConfirmation(String email) async {
    try {
      await _auth
          .resend(type: OtpType.signup, email: email.trim())
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> confirmSignUpWithCode({
    required String email,
    required String code,
  }) async {
    try {
      await _auth
          .verifyOTP(
            email: email.trim(),
            token: code.trim(),
            type: OtpType.signup,
          )
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  DateTime? get currentUserCreatedAt {
    final raw = _auth.currentUser?.createdAt;
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
