// تنفيذ وهمي لـ PortalRepository — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. بيانات عيّنة ثابتة بلا شبكة.
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

class FakePortalRepository implements PortalRepository {
  FakePortalRepository({
    List<GuardianAccessToken>? guardianTokens,
    List<StudentAccessToken>? studentTokens,
    List<PortalAccount>? accounts,
    this.linkedGuardianId = 'gdn-1',
    this.studentContent = const StudentPortalContent(),
    this.showStudentContent = true,
  }) {
    _guardianTokens = List.of(guardianTokens ?? [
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
      ],
    );
    _studentTokens = List.of(studentTokens ?? [
      const StudentAccessToken(
        id: 'stt-fake-1',
        teacherId: 't-1',
        studentId: 'st-1',
        expiresAt: '2026-12-29T00:00:00.000Z',
        revokedAt: null,
        lastUsedAt: null,
        createdAt: '2026-11-29T00:00:00.000Z',
      ),
      ],
    );
    _accounts = List.of(accounts ?? [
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
      ],
    );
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
      // تنبيه فاتورة: الفترة 'YYYY-MM' من الـRPC حرفيًا — العرض
      // بتسمية الشهر (periodLabel في الويب) لا الخام.
      const PortalNotification(
        id: 'notif-fake-2',
        kind: 'invoice_issued',
        eventAt: '2026-11-01T09:00:00.000Z',
        readAt: null,
        sessionDate: null,
        startTime: null,
        groupName: 'مجموعة تجريبية',
        invoicePeriod: '2026-11',
        invoiceTotal: 500,
        invoiceBalance: 300,
      ),
    ];
  }

  /// ولي الأمر المرتبط بالطالب التجريبي (شيت الروابط D2).
  final String? linkedGuardianId;

  late final List<GuardianAccessToken> _guardianTokens;
  late final List<StudentAccessToken> _studentTokens;
  late final List<PortalAccount> _accounts;
  late final List<PortalProof> _proofs;
  late final List<PortalNotification> _notifications;

  int _tokenCounter = 1;
  MyTeacherRating? _myRating;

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
      attendanceRate: 92,
      balance: 300,
      hasInvoices: true,
      groups: [
        PortalGroup(
          name: 'مجموعة تجريبية',
          days: [1, 3],
          startTime: '16:00:00',
          slots: [
            {'day': 1, 'start_time': '16:00:00'},
            {'day': 3, 'start_time': '16:00:00'},
          ],
          room: 'قاعة 1',
          links: [],
        ),
      ],
      latestScores: [
        PortalScore(
          title: 'اختبار الوحدة الأولى',
          date: '2026-11-25',
          score: 8,
          maxScore: 10,
        ),
        PortalScore(
          title: 'واجب الأسبوع',
          date: '2026-11-27',
          score: 9,
          maxScore: 10,
        ),
      ],
      notes: [
        PortalNote(date: '2026-11-26', text: 'مستواه ممتاز — يراجع الدرس قبل الحصة.'),
      ],
      recentAttendance: [
        PortalAttendance(date: '2026-11-28', groupName: 'مجموعة تجريبية', status: 'p'),
        PortalAttendance(date: '2026-11-26', groupName: 'مجموعة تجريبية', status: 'a'),
      ],
    );
  }

  final StudentPortalContent studentContent;
  final bool showStudentContent;

  @override
  Future<StudentPortalOverview> studentOverview(String rawToken) async {
    await _delay();
    return StudentPortalOverview(
      content: studentContent,
      studentName: 'طالب تجريبي',
      studentCode: 'T-001',
      studentGrade: 'الصف الثالث',
      activeGroupCount: 1,
      brand: const PortalBrand(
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
        StudentSectionKey.content: showStudentContent,
      },
      attendanceRate: 92,
      balance: 300,
      groups: const [
        PortalGroup(
          name: 'مجموعة تجريبية',
          days: [1, 3],
          startTime: '16:00:00',
          slots: [
            {'day': 1, 'start_time': '16:00:00'},
            {'day': 3, 'start_time': '16:00:00'},
          ],
          room: 'قاعة 1',
          links: [],
        ),
      ],
      upcomingSessions: const [
        StudentPortalSession(
          date: '2026-11-30',
          startTime: '16:00:00',
          durationMinutes: 60,
          kind: 'regular',
          groupName: 'مجموعة تجريبية',
          room: 'قاعة 1',
        ),
      ],
      homework: const [
        StudentPortalHomework(
          date: '2026-11-28',
          groupName: 'مجموعة تجريبية',
          status: 'p',
          homeworkDone: true,
        ),
        StudentPortalHomework(
          date: '2026-11-26',
          groupName: 'مجموعة تجريبية',
          status: 'p',
          homeworkDone: false,
        ),
      ],
      homeworkMarked: 2,
      homeworkSubmitted: 1,
      grades: const [
        StudentPortalGrade(
          title: 'اختبار الوحدة الأولى',
          type: 'exam',
          date: '2026-11-25',
          score: 8,
          maxScore: 10,
          passScore: 5,
          source: 'online',
        ),
        StudentPortalGrade(
          title: 'واجب الأسبوع',
          type: 'homework',
          date: '2026-11-27',
          score: 9,
          maxScore: 10,
          passScore: 5,
          source: 'manual',
        ),
      ],
      examResults: const [
        StudentPortalExamResult(
          title: 'اختبار الوحدة الأولى',
          attemptNo: 1,
          score: 8,
          maxScore: 10,
          pct: 80,
          submittedAt: '2026-11-25T16:20:00.000Z',
          scorePosted: true,
        ),
      ],
      invoices: const [
        StudentPortalInvoice(
          periodMonth: '2026-11-01',
          groupName: 'مجموعة تجريبية',
          total: 500,
          paid: 200,
          balance: 300,
          isPaid: false,
        ),
      ],
      recentPayments: const [
        StudentPortalPayment(
          amount: 200,
          method: PaymentMethod.vodafoneCash,
          paidOn: '2026-11-20',
          receiptNo: 'R-0001',
        ),
      ],
    );
  }

  @override
  Future<String?> guardianIdForStudent(
    String teacherId,
    String studentId,
  ) async {
    await _delay();
    return linkedGuardianId;
  }

  @override
  Future<List<GuardianAccessToken>> guardianTokens(
    String teacherId, {
    String? studentId,
  }) async {
    await _delay();
    // الأحدث أولًا كما التنفيذ الحقيقي (fetchTokenRows).
    return _guardianTokens
        .where(
          (t) =>
              t.teacherId == teacherId &&
              (studentId == null || t.studentId == studentId),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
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
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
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
    final username =
        role == PortalAccountRole.guardian ? 'guardian-demo' : 'student-demo';
    final index = _accounts.indexWhere(
      (a) =>
          a.teacherId == teacherId &&
          (role == PortalAccountRole.guardian
              ? a.guardianId == targetId
              : a.studentId == targetId),
    );
    final account = PortalAccount(
      id: index >= 0 ? _accounts[index].id : 'acc-fake-new',
      teacherId: teacherId,
      studentId: role == PortalAccountRole.student ? targetId : null,
      guardianId: role == PortalAccountRole.guardian ? targetId : null,
      role: role,
      username: username,
      isActive: true,
      lastLoginAt: index >= 0 ? _accounts[index].lastLoginAt : null,
      createdAt: '2026-11-29T00:00:00.000Z',
    );
    if (index >= 0) {
      _accounts[index] = account;
    } else {
      _accounts.add(account);
    }
    return (accountId: account.id, username: username);
  }

  @override
  Future<void> setAccountActive(String accountId, bool active) async {
    await _delay();
    final index = _accounts.indexWhere((a) => a.id == accountId);
    if (index < 0) return;
    final old = _accounts[index];
    _accounts[index] = PortalAccount(
      id: old.id,
      teacherId: old.teacherId,
      studentId: old.studentId,
      guardianId: old.guardianId,
      role: old.role,
      username: old.username,
      isActive: active,
      lastLoginAt: old.lastLoginAt,
      createdAt: old.createdAt,
    );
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
    // الإثبات المرسل يظهر في السجل «قيد مراجعة المدرس» كما الخادم.
    _proofs.insert(
      0,
      PortalProof(
        id: 'proof-fake-${_proofs.length + 1}',
        amount: amount,
        method: method,
        status: PaymentProofStatus.pending,
        rejectionReason: null,
        createdAt: '2026-11-29T00:00:00.000Z',
        reviewedAt: null,
      ),
    );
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
  Future<MyTeacherRating?> myGuardianRating(
    String rawToken,
    String studentId,
  ) async {
    await _delay();
    return _myRating;
  }

  @override
  Future<void> submitGuardianRating(
    String rawToken,
    String studentId, {
    required int stars,
    String? comment,
  }) async {
    await _delay();
    _myRating = MyTeacherRating(stars: stars, comment: comment);
  }

  @override
  Future<MyTeacherRating?> myStudentRating(String rawToken) async {
    await _delay();
    return _myRating;
  }

  @override
  Future<void> submitStudentRating(
    String rawToken, {
    required int stars,
    String? comment,
  }) async {
    await _delay();
    _myRating = MyTeacherRating(stars: stars, comment: comment);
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
