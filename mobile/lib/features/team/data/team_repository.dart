import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/team/domain/models/team.dart';

/// عقود v3.6 §9-8 — إدارة الفريق (G9 — F3-T10 ب).
/// `setRole` أُسقِط من العقد (v3.6): لا مقابل له في الويب إطلاقًا
/// (الدور `'assistant'` ثابت عند الإدراج)؛ و`MemberRole` يبقى
/// كنموذج قراءة على صف العضو بلا كتابة.
abstract interface class TeamRepository {
  /// كل الصفوف بلا فلتر حالة (`fetchTeamMembers` — `created_at`
  /// تصاعديًا)؛ الـViewModel يفصل الأعضاء عن المعلّقة كما TeamPage.
  Future<List<TeamMember>> members(String teacherId);

  /// `teamLimits` حرفيًا — العدّ أولًا ثم `myEntitlements`؛
  /// null ⇒ الحد غير معروف (يُخفى سطر الحد ويُتخطى الفحص الودود).
  Future<TeamLimits?> limits(String teacherId);

  /// مساران — واحد فقط من `userId`/`email` (انظر `InviteInput`).
  Future<void> invite(String teacherId, InviteInput input);

  /// إلغاء دعوة معلّقة — مرآة `cancelTeamInvite` (حذف بشرط
  /// `user_id IS NULL` + `member_invite_cancelled`).
  Future<void> cancelInvite(String teacherId, String inviteId);

  Future<void> setPermissions(
    String teacherId,
    String memberId,
    MemberPermissions perms,
  );

  /// `true` ⇒ إيقاف (`suspendTeamMember`) / `false` ⇒ تفعيل
  /// (`reactivateTeamMember`) — شرطا WHERE يحرسان المعلّقة.
  Future<void> setSuspended(String teacherId, String memberId, bool suspended);

  Future<void> remove(String teacherId, String memberId);

  /// دليل أسماء/يوزرنيمات الأعضاء (0108) — أي فشل/غياب دالة =
  /// خريطة فاضية (تدهور آمن؛ لا معرّف خام في العرض أبدًا).
  Future<Map<String, TeamDirectoryEntry>> directory(String teacherId);

  /// حلّ يوزرنيم لحسابه (0104) — null = الدالة غائبة/الحمولة
  /// مشوّهة، فيعرض المتصل حالة «لسه مش مفعّلة» المصممة.
  Future<FoundAccount?> findAccountByHandle(String handle);

  /// حلّ رقم تليفون مصري لحسابه (0109) — نفس عقد اليوزرنيم.
  Future<FoundAccount?> findAccountByPhone(String phone);
}

/// وهمي حتمي — لوضع تطوير الواجهة (`USE_FAKE_DATA`) والاختبارات:
/// عضو فعّال ببريد + دعوة معلّقة، حدّ 5 (المستخدم 2).
class FakeTeamRepository implements TeamRepository {
  FakeTeamRepository({this.maxTeamMembers = 5, this.entitlementsMissing = false});

  /// بلا أعضاء ولا دعوات — لاختبارات حالة الفراغ.
  FakeTeamRepository.empty()
      : maxTeamMembers = 5,
        entitlementsMissing = false {
    _rows.clear();
  }

  /// الحد الأقصى الوهمي — null = بلا حد (سطر الحد مخفي).
  final int? maxTeamMembers;

  /// true ⇒ `limits()` ترجع null (استحقاقات غائبة — الحد مخفي).
  final bool entitlementsMissing;

  /// خطأ يُرمى من كل الطرق (لفحص حالات الخطأ في الفيوموديل).
  AppError? errorToThrow;

  /// دليل وهمي قابل للضبط في الاختبارات (member_id → هوية).
  Map<String, TeamDirectoryEntry> directoryEntries = {
    'm-active-1': const TeamDirectoryEntry(
      displayName: 'مساعد الديمو',
      handle: 'demo.assistant',
    ),
  };

  /// حسابات وهمية قابلة للحل باليوزرنيم/التليفون في الاختبارات
  /// ووضع البيانات الوهمية؛ null = خدمة الحل غير مفعّلة.
  Map<String, FoundAccount>? accountsByHandle = {
    'demo.assistant': const FoundAccount(
      found: true,
      accountId: 'bbbbbbbb-cccc-dddd-eeee-ffffffffffff',
      displayName: 'مساعد الديمو',
      handle: 'demo.assistant',
    ),
  };
  Map<String, FoundAccount>? accountsByPhone = {
    '01001234567': const FoundAccount(
      found: true,
      accountId: 'bbbbbbbb-cccc-dddd-eeee-ffffffffffff',
      displayName: 'مساعد الديمو',
      handle: 'demo.assistant',
    ),
  };

