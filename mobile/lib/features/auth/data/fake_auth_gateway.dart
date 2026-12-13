import 'package:mister/features/auth/data/auth_gateway.dart';

/// تنفيذ وهمي لـ AuthGateway — لوضع تطوير الواجهة (USE_FAKE_DATA)
/// فقط: جلسة مالك ثابتة (`owner-uid`) بلا خادم.
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    this.currentUserId = 'owner-uid',
    this.currentUserEmail,
    this.currentUserCreatedAt,
  });

  @override
  final String? currentUserId;

  @override
  final String? currentUserEmail;

  @override
  final DateTime? currentUserCreatedAt;

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> resetPasswordForEmail(String email) async {}

  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async {}

  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async {}

  @override
  Future<void> linkPhone(String phoneE164) async {}

  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async {}

  @override
  Stream<bool> get authStateChanges => Stream.value(currentUserId != null);
}
