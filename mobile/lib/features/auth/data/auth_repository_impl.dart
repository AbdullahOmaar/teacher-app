import 'package:mister/core/config/feature_flags.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/data/whatsapp_recovery_error_mapper.dart';
import 'package:mister/features/auth/domain/recovery_link.dart';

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

  @override
  Future<void> signOut() => _gateway.signOut();

  @override
  Future<void> requestPasswordResetEmail(String email) => _gateway.resetPasswordForEmail(email);

  @override
  Future<void> confirmRecoveryWithCode({
    required String email,
    required String code,
  }) =>
      _gateway.verifyRecoveryCode(email: email.trim(), code: code.trim());

  @override
  Future<void> adoptRecoveryLink(String rawLink) async {
    switch (parseRecoveryLink(rawLink)) {
      case RecoveryLinkSession(:final refreshToken):
        await _gateway.adoptRecoverySession(refreshToken);
      case RecoveryLinkCode(:final code):
        await _gateway.exchangeRecoveryCode(code);
      case RecoveryLinkInvalid():
        throw const AppError(
          kind: AppErrorKind.auth,
          arbKey: 'auth_reset_link_invalid',
        );
    }
  }

  @override
  Future<void> updatePassword(String newPassword) =>
      _gateway.updatePassword(newPassword);

  @override
  bool get isSignedIn => _gateway.hasSession;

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