  int _seq = 100;

  final List<TeacherMember> _rows = [
    TeacherMember(
      id: 'm-active-1',
      teacherId: 't1',
      userId: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
      invitedEmail: 'assistant@example.com',
      role: MemberRole.assistant,
      permissions: MemberPermissions.defaults,
      status: MemberStatus.active,
      createdAt: DateTime(2026, 11, 20),
      updatedAt: DateTime(2026, 11, 20),
    ),
    TeacherMember(
      id: 'm-pending-1',
      teacherId: 't1',
      invitedEmail: 'new@example.com',
      role: MemberRole.assistant,
      permissions: MemberPermissions.defaults,
      status: MemberStatus.invited,
      createdAt: DateTime(2026, 11, 27),
      updatedAt: DateTime(2026, 11, 27),
    ),
  ];

  void _maybeThrow() {
    final e = errorToThrow;
    if (e != null) throw e;
  }

  TeacherMember _copy(TeacherMember m, {
    MemberPermissions? permissions,
    MemberStatus? status,
  }) =>
      TeacherMember(
        id: m.id,
        teacherId: m.teacherId,
        userId: m.userId,
        invitedEmail: m.invitedEmail,
        role: m.role,
        permissions: permissions ?? m.permissions,
        status: status ?? m.status,
        createdAt: m.createdAt,
        updatedAt: m.updatedAt,
      );

  @override
  Future<List<TeamMember>> members(String teacherId) async {
    _maybeThrow();
    return List.of(_rows);
  }

  @override
  Future<TeamLimits?> limits(String teacherId) async {
    _maybeThrow();
    if (entitlementsMissing) return null;
    return TeamLimits.resolve(
      used: _rows.length,
      maxTeamMembers: maxTeamMembers,
    );
  }

  @override
  Future<void> invite(String teacherId, InviteInput input) async {
    _maybeThrow();
    final id = 'm-fake-${_seq++}';
    if (input.isById) {
      _rows.add(
        TeacherMember(
          id: id,
          teacherId: teacherId,
          userId: input.userId,
          role: MemberRole.assistant,
          permissions: input.permissions,
          status: MemberStatus.active,
          createdAt: DateTime(2026, 11, 28),
          updatedAt: DateTime(2026, 11, 28),
        ),
      );
    } else {
      _rows.add(
        TeacherMember(
          id: id,
          teacherId: teacherId,
          invitedEmail: input.email,
          role: MemberRole.assistant,
          permissions: input.permissions,
          status: MemberStatus.invited,
          createdAt: DateTime(2026, 11, 28),
          updatedAt: DateTime(2026, 11, 28),
        ),
      );
    }
  }

  @override
  Future<void> cancelInvite(String teacherId, String inviteId) async {
    _maybeThrow();
    _rows.removeWhere((m) => m.id == inviteId && m.userId == null);
  }

  @override
  Future<void> setPermissions(
    String teacherId,
    String memberId,
    MemberPermissions perms,
  ) async {
    _maybeThrow();
    final i = _rows.indexWhere((m) => m.id == memberId);
    if (i >= 0) _rows[i] = _copy(_rows[i], permissions: perms);
  }

  @override
  Future<void> setSuspended(
    String teacherId,
    String memberId,
    bool suspended,
  ) async {
    _maybeThrow();
    final i = _rows.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      _rows[i] = _copy(
        _rows[i],
        status: suspended ? MemberStatus.suspended : MemberStatus.active,
      );
    }
  }

  @override
  Future<void> remove(String teacherId, String memberId) async {
    _maybeThrow();
    _rows.removeWhere((m) => m.id == memberId);
  }

  @override
  Future<Map<String, TeamDirectoryEntry>> directory(String teacherId) async {
    _maybeThrow();
    return Map.of(directoryEntries);
  }

  @override
  Future<FoundAccount?> findAccountByHandle(String handle) async {
    _maybeThrow();
    final accounts = accountsByHandle;
    if (accounts == null) return null;
    return accounts[handle] ?? const FoundAccount(found: false);
  }

  @override
  Future<FoundAccount?> findAccountByPhone(String phone) async {
    _maybeThrow();
    final accounts = accountsByPhone;
    if (accounts == null) return null;
    return accounts[normalizeEgPhoneInput(phone)] ??
        const FoundAccount(found: false);
  }
}
