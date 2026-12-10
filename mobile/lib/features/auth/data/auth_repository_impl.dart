import 'package:mister/core/config/feature_flags.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/data/whatsapp_recovery_error_mapper.dart';

/// تنفيذ AuthRepository — عقود §3.
/// بعد كل دخول ناجح: ادّعاء الدعوات المعلّقة (claim_teacher_invites 0006)
/// ثم اختيار مساحة العمل عند طبقة العرض عبر TeacherRepository.
/// أسطح واتساب (F3-T14 — §9-11-ب) محكومة بعلم FeatureFlags.whatsappOtp
/// (نمط PushTokenRepository): مطفأ = خطأ مصمم ولا أي استدعاء — حتى
/// بوابة تفعيل المالك (إنتاج الويب + الرقم الرسمي).
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._gateway, this._service, {bool? whatsappEnabled})
      : _whatsappEnabled = whatsappEnabled ?? FeatureFlags.whatsappOtp;

  final AuthGateway _gateway;
  final SupabaseService _service;
  final bool _whatsappEnabled;

  static const String _recoveryFunction = 'send-whatsapp-recovery';

  @override
  Future<void> signInWithEmail({required String email, required String password}) async {
    await _gateway.signInWithPassword(email: email, password: password);
    await claimPendingInvites();
  }

  /// كلمة سر الحساب التجريبي المشترك — معلنة عمدًا في الويب
  /// (`DEMO_PASSWORD` في `features/auth/api.ts`) وزر الدخول
  /// التجريبي ثابت في صفحة الدخول؛ ليست سرًا.
  static const String _demoPassword = 'Demo123456';

  @override
  Future<void> signInDemo() => signInWithEmail(
        email: demoEmail,
        password: _demoPassword,
      );

  @override
  Future<void> signOut() => _gateway.signOut();

  @override
  Future<void> requestPasswordResetEmail(String email) => _gateway.resetPasswordForEmail(email);

  @override
  Stream<bool> get authStateChanges => _gateway.authStateChanges;

  @override
  Future<void> claimPendingInvites() async {
    await _service.rpc('claim_teacher_invites', const {});
  }

  /// بوابة العلم لسطحَي الدخول/الربط: مطفأ = حالة «غير مفعّل»
  /// المصممة — الواجهة تخفي السطح أصلًا، وهذا حارس طبقة البيانات.
  void _ensureWhatsappEnabled() {
    if (_whatsappEnabled) return;
    throw const AppError(
        kind: AppErrorKind.unknown, arbKey: 'auth_err_whatsapp_off',);
  }

  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async {
    _ensureWhatsappEnabled();
    await _gateway.signInWithPhoneOtp(phoneE164);
  }

  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async {
    _ensureWhatsappEnabled();
    await _gateway.verifyPhoneOtp(phoneE164: phoneE164, code: code);
    await claimPendingInvites();
  }

  @override
  Future<void> linkPhone(String phoneE164) async {
    _ensureWhatsappEnabled();
    await _gateway.linkPhone(phoneE164);
  }

  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async {
    _ensureWhatsappEnabled();
    await _gateway.confirmPhoneLink(phoneE164: phoneE164, code: code);
  }

  @override
  Future<void> requestWhatsappRecovery(String phoneE164) =>
      _invokeRecovery(
        {'action': 'request', 'phone': phoneE164},
        isVerify: false,
      );

  @override
  Future<void> verifyWhatsappRecovery({
    required String phoneE164,
    required String code,
    required String newPassword,
  }) =>
      _invokeRecovery(
        {
          'action': 'verify',
          'phone': phoneE164,
          // مرآة الويب: الكود يُقصّ قبل الإرسال.
          'code': code.trim(),
          'new_password': newPassword,
        },
        isVerify: true,
      );

  /// استدعاء دالة الاسترداد وترجمة حالتها — بوابة العلم هنا بمفتاح
  /// القناة نفسه (مطفأ = «مش مفعّلة لسه» المصمم)، والنجاح محايد
  /// بلا أي فحص إضافي (منع التعداد قرار خادمي).
  Future<void> _invokeRecovery(
    Map<String, dynamic> body, {
    required bool isVerify,
  }) async {
    if (!_whatsappEnabled) {
      throw const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_wa_recovery_off',);
    }
    final result = await _service.invokeFunction(_recoveryFunction, body);
    if (result.isSuccess) return;
    throw mapWhatsappRecoveryError(status: result.status, isVerify: isVerify);
  }
}
