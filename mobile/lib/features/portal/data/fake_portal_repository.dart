// تنفيذ وهمي لـ PortalRepository — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. بيانات عيّنة ثابتة بلا شبكة.
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

class FakePortalRepository implements PortalRepository {
  FakePortalRepository() {
    _guardianTokens = [
      const GuardianAccessToken(
        id: 'gt-fake-1',
        teacherId: 't-1',
        guardianId: 'gdn-1',
        studentId: 'st-1',
        expiresAt: '2026-12-29T00:00:00.000Z',
        revokedAt: null,
        lastUsedAt: null,
        createdAt: '2026-11-29T00:00:00.000Z',
      ),
    ];
    _studentTokens = [
      const StudentAccessToken(
        id: 'stt-fake-1',
        teacherId: 't-1',
        studentId: 'st-1',
        expiresAt: '2026-12-29T00:00:00.000Z',
        revokedAt: null,
        lastUsedAt: null,
        createdAt: '2026-11-29T00:00:00.000Z',
      ),
    ];
    _accounts = [
      const PortalAccount(
        id: 'acc-fake-1',
        teacherId: 't-1',
        studentId: 'st-1',
        guardianId: 'gdn-1',
        role: PortalAccountRole.guardian,
        username: 'guardian-demo',
        isActive: true,
        lastLoginAt: null,
        createdAt: '2026-11-29T00:00:00.000Z',
      ),
    ];
    _proofs = [
      const PortalProof(
        id: 'proof-fake-1',
        amount: 200,
        method: PaymentMethod.vodafoneCash,
        status: PaymentProofStatus.pending,
        rejectionReason: null,
        createdAt: '2026-11-29T00:00:00.000Z',
        reviewedAt: null,
      ),
    ];
    _notifications = [
      const PortalNotification(
        id: 'notif-fake-1',
        kind: 'arrived',
        eventAt: '2026-11-29T15:00:00.000Z',
        readAt: null,
        sessionDate: '2026-11-29',
        startTime: '15:00',
        groupName: 'مجموعة تجريبية',
        invoicePeriod: null,
        invoiceTotal: null,
        invoiceBalance: null,
      ),
    ];
  }

  late final List<GuardianAccessToken> _guardianTokens;
  late final List<StudentAccessToken> _studentTokens;
  late final List<PortalAccount> _accounts;
  late final List<PortalProof> _proofs;
  late final List<PortalNotification> _notifications;

  int _tokenCounter = 1;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<PortalOverview> overviewByToken(
    String rawToken,
    String studentId,
  ) async {
    await _delay();
    return const PortalOverview(
      studentName: 'طالب تجريبي',
      studentCode: 'T-001',
      studentGrade: 'الصف الثالث',
      brand: PortalBrand(
        name: 'منصة تجريبية',
        logoUrl: null,
        accent: '#2563eb',
        showMascot: true,
      ),
      sections: {
        GuardianSectionKey.attendance: true,
        GuardianSectionKey.scores: true,
        GuardianSectionKey.notes: true,
        GuardianSectionKey.money: true,
        GuardianSectionKey.groups: true,
      },
      attendanceRate: 0.92,
      balance: 300,
      hasInvoices: true,
      groups: [],
      latestScores: [],
      notes: [],
      recentAttendance: [],
    );
  }

  @override
  Future<StudentPortalOverview> studentOverview(String rawToken) async {
    await _delay();
    return const StudentPortalOverview(
      studentName: 'طالب تجريبي',
      studentCode: 'T-001',
      studentGrade: 'الصف الثالث',
      brand: PortalBrand(
        name: 'منصة تجريبية',
        logoUrl: null,
        accent: '#2563eb',
        showMascot: true,
      ),
      sections: {
        StudentSectionKey.schedule: true,
        StudentSectionKey.homework: true,
        StudentSectionKey.grades: true,
        StudentSectionKey.money: true,
      },
      attendanceRate: 0.92,
      balance: 300,
      groups: [],
      upcomingSessions: [],
      homework: [],
      homeworkMarked: 0,
      homeworkSubmitted: 0,
      grades: [],
      examResults: [],
      invoices: [],
      recentPayments: [],
    );
  }

  @override
  Future<List<GuardianAccessToken>> guardianTokens(
    String teacherId, {
    String? studentId,
  }) async {
    await _delay();
    return _guardianTokens
        .where(
          (t) =>
              t.teacherId == teacherId &&
              (studentId == null || t.studentId == studentId),
        )
        .toList();
  }

