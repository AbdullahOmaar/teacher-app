import 'package:mister/features/auth/data/google_provider_gate.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة AuthRepository.
/// التنفيذ في F1-T5 (GoTrue عبر SupabaseService).
/// واتساب (F3-T14 — عقود v3.10 §9-11-ب): تنفيذ حقيقي خلف
/// `FeatureFlags.whatsappOtp` — مطفأ = خطأ مصمم بلا أي نداء،
/// والتفعيل بوابة مالك (إنتاج الويب + الرقم الرسمي).
/// ادّعاء الدعوات المعلّقة ليس هنا (D132-أ): يعيش في حلّ الهوية
/// (`TeacherRepositoryImpl`) بالتوازي مع قراءاته — مرآة
/// `useCurrentTeacher` في الويب — فلا يحبس الدخول ولا يفوت
/// الجلسة المستعادة.
/// نتيجة إنشاء حساب — مرآة قرار `signUpNextStep` في الويب:
/// [entered] جلسة قائمة (فورية أو دخول فوري) وعقد ما بعد
/// التسجيل اكتمل؛ [needsCode] تأكيد البريد مفعّل فشاشة الكود
/// إلزامية لنفس البريد.
enum SignUpOutcome { entered, needsCode }

abstract class AuthRepository {
  Future<void> signInWithEmail(
      {required String email, required String password,});
  Future<void> signOut();
  Future<void> requestPasswordResetEmail(String email);

  /// تأكيد كود الاستعادة البريدي ← جلسة استعادة (3A-904) — بعدها
  /// تعرض شاشة /reset-password نموذج كلمة المرور الجديدة.
  Future<void> confirmRecoveryWithCode({
    required String email,
    required String code,
  });

  /// تبنّي رابط استعادة ملصوق (OS-19): تحليل نقي ثم جلسة —
  /// رابط غير صالح/منتهٍ يرمي AppError بمفتاح
  /// `auth_reset_link_invalid` المصمم، لا خطأ خامًا أبدًا.
  Future<void> adoptRecoveryLink(String rawLink);

  /// تعيين كلمة مرور جديدة داخل الجلسة القائمة.
  Future<void> updatePassword(String newPassword);

  /// لقطة وجود جلسة الآن — شاشة الاستعادة تفرّع عليها بعد
  /// مهلة تجهيزها (مرآة `session` في الويب).
  bool get isSignedIn;
  /// بوابة إعداد الدخول بجوجل (مرآة `useGoogleProviderGate` في
  /// الويب): «متاح» فقط بإثبات تفعيل المزود من إعداد المشروع الحي،
  /// وإلا «غير متاح» — الزر معطّل والرسالة المصممة ظاهرة.
  Future<GoogleGateState> googleGateState();

  /// الدخول بجوجل OAuth — البوابة تسبق التحويل دائمًا: مزود غير
  /// مفعّل = خطأ مصمم `auth_err_google_not_enabled` بلا أي تحويل.
  Future<void> signInWithGoogle();
  Stream<bool> get authStateChanges;

  /// إنشاء حساب مدرّس بالبريد — مرآة `handleSignUp` في الويب:
  /// بوابة الدعوة `can_self_register` قبل أي إنشاء (غيابها =
  /// مسموح، رفضها = `auth_registration_invite_only` بلا حساب)،
  /// ثم signUp، ثم دخول فوري بنفس البيانات عند غياب الجلسة،
  /// ثم عقد ما بعد التسجيل (ادعاء دعوات/إنشاء ملف) عند الدخول.
  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  });

  /// تأكيد كود التسجيل (6 أرقام) ثم عقد ما بعد التسجيل نفسه.
  /// بلا اسم معروض (مسار «بريد غير مؤكد» من شاشة الدخول) يُترك
  /// إنشاء الملف لشاشة الإكمال — تقرأ الاسم من بيانات الحساب.
  Future<void> confirmSignUpCode({
    required String email,
    required String code,
    String displayName = '',
    String? phone,
  });

  /// إعادة إرسال كود تأكيد التسجيل لنفس البريد.
  Future<void> resendSignUpConfirmation(String email);

  /// طلب كود دخول بالهاتف عبر واتساب — لحساب قائم ربط رقمه فقط
  /// (العميل لا يستدعي دالة OTP أبدًا؛ التوصيل Hook خلف GoTrue).
  Future<void> signInWithPhoneOtp(String phoneE164);

  /// تأكيد كود الدخول بالهاتف ← جلسة (ادّعاء الدعوات في حلّ
  /// الهوية التالي — D132-أ).
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  });

  /// طلب ربط رقم هاتف بالحساب القائم — سطح طبقة البيانات الذي
  /// تستهلكه إعدادات واتساب لاحقًا؛ بلا الربط لا يعمل الدخول
  /// بالهاتف.
  Future<void> linkPhone(String phoneE164);

  /// تأكيد كود ربط الهاتف — يكمل الربط لنفس الحساب.
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  });

  /// طلب كود استرداد كلمة السر عبر واتساب (قناة المنصة — دالة
  /// `send-whatsapp-recovery`). الرد محايد: النجاح لا يؤكد أن
  /// الرقم مربوط بحساب (منع التعداد خادميًا).
  Future<void> requestWhatsappRecovery(String phoneE164);

  /// تأكيد كود الاسترداد + تعيين كلمة السر الجديدة في طلب واحد —
  /// الدالة تتحقق من الكود وتعيّن السر عبر Admin API؛ كل فشل
  /// تحقق برسالة محايدة واحدة.
  Future<void> verifyWhatsappRecovery({
    required String phoneE164,
    required String code,
    required String newPassword,
  });
}
