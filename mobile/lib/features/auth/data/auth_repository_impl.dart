import 'package:mister/core/config/feature_flags.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/data/google_provider_gate.dart';
import 'package:mister/features/auth/data/whatsapp_recovery_error_mapper.dart';
import 'package:mister/features/auth/domain/recovery_link.dart';
import 'package:mister/features/auth/domain/auth_validation.dart';

/// تنفيذ AuthRepository — عقود §3.
/// الدخول لا يدّعي الدعوات ولا ينتظرها (D132-أ): الادّعاء في حلّ
/// الهوية (`TeacherRepositoryImpl`) بالتوازي مع قراءاته، واختيار
/// مساحة العمل عند طبقة العرض عبر TeacherRepository.
/// أسطح واتساب (F3-T14 — §9-11-ب) محكومة بعلم FeatureFlags.whatsappOtp
/// (نمط PushTokenRepository): مطفأ = خطأ مصمم ولا أي استدعاء — حتى
/// بوابة تفعيل المالك (إنتاج الويب + الرقم الرسمي).
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(
    this._gateway,
    this._service, {
    bool? whatsappEnabled,
    TeacherRepository? teacherRepository,
    GoogleProviderGate? googleGate,
  })  : _whatsappEnabled = whatsappEnabled ?? FeatureFlags.whatsappOtp,
        _teacherRepository = teacherRepository,
        _googleGate = googleGate ?? GoogleProviderGate();

  final AuthGateway _gateway;
  final SupabaseService _service;
  final bool _whatsappEnabled;
  final GoogleProviderGate _googleGate;

  /// لإنشاء ملف المدرّس في عقد ما بعد التسجيل — null في
  /// اختبارات لا تلمس المسار (الإكمال عندها لشاشة Onboarding).
  final TeacherRepository? _teacherRepository;

  static const String _recoveryFunction = 'send-whatsapp-recovery';

  @override
  Future<void> signInWithEmail({required String email, required String password}) =>
      _gateway.signInWithPassword(email: email, password: password);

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
  Future<GoogleGateState> googleGateState() async =>
      await _googleGate.enabled()
          ? GoogleGateState.enabled
          : GoogleGateState.unavailable;

  @override
  Future<void> signInWithGoogle() async {
    // البوابة تسبق التحويل دائمًا (مرآة الويب): مزود غير مفعّل =
    // رسالة مصممة، فلا يصل المستخدم لصفحة خطأ خام أبدًا.
    if (!await _googleGate.enabled()) {
      throw const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_google_not_enabled',);
    }
    await _gateway.signInWithGoogle();
  }

  @override
  Stream<bool> get authStateChanges => _gateway.authStateChanges;
  /// ادعاء الدعوات مع عدد المُدّعاة — مرآة `claimTeacherInvites`
  /// في الويب (يرجع `{claimed, skipped_duplicates, teacher_ids}`).
  Future<int> _claimInvitesCount() async {
    final data = await _service.rpc('claim_teacher_invites', const {});
    final claimed = data?['claimed'];
    return claimed is num ? claimed.toInt() : 0;
  }

  /// بوابة قفل التسجيل (0057): هل التسجيل الذاتي مسموح لهذا
  /// البريد/الهاتف؟ الدالة غائبة قبل 0057 ← مسموح؛ أي خطأ آخر
  /// يصعد (فشل مغلق: لا تسجيل بلا قرار بوابة).
  Future<bool> _checkSelfRegistrationAllowed(
    String email,
    String? phone,
  ) async {
    try {
      final allowed = await _service.rpcScalar<bool>('can_self_register', {
        'p_email': email.trim(),
        'p_phone': phone?.trim() ?? '',
      });
      return allowed == true;
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') return true;
      rethrow;
    }
  }

  /// عقد ما بعد التسجيل — مرآة `finishSignUpSession` في الويب:
  /// ادعاء الدعوات أولًا (فشله لا يمنع المسار)، وإن لم تُدّعَ
  /// دعوة ووُجد اسم معروض يُنشأ ملف المدرّس (فشله تستكمله
  /// شاشة الإكمال). مساعد انضم بدعوة لا يُنشأ له ملف خاص.
  Future<void> _finishSignUpSession({
    required String displayName,
    String? phone,
  }) async {
    var claimed = 0;
    try {
      claimed = await _claimInvitesCount();
    } catch (_) {
      claimed = 0;
    }
    if (claimed == 0 && displayName.trim().isNotEmpty) {
      try {
        await _teacherRepository?.ensureOwnProfile(
          displayName: displayName,
          phone: phone,
        );
      } catch (_) {
        // تجاهل: Onboarding سيعيد المحاولة (مرآة الويب).
      }
    }
  }

  @override
  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  }) async {
    // بوابة الدعوة تُفحص قبل signUp حتى لا ينشأ حساب Auth أصلًا
    // لمرفوض؛ رفضها لا يمنع مسار الدخول — التسجيل وحده المقفول.
    final allowed = await _checkSelfRegistrationAllowed(email, phone);
    if (!allowed) {
      throw const AppError(
          kind: AppErrorKind.permission,
          arbKey: 'auth_registration_invite_only',);
    }
    final result = await _gateway.signUpWithPassword(
      email: email,
      password: password,
      displayName: displayName,
      phone: phone,
    );
    // دخول فوري بنفس البيانات عند غياب الجلسة الفورية (3A-904):
    // نظام التأكيد مطفأ افتراضيًا فينجح الدخول ويدخل المسجّل
    // فورًا؛ ومتى فُعّل يرفض الخادم فتسقط المحاولة لشاشة الكود.
    var instantSignInOk = false;
    if (!result.hasSession) {
      try {
        await _gateway.signInWithPassword(email: email, password: password);
        instantSignInOk = true;
      } catch (_) {
        instantSignInOk = false;
      }
    }
    if (signUpNextStep(
          hasSession: result.hasSession,
          instantSignInOk: instantSignInOk,
        ) ==
        SignUpNextStep.enter) {
      await _finishSignUpSession(displayName: displayName, phone: phone);
      return SignUpOutcome.entered;
    }
    return SignUpOutcome.needsCode;
  }

  @override
  Future<void> confirmSignUpCode({
    required String email,
    required String code,
    String displayName = '',
    String? phone,
  }) async {
    await _gateway.verifySignUpCode(email: email, code: code);
    await _finishSignUpSession(displayName: displayName, phone: phone);
  }

  @override
  Future<void> resendSignUpConfirmation(String email) =>
      _gateway.resendSignUpConfirmation(email);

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
