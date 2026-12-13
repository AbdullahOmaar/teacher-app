import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/config/feature_flags.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/auth_repository_impl.dart';
import 'package:mister/features/auth/data/whatsapp_recovery_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// بوابة Auth مسجّلة — كل نداء يُسجَّل باسمه ومعامله، وخطأ قابل
/// للضبط يُرمى كما هو (محاكاة لترجمة البوابة الحقيقية).
class RecordingAuthGateway implements AuthGateway {

  @override
  Future<void> signInWithGoogle() async {}

  final List<String> calls = [];
  Object? errorToThrow;

  void _record(String call) {
    calls.add(call);
    final e = errorToThrow;
    if (e != null) throw e;
  }

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async =>
      _record('signInWithPassword');

  @override
  Future<void> signOut() async => _record('signOut');

  @override
  Future<void> resetPasswordForEmail(String email) async =>
      _record('resetPasswordForEmail');

  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async =>
      _record('signInWithPhoneOtp:$phoneE164');

  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async =>
      _record('verifyPhoneOtp:$phoneE164:$code');

  @override
  Future<void> linkPhone(String phoneE164) async =>
      _record('linkPhone:$phoneE164');

  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async =>
      _record('confirmPhoneLink:$phoneE164:$code');

  @override
  Future<void> verifyRecoveryCode({
    required String email,
    required String code,
  }) async =>
      _record('verifyRecoveryCode:$email:$code');

  @override
  Future<void> adoptRecoverySession(String refreshToken) async =>
      _record('adoptRecoverySession');

  @override
  Future<void> exchangeRecoveryCode(String code) async =>
      _record('exchangeRecoveryCode');

  @override
  Future<void> updatePassword(String newPassword) async =>
      _record('updatePassword');

  @override
  bool get hasSession => false;

  @override
  Stream<bool> get authStateChanges => Stream.value(false);

  @override
  String? get currentUserId => null;

  @override
  String? get currentUserEmail => null;

  @override
  DateTime? get currentUserCreatedAt => null;

  @override
  Future<SignUpGatewayResult> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  }) async =>
      (hasSession: true, userId: 'user-1');

  @override
  Future<String?> verifySignUpCode({
    required String email,
    required String code,
  }) async =>
      'user-1';

  @override
  Future<void> resendSignUpConfirmation(String email) async {}

  @override
  Map<String, dynamic>? get currentUserMetadata => null;

  @override
  String? get currentUserPhone => null;
}

/// خدمة وهمية — rpc + invokeFunction مسجّلان، والباقي noSuchMethod
/// (نمط RpcOnlyService في auth_lock_test).
class FakeFunctionService implements SupabaseService {
  final List<String> rpcNames = [];
  final List<({String name, Map<String, dynamic> body})> invocations = [];
  FunctionInvokeResult nextResult =
      const FunctionInvokeResult(data: <String, dynamic>{}, status: 200);

  @override
  String? get currentUserId => 'user-1';

