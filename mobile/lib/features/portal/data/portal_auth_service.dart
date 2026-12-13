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
  Future<PortalLoginOutcome> login(String username, String password);
  Future<PortalLoginResult> chooseCentre(String username, String password, String accountId);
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

  static String keyFor(PortalAccountRole role) =>
      'portal.session.${role.name}';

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
  Future<PortalLoginOutcome> login(String username, String password) async {
    final data = await _supabase.rpc('portal_login', {
      'p_username': username,
      'p_password': password,
    });
    if (data?['error'] is String) throw _loginError(data!['error'] as String);
    if (data?['needs_choice'] == true) {
      final raw = data?['choices'];
      final choices = raw is List
          ? raw.map(PortalLoginChoice.tryParse).whereType<PortalLoginChoice>().toList()
          : const <PortalLoginChoice>[];
      if (choices.map((choice) => choice.accountId).toSet().length < 2) {
        throw _loginError('multiple accounts match');
      }
      return PortalLoginChoices(List.unmodifiable(choices));
    }
    return PortalLoginSession(_requireSession(data));
  }

  @override
  Future<PortalLoginResult> chooseCentre(String username, String password, String accountId) async {
    final data = await _supabase.rpc('portal_login_choose', {
      'p_username': username,
      'p_password': password,
      'p_account_id': accountId,
    });
    return _requireSession(data);
  }

  AppError _loginError(String message) => mapPortalAuthError(
        message,
        message.contains('multiple accounts match')
            ? 'portal_login_multiple_error'
            : message.contains('invalid credentials')
                ? 'portal_login_error'
                : 'portal_login_generic_error',
      );

  PortalLoginResult _requireSession(Map<String, dynamic>? data) {
    if (data?['error'] is String) throw _loginError(data!['error'] as String);
    if (data?['needs_choice'] == true) throw _loginError('multiple accounts match');
    final token = data?['session_token'];
    if (token is! String || token.isEmpty) throw _loginError('');
    try {
      return PortalLoginResult.fromJson(data!);
    } on TypeError {
      throw _loginError('');
    }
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
