import 'package:mister/core/data/network_policy.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// نتيجة إنشاء حساب بالبريد — مرآة `SignUpResult` في الويب:
/// [hasSession] true إن وُجدت جلسة فورًا (تأكيد البريد غير مطلوب).
typedef SignUpGatewayResult = ({bool hasSession, String? userId});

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
  /// إنشاء حساب مدرّس بالبريد — مرآة `signUpWithEmail` في الويب:
  /// بيانات وصفية display_name + phone، وidentities فارغة =
  /// بريد مسجّل أصلًا (خطأ مصمم). بلا جلسة = تأكيد بريد مطلوب.
  Future<SignUpGatewayResult> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  });

  /// تأكيد بريد التسجيل بكود 6 أرقام (verifyOtp نوع signup —
  /// 3A-904): يفعّل الحساب ويصدر الجلسة فورًا؛ يرجع معرّف
  /// المستخدم أو null.
  Future<String?> verifySignUpCode({
    required String email,
    required String code,
  });

  /// إعادة إرسال كود تأكيد التسجيل لنفس البريد (auth.resend
  /// نوع signup — حد الخادم رسالة كل 60 ثانية).
  Future<void> resendSignUpConfirmation(String email);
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

  /// بيانات المستخدم الوصفية من جلسة Auth (display_name/phone
  /// من نموذج التسجيل) — لتعبئة Onboarding (3A-931). null = لا جلسة.
  Map<String, dynamic>? get currentUserMetadata;

  /// رقم هاتف الحساب نفسه (حسابات الهاتف P5-3) — لتعبئة
  /// Onboarding. null = لا جلسة/بلا رقم.
  String? get currentUserPhone;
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

  /// رابط هبوط إيميلات التأكيد القديمة — مرآة
  /// `emailRedirectTo: origin/login` في الويب؛ بلا WEB_ORIGIN
  /// مؤكد يُحذف المعامل (قالب التأكيد كود فقط منذ 3A-904 فلا
  /// رابط يُرسل أصلًا).
  String? get _loginRedirect =>
      AppConfig.webOrigin.isEmpty ? null : '${AppConfig.webOrigin}/login';

  @override
  Future<SignUpGatewayResult> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  }) async {
    try {
      final response = await _auth
          .signUp(
            email: email.trim(),
            password: password,
            emailRedirectTo: _loginRedirect,
            data: {
              'display_name': displayName.trim(),
              'phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
            },
          )
          .withWriteTimeout();
      final user = response.user;
      // Supabase يرجع مستخدمًا بلا جلسة عند تفعيل تأكيد البريد،
      // ويرجع identities فارغة عند تكرار بريد مسجل أصلًا.
      if (user != null && (user.identities?.isEmpty ?? true)) {
        throw const AppError(
            kind: AppErrorKind.auth,
            arbKey: 'auth_auth_api_already_registered',);
      }
      return (hasSession: response.session != null, userId: user?.id);
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<String?> verifySignUpCode({
    required String email,
    required String code,
  }) async {
    try {
      final response = await _auth
          .verifyOTP(
            email: email.trim(),
            token: code.trim(),
            type: OtpType.signup,
          )
          .withWriteTimeout();
      return response.user?.id;
    } catch (e) {
      throw mapSupabaseError(e);
    }
  }

  @override
  Future<void> resendSignUpConfirmation(String email) async {
    try {
      await _auth
          .resend(
            type: OtpType.signup,
            email: email.trim(),
            emailRedirectTo: _loginRedirect,
          )
          .withWriteTimeout();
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

  @override
  Map<String, dynamic>? get currentUserMetadata =>
      _auth.currentUser?.userMetadata;

  @override
  String? get currentUserPhone => _auth.currentUser?.phone;
}