  @override
  Future<({String rawToken, GuardianAccessToken row})> createGuardianToken(
    String teacherId,
    String studentId, {
    int ttlDays = 30,
  }) async {
    await _delay();
    _tokenCounter++;
    final row = GuardianAccessToken(
      id: 'gt-fake-$_tokenCounter',
      teacherId: teacherId,
      guardianId: 'gdn-1',
      studentId: studentId,
      expiresAt: DateTime.now()
          .add(Duration(days: ttlDays))
          .toIso8601String(),
      revokedAt: null,
      lastUsedAt: null,
      createdAt: DateTime.now().toIso8601String(),
    );
    _guardianTokens.add(row);
    return (rawToken: 'fake-raw-token-$_tokenCounter', row: row);
  }

  @override
  Future<void> revokeGuardianToken(String teacherId, String tokenId) async {
    await _delay();
    final index = _guardianTokens.indexWhere((t) => t.id == tokenId);
    if (index >= 0) {
      final old = _guardianTokens[index];
      _guardianTokens[index] = GuardianAccessToken(
        id: old.id,
        teacherId: old.teacherId,
        guardianId: old.guardianId,
        studentId: old.studentId,
        expiresAt: old.expiresAt,
        revokedAt: DateTime.now().toIso8601String(),
        lastUsedAt: old.lastUsedAt,
        createdAt: old.createdAt,
      );
    }
  }

  @override
  Future<List<StudentAccessToken>> studentTokens(
    String teacherId, {
    String? studentId,
  }) async {
    await _delay();
    return _studentTokens
        .where(
          (t) =>
              t.teacherId == teacherId &&
              (studentId == null || t.studentId == studentId),
        )
        .toList();
  }

  @override
  Future<({String rawToken, StudentAccessToken row})> createStudentToken(
    String teacherId,
    String studentId, {
    int ttlDays = 30,
  }) async {
    await _delay();
    _tokenCounter++;
    final row = StudentAccessToken(
      id: 'stt-fake-$_tokenCounter',
      teacherId: teacherId,
      studentId: studentId,
      expiresAt: DateTime.now()
          .add(Duration(days: ttlDays))
          .toIso8601String(),
      revokedAt: null,
      lastUsedAt: null,
      createdAt: DateTime.now().toIso8601String(),
    );
    _studentTokens.add(row);
    return (rawToken: 'fake-raw-token-$_tokenCounter', row: row);
  }

  @override
  Future<void> revokeStudentToken(String teacherId, String tokenId) async {
    await _delay();
    final index = _studentTokens.indexWhere((t) => t.id == tokenId);
    if (index >= 0) {
      final old = _studentTokens[index];
      _studentTokens[index] = StudentAccessToken(
        id: old.id,
        teacherId: old.teacherId,
        studentId: old.studentId,
        expiresAt: old.expiresAt,
        revokedAt: DateTime.now().toIso8601String(),
        lastUsedAt: old.lastUsedAt,
        createdAt: old.createdAt,
      );
    }
  }

  @override
  Future<List<PortalAccount>> accounts(String teacherId) async {
    await _delay();
    return _accounts.where((a) => a.teacherId == teacherId).toList();
  }

  @override
  Future<({String accountId, String username})> upsertAccount(
    String teacherId,
    PortalAccountRole role,
    String targetId,
    String password,
  ) async {
    await _delay();
    return (
      accountId: 'acc-fake-new',
      username: role == PortalAccountRole.guardian
          ? 'guardian-demo'
          : 'student-demo',
    );
  }

  @override
  Future<void> setAccountActive(String accountId, bool active) async {
    await _delay();
  }

  @override
  Future<void> revokeAccountSessions(String accountId) async {
    await _delay();
  }

  @override
  Future<void> submitProof(
    String rawToken,
    String studentId, {
    required double amount,
    required PaymentMethod method,
    required List<int> imageBytes,
    required String ext,
  }) async {
    await _delay();
  }

  @override
  Future<List<PortalProof>> proofs(
    String rawToken,
    String studentId,
  ) async {
    await _delay();
    return List.of(_proofs);
  }

  @override
  Future<PortalNotificationsResult> notifications(
    String rawToken,
    String studentId,
  ) async {
    await _delay();
    return PortalNotificationsResult(
      notifications: List.of(_notifications),
      unreadCount: _notifications.where((n) => n.readAt == null).length,
    );
  }

  @override
  Future<int> markNotificationsRead(
    String rawToken,
    String studentId, [
    List<String>? ids,
  ]) async {
    await _delay();
    return 0;
  }
}
