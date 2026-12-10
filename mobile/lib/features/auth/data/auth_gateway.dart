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

  /// تأكيد كود استعادة كلمة المرور (3A-904): verifyOtp بنوع
  /// recovery ينشئ جلسة الاستعادة نفسها التي كان ينشئها رابط
  /// البريد — مرآة `confirmRecoveryWithCode` في الويب.
  Future<void> verifyRecoveryCode({
    required String email,
    required String code,
  });

  /// تبنّي جلسة implicit من رابط ملصوق (OS-19) — مرآة
  /// `setSession` في الويب؛ عميل فلاتر يبني الجلسة من توكن
  /// التحديث وحده (يجدّده خادميًا) فلا يُمرَّر توكن الوصول.
  Future<void> adoptRecoverySession(String refreshToken);

  /// استبدال كود PKCE من رابط ملصوق بجلسة استعادة (OS-19).
  Future<void> exchangeRecoveryCode(String code);

  /// تعيين كلمة مرور جديدة داخل جلسة قائمة (استعادة أو عادية) —
  /// مرآة `updatePassword` في الويب (`updateUser`).
  Future<void> updatePassword(String newPassword);

  /// هل توجد جلسة الآن؟ لقطة فورية لشاشة الاستعادة (الويب يقرأ
  /// `session` من useAuth) — التيار وحده لا يعطي الحالة الابتدائية.
  bool get hasSession;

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
  Future<void> verifyRecoveryCode({
    required String email,
    required String code,
  }) async {
    try {
      await _auth
          .verifyOTP(email: email, token: code, type: OtpType.recovery)
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> adoptRecoverySession(String refreshToken) async {
    try {
      await _auth.setSession(refreshToken).withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> exchangeRecoveryCode(String code) async {
    try {
      await _auth.exchangeCodeForSession(code).withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    try {
      await _auth
          .updateUser(UserAttributes(password: newPassword))
          .withWriteTimeout();
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  bool get hasSession => _auth.currentSession != null;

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
  DateTime? get currentUserCreatedAt {
    final raw = _auth.currentUser?.createdAt;
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