  @override
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params,
      {AppError? Function(Object error)? classifyError,}) async {
    rpcNames.add(name);
    return null;
  }

  @override
  Future<FunctionInvokeResult> invokeFunction(
      String name, Map<String, dynamic> body,) async {
    invocations.add((name: name, body: body));
    return nextResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

Matcher throwsAppKey(String key) =>
    throwsA(isA<AppError>().having((e) => e.arbKey, 'arbKey', key));

const phone = '+201110000004';

void main() {
  group('بوابة العلم — FeatureFlags.whatsappOtp', () {
    test('مطفأ (الافتراضي): كل أسطح واتساب خطأ مصمم وصفر نداءات', () async {
      expect(FeatureFlags.whatsappOtp, isFalse);
      final gateway = RecordingAuthGateway();
      final service = FakeFunctionService();
      // بلا whatsappEnabled — الافتراضي هو العلم المركزي نفسه.
      final repo = AuthRepositoryImpl(gateway, service);

      await expectLater(
          repo.signInWithPhoneOtp(phone), throwsAppKey('auth_err_whatsapp_off'),);
      await expectLater(
        repo.verifyPhoneOtp(phoneE164: phone, code: '123456'),
        throwsAppKey('auth_err_whatsapp_off'),
      );
      await expectLater(
          repo.linkPhone(phone), throwsAppKey('auth_err_whatsapp_off'),);
      await expectLater(
        repo.confirmPhoneLink(phoneE164: phone, code: '123456'),
        throwsAppKey('auth_err_whatsapp_off'),
      );
      await expectLater(
        repo.requestWhatsappRecovery(phone),
        throwsAppKey('auth_err_wa_recovery_off'),
      );
      await expectLater(
        repo.verifyWhatsappRecovery(
            phoneE164: phone, code: '123456', newPassword: 'new-secret-1',),
        throwsAppKey('auth_err_wa_recovery_off'),
      );

      expect(gateway.calls, isEmpty);
      expect(service.invocations, isEmpty);
      expect(service.rpcNames, isEmpty);
    });
  });

  group('العلم مفتوح — الدخول والربط عبر البوابة', () {
    late RecordingAuthGateway gateway;
    late FakeFunctionService service;
    late AuthRepositoryImpl repo;

    setUp(() {
      gateway = RecordingAuthGateway();
      service = FakeFunctionService();
      repo = AuthRepositoryImpl(gateway, service, whatsappEnabled: true);
    });

    test('طلب الكود يفوّض للبوابة بالرقم كما هو', () async {
      await repo.signInWithPhoneOtp(phone);
      expect(gateway.calls, ['signInWithPhoneOtp:$phone']);
    });

    test('تأكيد الكود يفوّض فقط — الادّعاء في حلّ الهوية (D132-أ)', () async {
      await repo.verifyPhoneOtp(phoneE164: phone, code: '123456');
      expect(gateway.calls, ['verifyPhoneOtp:$phone:123456']);
      expect(service.rpcNames, isEmpty);
    });

    test('فشل التأكيد يمرّ كما هو وبلا ادّعاء دعوات', () async {
      gateway.errorToThrow = const AppError(
          kind: AppErrorKind.auth, arbKey: 'auth_err_otp_invalid',);
      await expectLater(
        repo.verifyPhoneOtp(phoneE164: phone, code: '000000'),
        throwsAppKey('auth_err_otp_invalid'),
      );
      expect(service.rpcNames, isEmpty);
    });

    test('الربط بخطوتيه يفوّض للبوابة', () async {
      await repo.linkPhone(phone);
      await repo.confirmPhoneLink(phoneE164: phone, code: '654321');
      expect(gateway.calls,
          ['linkPhone:$phone', 'confirmPhoneLink:$phone:654321'],);
    });
  });

  group('العلم مفتوح — عميل الاسترداد', () {
    late FakeFunctionService service;
    late AuthRepositoryImpl repo;

    setUp(() {
      service = FakeFunctionService();
      repo = AuthRepositoryImpl(
          RecordingAuthGateway(), service, whatsappEnabled: true,);
    });

    test('طلب الكود: جسم العقد حرفيًا و200 محايد يمرّ', () async {
      await repo.requestWhatsappRecovery(phone);
      expect(service.invocations, hasLength(1));
      final call = service.invocations.single;
      expect(call.name, 'send-whatsapp-recovery');
      expect(call.body, {'action': 'request', 'phone': phone});
    });

    test('التحقق: الجسم كامل والكود يُقصّ قبل الإرسال', () async {
      await repo.verifyWhatsappRecovery(
          phoneE164: phone, code: ' 123456 ', newPassword: 'new-secret-1',);
      final call = service.invocations.single;
      expect(call.name, 'send-whatsapp-recovery');
      expect(call.body, {
        'action': 'verify',
        'phone': phone,
        'code': '123456',
        'new_password': 'new-secret-1',
      });
    });

    test('ترجمة حالات الطلب بالرمز وحده (مرآة الويب)', () async {
      const expected = {
        400: 'auth_err_invalid_phone',
        429: 'auth_err_wa_recovery_rate',
        503: 'auth_err_wa_recovery_off',
        500: 'auth_err_wa_recovery_send_failed',
        502: 'auth_err_wa_recovery_send_failed',
      };
      for (final entry in expected.entries) {
        service.nextResult =
            FunctionInvokeResult(data: null, status: entry.key);
        await expectLater(
          repo.requestWhatsappRecovery(phone),
          throwsAppKey(entry.value),
          reason: 'status ${entry.key}',
        );
      }
    });

    test('ترجمة حالات التحقق: كل 400 برسالة محايدة واحدة', () async {
      const expected = {
        400: 'auth_err_wa_recovery_invalid',
        429: 'auth_err_wa_recovery_rate',
        503: 'auth_err_wa_recovery_off',
        500: 'auth_err_wa_recovery_failed',
        502: 'auth_err_wa_recovery_failed',
      };
      for (final entry in expected.entries) {
        service.nextResult =
            FunctionInvokeResult(data: null, status: entry.key);
        await expectLater(
          repo.verifyWhatsappRecovery(
              phoneE164: phone, code: '123456', newPassword: 'new-secret-1',),
          throwsAppKey(entry.value),
          reason: 'status ${entry.key}',
        );
      }
    });

    test('المترجم المباشر: بلا رد أصلًا (0) = شبكة', () {
      expect(
        mapWhatsappRecoveryError(status: 0, isVerify: false).arbKey,
        'common_network_error',
      );
    });
  });

  group('ترجمة أخطاء GoTrue لمسار الهاتف (mapSupabaseError)', () {
    test('رسائل OTP تترجم لمفاتيح ARB المصممة — مرآة الويب', () {
      expect(
        mapSupabaseError(const AuthException('Token has expired or is invalid'))
            .arbKey,
        'auth_err_otp_invalid',
      );
      expect(
        mapSupabaseError(const AuthException('otp expired')).arbKey,
        'auth_err_otp_expired',
      );
      expect(
        mapSupabaseError(const AuthException('Error sending sms otp')).arbKey,
        'auth_err_otp_send_failed',
      );
      expect(
        mapSupabaseError(
                const AuthException('Signups not allowed for this instance'),)
            .arbKey,
        'auth_err_phone_not_linked',
      );
      expect(
        mapSupabaseError(const AuthException('Invalid phone number format')).arbKey,
        'auth_err_invalid_phone',
      );
    });

    test('السلوك القائم لا ينكسر', () {
      expect(
        mapSupabaseError(const AuthException('Invalid login credentials')).arbKey,
        'auth_invalid_credentials',
      );
      expect(
        mapSupabaseError(const AuthException('Email not confirmed')).arbKey,
        'auth_email_not_confirmed',
      );
    });
  });
}
