// تنفيذ وهمي لـ PortalAuthService — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. بيانات عيّنة ثابتة بلا شبكة.
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

class FakePortalAuthService implements PortalAuthService {
  FakePortalAuthService({this.choices});

  /// عند ضبطها يعيد بدء الدخول قائمة سناتر (0099) بدل جلسة فورية.
  final List<PortalLoginChoice>? choices;

  String? lastUsername;
  String? lastPassword;
  String? lastChosenAccountId;
  bool loggedOut = false;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<LoginOutcome> loginStart(String username, String password) async {
    if (choices != null) {
      await _delay();
      lastUsername = username;
      lastPassword = password;
      return LoginOutcome.resolve({
        'needs_choice': true,
        'choices': [
          for (final c in choices!)
            {
              'account_id': c.accountId,
              'teacher_id': c.teacherId,
              'teacher_name': c.teacherName,
              'role': c.role.toDb(),
              'student_name': c.studentName,
            },
        ],
      });
    }
    final result = await login(username, password);
    return LoginOutcome.resolve({
      'session_token': result.sessionToken,
      'role': result.role.toDb(),
      'username': result.username,
      'teacher_id': result.teacherId,
      'student_id': result.studentId,
      'students': [for (final s in result.students) s.toJson()],
    });
  }

  @override
  Future<PortalLoginResult> loginChoose(
    String username,
    String password,
    String accountId,
  ) async {
    lastChosenAccountId = accountId;
    return login(username, password);
  }

  @override
  Future<PortalLoginResult> login(String username, String password) async {
    await _delay();
    lastUsername = username;
    lastPassword = password;
    return const PortalLoginResult(
      sessionToken: 'fake-portal-session-token',
      role: PortalAccountRole.guardian,
      username: 'guardian-demo',
      teacherId: 't-1',
      studentId: 'st-1',
      students: [
        PortalSessionStudent(id: 'st-1', name: 'طالب تجريبي', code: 'T-001'),
      ],
    );
  }

  @override
  Future<PortalSessionInfo> sessionStudents(String sessionToken) async {
    await _delay();
    return const PortalLoginResult(
      sessionToken: null,
      role: PortalAccountRole.guardian,
      username: 'guardian-demo',
      teacherId: 't-1',
      studentId: 'st-1',
      students: [
        PortalSessionStudent(id: 'st-1', name: 'طالب تجريبي', code: 'T-001'),
      ],
    );
  }

  @override
  Future<void> logout(String sessionToken) async {
    await _delay();
    loggedOut = true;
  }

  @override
  Future<ClaimOutcome> claimGuardian({
    required String rawToken,
    required String studentId,
    required String password,
  }) async {
    await _delay();
    return const ClaimOutcome(
      kind: ClaimKind.session,
      username: 'guardian-demo',
      sessionToken: 'fake-portal-session-token',
      accountId: 'acc-fake-1',
    );
  }

  @override
  Future<ClaimOutcome> claimStudent({
    required String rawToken,
    required String password,
  }) async {
    await _delay();
    return const ClaimOutcome(
      kind: ClaimKind.session,
      username: 'student-demo',
      sessionToken: 'fake-portal-session-token',
      accountId: 'acc-fake-2',
    );
  }

  @override
  Future<void> changePassword(
    String sessionToken,
    String oldPassword,
    String newPassword,
  ) async {
    await _delay();
  }
}
