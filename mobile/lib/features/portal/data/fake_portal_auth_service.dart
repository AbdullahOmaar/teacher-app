// تنفيذ وهمي لـ PortalAuthService — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. بيانات عيّنة ثابتة بلا شبكة.
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

class FakePortalAuthService implements PortalAuthService {
  FakePortalAuthService({this.choices = const [], this.role = PortalAccountRole.guardian});

  final List<PortalLoginChoice> choices;
  final PortalAccountRole role;
  String? chosenAccountId;
  String? lastUsername;
  String? lastPassword;
  bool loggedOut = false;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<PortalLoginOutcome> login(String username, String password) async {
    await _delay();
    lastUsername = username;
    lastPassword = password;
    if (choices.isNotEmpty) return PortalLoginChoices(choices);
    return PortalLoginSession(_sampleSession());
  }

  @override
  Future<PortalLoginResult> chooseCentre(String username, String password, String accountId) async {
    await _delay();
    lastUsername = username;
    lastPassword = password;
    chosenAccountId = accountId;
    return _sampleSession();
  }

  PortalLoginResult _sampleSession() {
    return PortalLoginResult(
      sessionToken: 'fake-portal-session-token',
      role: role,
      username: 'guardian-demo',
      teacherId: 't-1',
      studentId: 'st-1',
      students: const [
        PortalSessionStudent(id: 'st-1', name: 'طالب تجريبي', code: 'T-001'),
      ],
    );
  }

  @override
  Future<PortalSessionInfo> sessionStudents(String sessionToken) async {
    await _delay();
    return PortalLoginResult(
      sessionToken: null,
      role: role,
      username: 'guardian-demo',
      teacherId: 't-1',
      studentId: 'st-1',
      students: const [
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
