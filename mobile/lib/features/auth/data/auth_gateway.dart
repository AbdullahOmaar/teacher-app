import 'package:mister/core/data/network_policy.dart';
import 'package:mister/core/error/app_error.dart';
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

  /// بدء الدخول بجوجل OAuth (3A-931 — مرآة `signInWithGoogle` في
  /// الويب): يفتح المتصفح الخارجي، والرجوع برابط عميق `mister://`
  /// يلتقطه تيار الجلسة. لا يُستدعى إلا بعد بوابة إعداد المزود
  /// (`GoogleProviderGate`) — المزود المطفأ لا يصل هنا أبدًا.
  Future<void> signInWithGoogle();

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
  Future<void> signInWithGoogle() async {
    try {
      final launched = await _auth.signInWithOAuth(
        OAuthProvider.google,
        // الرجوع برابط عميق للتطبيق نفسه (مخطط mister://) —
        // intent filter الأندرويد/مخطط iOS في PR الروابط العميقة
        // (#394 عند QA)؛ لحد دمجه الزر لا يعمل إلا إن فعّل المالك
        // المزود على المشروع، وبوابة الإعداد تقفله قبل ذلك.
        redirectTo: 'mister://login',
      );
      if (!launched) {
        throw const AppError(
            kind: AppErrorKind.auth, arbKey: 'auth_err_google_failed',);
      }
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
  DateTime? get currentUserCreatedAt {
    final raw = _auth.currentUser?.createdAt;
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
