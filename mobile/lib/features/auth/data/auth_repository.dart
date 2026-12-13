import 'package:mister/features/auth/data/google_provider_gate.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة AuthRepository.
/// التنفيذ في F1-T5 (GoTrue عبر SupabaseService).
/// واتساب (F3-T14 — عقود v3.10 §9-11-ب): تنفيذ حقيقي خلف
/// `FeatureFlags.whatsappOtp` — مطفأ = خطأ مصمم بلا أي نداء،
/// والتفعيل بوابة مالك (إنتاج الويب + الرقم الرسمي).
abstract class AuthRepository {
  Future<void> signInWithEmail(
      {required String email, required String password,});
  Future<void> signOut();
  Future<void> requestPasswordResetEmail(String email);

  /// بوابة إعداد الدخول بجوجل (مرآة `useGoogleProviderGate` في
  /// الويب): «متاح» فقط بإثبات تفعيل المزود من إعداد المشروع الحي،
  /// وإلا «غير متاح» — الزر معطّل والرسالة المصممة ظاهرة.
  Future<GoogleGateState> googleGateState();

  /// الدخول بجوجل OAuth — البوابة تسبق التحويل دائمًا: مزود غير
  /// مفعّل = خطأ مصمم `auth_err_google_not_enabled` بلا أي تحويل.
  Future<void> signInWithGoogle();
  Stream<bool> get authStateChanges;
  Future<void> claimPendingInvites();

  /// طلب كود دخول بالهاتف عبر واتساب — لحساب قائم ربط رقمه فقط
  /// (العميل لا يستدعي دالة OTP أبدًا؛ التوصيل Hook خلف GoTrue).
  Future<void> signInWithPhoneOtp(String phoneE164);

  /// تأكيد كود الدخول بالهاتف ← جلسة (+ ادّعاء الدعوات المعلّقة
  /// كما في دخول البريد).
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
