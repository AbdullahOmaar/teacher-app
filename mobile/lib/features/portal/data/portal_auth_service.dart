// خدمة مصادقة البوابات — عقود v2.1 §8-5 (portal/accounts.ts).
// مصادقة RPC منفصلة عن GoTrue تمامًا: توكن الجلسة خام يُحفظ
// في flutter_secure_storage (مفتاح لكل دور) ولا يمس جلسة المدرس.
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/portal/data/portal_error_mapper.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

/// واجهة مصادقة البوابات (الخدمة عديمة الحالة — لا تعرف الموديلات
/// إلا كقيم مرجَعة؛ التخزين عبر PortalSessionStore).
abstract class PortalAuthService {
  /// بدء الدخول (0099): جلسة فورية أو قائمة سناتر للاختيار أو خطأ.
  Future<LoginOutcome> loginStart(String username, String password);

  /// إكمال الدخول بعد اختيار السنتر بنفس الاعتماد (portal_login_choose).
  Future<PortalLoginResult> loginChoose(
    String username,
    String password,
    String accountId,
  );

  Future<PortalLoginResult> login(String username, String password);
  Future<PortalSessionInfo> sessionStudents(String sessionToken);
  Future<void> logout(String sessionToken);
  Future<ClaimOutcome> claimGuardian({
    required String rawToken,
    required String studentId,
    required String password,
  });
  Future<ClaimOutcome> claimStudent({
    required String rawToken,
    required String password,
  });
  Future<void> changePassword(
    String sessionToken,
    String oldPassword,
    String newPassword,
  );
}

/// تخزين توكنات جلسات البوابات — مفاتيح ويب نفسها، لكن داخل
/// flutter_secure_storage (MASVS) لا localStorage.
class PortalSessionStore {
  PortalSessionStore(this._store);

  final SecureKeyValueStore _store;

  static String keyFor(PortalAccountRole role) => 'portal.session.${role.name}';

  Future<void> save(PortalAccountRole role, String token) =>
      _store.write(keyFor(role), token);

  Future<String?> read(PortalAccountRole role) => _store.read(keyFor(role));

  Future<void> clear(PortalAccountRole role) => _store.delete(keyFor(role));

  Future<void> clearAll() async {
    await _store.delete(keyFor(PortalAccountRole.guardian));
    await _store.delete(keyFor(PortalAccountRole.student));
  }
}

class PortalAuthServiceImpl implements PortalAuthService {
  PortalAuthServiceImpl(this._supabase);

  final SupabaseService _supabase;

  @override
  Future<LoginOutcome> loginStart(String username, String password) async {
    final data = await _supabase.rpc('portal_login', {
      'p_username': username,
      'p_password': password,
    });
    return LoginOutcome.resolve(data);
  }

  @override
  Future<PortalLoginResult> loginChoose(
    String username,
    String password,
    String accountId,
  ) async {
    final data = await _supabase.rpc('portal_login_choose', {
      'p_username': username,
      'p_password': password,
      'p_account_id': accountId,
    });
    final outcome = LoginOutcome.resolve(data);
    return switch (outcome.kind) {
      LoginOutcomeKind.session => outcome.result!,
      LoginOutcomeKind.choices => throw mapPortalAuthError(
          'multiple accounts match',
          'portal_login_error',
        ),
      LoginOutcomeKind.error => throw mapPortalAuthError(
          outcome.message,
          'portal_login_error',
        ),
    };
  }

  @override
  Future<PortalLoginResult> login(String username, String password) async {
    final outcome = await loginStart(username, password);
    return switch (outcome.kind) {
      LoginOutcomeKind.session => outcome.result!,
      LoginOutcomeKind.choices => throw mapPortalAuthError(
          'multiple accounts match',
          'portal_login_error',
        ),
      LoginOutcomeKind.error => throw mapPortalAuthError(
          outcome.message,
          'portal_login_error',
        ),
    };
  }

  @override
  Future<PortalSessionInfo> sessionStudents(String sessionToken) async {
    final data = await _supabase.rpc('portal_session_students', {
      'p_session_token': sessionToken,
    });
    if (data == null) {
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'portal_link_invalid_error',
      );
    }
    return PortalLoginResult.fromJson(data);
  }

  @override
  Future<void> logout(String sessionToken) async {
    // أفضل جهد بالتصميم: الفشل لا يمنع مسح التوكن محليًا
    // (التوكن ينتهي ذاتيًا خلال 90 يومًا كحد أقصى).
    try {
      await _supabase.rpc('portal_logout', {'p_session_token': sessionToken});
    } catch (_) {
      // يُبتلع عمدًا — انظر التعليق أعلاه.
    }
  }

  @override
  Future<ClaimOutcome> claimGuardian({
    required String rawToken,
    required String studentId,
    required String password,
  }) async {
    final data = await _supabase.rpc('portal_account_claim_guardian', {
      'p_token': rawToken,
      'p_student_id': studentId,
      'p_password': password,
    });
    final error = data?['error'] as String?;
    if (error != null) {
      throw mapPortalAuthError(error, 'portal_claim_error');
    }
    if (data == null) throw AppError.unknown();
    return ClaimOutcome.resolve(data);
  }

  @override
  Future<ClaimOutcome> claimStudent({
    required String rawToken,
    required String password,
  }) async {
    final data = await _supabase.rpc('portal_account_claim_student', {
      'p_token': rawToken,
      'p_password': password,
    });
    final error = data?['error'] as String?;
    if (error != null) {
      throw mapPortalAuthError(error, 'portal_claim_error');
    }
    if (data == null) throw AppError.unknown();
    return ClaimOutcome.resolve(data);
  }

  @override
  Future<void> changePassword(
    String sessionToken,
    String oldPassword,
    String newPassword,
  ) async {
    final data = await _supabase.rpc('portal_account_change_password', {
      'p_session_token': sessionToken,
      'p_old_password': oldPassword,
      'p_new_password': newPassword,
    });
    final error = data?['error'] as String?;
    if (error != null) {
      throw mapPortalAuthError(error, 'portal_change_password_error');
    }
  }
}
