import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/domain/models/team.dart';

/// بيانات الفريق المحمّلة — الأعضاء (`user_id != null`) منفصلون
/// عن المعلّقة (`user_id == null && status == invited`) كما TeamPage.
class TeamData {
  const TeamData({
    required this.members,
    required this.pending,
    required this.limits,
    this.directory = const {},
  });

  final List<TeamMember> members;
  final List<TeamMember> pending;

  /// null = الحد غير معروف (استحقاقات غائبة — يُخفى سطر الحد).
  final TeamLimits? limits;

  /// دليل أسماء/يوزرنيمات الأعضاء (0108) — فاضي عند غيابه.
  final Map<String, TeamDirectoryEntry> directory;
}

class TeamState {
  const TeamState({
    this.status = const UiState.loading(),
    this.isOwner = false,
    this.loaded = false,
    this.emailPerms = MemberPermissions.defaults,
    this.idPerms = MemberPermissions.defaults,
    this.email = '',
    this.assistantId = '',
    this.addMethod = TeamAddMethod.handle,
    this.savingEmail = false,
    this.savingId = false,
    this.savingMemberIds = const {},
    this.confirmSuspendIds = const {},
    this.confirmRemoveIds = const {},
    this.confirmCancelIds = const {},
    this.emailMessageKey,
    this.emailErrorKey,
    this.idMessageKey,
    this.idErrorKey,
    this.rowErrorKey,
    this.clearEmailNonce = 0,
    this.clearIdNonce = 0,
  });

  /// حالة الفريق (تحميل/بيانات/خطأ).
  final UiState<TeamData> status;

  /// هل المستخدم الحالي مالك السنتر — الشاشة مالك فقط (مرآة
  /// `TeamPage.tsx`: `ownTeacher && isOwnerWorkspace`).
  final bool isOwner;

  /// اكتمل فحص المالك + التحميل (قبلها شاشة تحميل).
  final bool loaded;

  /// صلاحيات نموذجي الدعوة (الافتراضية `ASSISTANT_DEFAULT_PERMISSIONS`).
  final MemberPermissions emailPerms;
  final MemberPermissions idPerms;

  /// حقول النموذجين (تُزامَن من الـView عند كل تغيير).
  final String email;
  final String assistantId;

  /// طريقة إضافة العضو الموجود: يوزرنيم أو تليفون (لا UUID خام).
  final TeamAddMethod addMethod;

  final bool savingEmail;
  final bool savingId;

  /// أعضاء قيد حفظ صلاحية/إيقاف/إزالة (تعطيل أزرارهم).
  final Set<String> savingMemberIds;

  /// تأكيدات من خطوتين — الضغطة الأولى تفعّلها فقط.
  final Set<String> confirmSuspendIds;
  final Set<String> confirmRemoveIds;
  final Set<String> confirmCancelIds;

  /// مفاتيح ARB لرسائل النموذجين (نجاح/خطأ) — الـView تترجمها.
  final String? emailMessageKey;
  final String? emailErrorKey;
  final String? idMessageKey;
  final String? idErrorKey;

  /// مفتاح ARB لخطأ آخر أمر على صف عضو/دعوة.
  final String? rowErrorKey;

  /// عدّادا مسح حقلي النموذجين بعد نجاح (الـView تستمع لهما).
  final int clearEmailNonce;
  final int clearIdNonce;

  TeamData? get data => switch (status) {
        UiData(value: final d) => d,
        _ => null,
      };

  TeamState copyWith({
    UiState<TeamData>? status,
    bool? isOwner,
    bool? loaded,
    MemberPermissions? emailPerms,
    MemberPermissions? idPerms,
    String? email,
    String? assistantId,
    TeamAddMethod? addMethod,
    bool? savingEmail,
    bool? savingId,
    Set<String>? savingMemberIds,
    Set<String>? confirmSuspendIds,
    Set<String>? confirmRemoveIds,
    Set<String>? confirmCancelIds,
    String? emailMessageKey,
    bool clearEmailMessageKey = false,
    String? emailErrorKey,
    bool clearEmailErrorKey = false,
    String? idMessageKey,
    bool clearIdMessageKey = false,
    String? idErrorKey,
    bool clearIdErrorKey = false,
    String? rowErrorKey,
    bool clearRowErrorKey = false,
    int? clearEmailNonce,
    int? clearIdNonce,
  }) =>
      TeamState(
        status: status ?? this.status,
        isOwner: isOwner ?? this.isOwner,
        loaded: loaded ?? this.loaded,
        emailPerms: emailPerms ?? this.emailPerms,
        idPerms: idPerms ?? this.idPerms,
        email: email ?? this.email,
        assistantId: assistantId ?? this.assistantId,
        addMethod: addMethod ?? this.addMethod,
        savingEmail: savingEmail ?? this.savingEmail,
        savingId: savingId ?? this.savingId,
        savingMemberIds: savingMemberIds ?? this.savingMemberIds,
        confirmSuspendIds: confirmSuspendIds ?? this.confirmSuspendIds,
        confirmRemoveIds: confirmRemoveIds ?? this.confirmRemoveIds,
        confirmCancelIds: confirmCancelIds ?? this.confirmCancelIds,
        emailMessageKey: clearEmailMessageKey
            ? null
            : (emailMessageKey ?? this.emailMessageKey),
        emailErrorKey:
            clearEmailErrorKey ? null : (emailErrorKey ?? this.emailErrorKey),
        idMessageKey:
            clearIdMessageKey ? null : (idMessageKey ?? this.idMessageKey),
        idErrorKey: clearIdErrorKey ? null : (idErrorKey ?? this.idErrorKey),
        rowErrorKey:
            clearRowErrorKey ? null : (rowErrorKey ?? this.rowErrorKey),
        clearEmailNonce: clearEmailNonce ?? this.clearEmailNonce,
        clearIdNonce: clearIdNonce ?? this.clearIdNonce,
      );
}

/// فيوموديل شاشة إدارة الفريق (F3-T10 — عقود v3.6 §9-8).
///
/// مرآة `TeamPage.tsx` + `TeamSection.tsx`: مالك فقط (المقارنة
/// `currentWorkspace().ownerUserId == currentUserId` — نفس نمط
/// شاشة مفتاح المساعد)؛ ومعرّف الفريق = السنتر المُدار
/// (`pickManagedCentre` عبر `TeacherRepository` — لا
/// `currentTeacherId` وحده)؛ والفحوصات الودودة قبل الإرسال
/// (الحدّ/الصيغة/«مش أنا») والرسائل لكل نموذج على حدة.
class TeamViewModel extends Notifier<TeamState> {
  @override
  TeamState build() {
    Future.microtask(load);
    return const TeamState();
  }

  TeamRepository get _repo => ref.read(teamRepositoryProvider);

  TeacherRepository get _teachers => ref.read(teacherRepositoryProvider);

  /// معرّف الفريق المحلول في `load` (السنتر المُدار) — يُعاد
  /// حلّه عند غيابه (قبل أول تحميل ناجح).
  String? _teacherId;

  Future<String> _teamTeacherId() async {
    final cached = _teacherId;
    if (cached != null) return cached;
    final managed = await _teachers.managedCentre();
    final uid = ref.read(authGatewayProvider).currentUserId;
    return _teacherId = managed?.id ?? uid ?? '';
  }

  Future<TeamData> _fetchData(String teacherId) async {
    final rows = await _repo.members(teacherId);
    TeamLimits? limits;
    try {
      limits = await _repo.limits(teacherId);
    } on AppError {
      // سطر الحد مساعد — فشل قراءته لا يكسر الشاشة؛ يُخفى
      // (التريجر 0064 الضمان الصلب خادميًا).
      limits = null;
    }
    Map<String, TeamDirectoryEntry> directory;
    try {
      directory = await _repo.directory(teacherId);
    } catch (_) {
      directory = const {};
    }
    return TeamData(
      directory: directory,
      members: rows.where((m) => m.userId != null).toList(),
      pending: rows
          .where((m) => m.userId == null && m.status == MemberStatus.invited)
          .toList(),
      limits: limits,
    );
  }

  Future<void> load() async {
    // إعادة المحاولة تبدأ من حالة تحميل نظيفة (QA #187): بلا
    // `loaded: false` هنا، إعادة المحاولة بعد فشل أول تحميل
    // تعرض «مالك فقط» لحظيًا (`isOwner` القديم false) أثناء
    // انتظار الشبكة.
    state = state.copyWith(
      status: const UiState.loading(),
      loaded: false,
    );
    try {
      final workspace = await _teachers.currentWorkspace();
      final gateway = ref.read(authGatewayProvider);
      final uid = gateway.currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      state = state.copyWith(isOwner: isOwner, loaded: true);
      if (!isOwner) return;
      final teacherId = await _teamTeacherId();
      final data = await _fetchData(teacherId);
      state = state.copyWith(status: UiState.data(data));
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e), loaded: true);
    } catch (_) {
      state = state.copyWith(
        status: UiState.error(AppError.unknown()),
        loaded: true,
      );
    }
  }

  /// إعادة قراءة القائمة بعد طفرة ناجحة (بلا وميض تحميل)؛
  /// فشلها لا يمحو رسالة النجاح — القائمة القديمة تبقى حتى
  /// التحميل التالي.
  Future<void> _reload() async {
    try {
      final teacherId = await _teamTeacherId();
      final data = await _fetchData(teacherId);
      state = state.copyWith(status: UiState.data(data));
    } on AppError {
      // تبقى القائمة القديمة — التحميل التالي يحدّثها.
    }
  }

  void setEmail(String email) {
    state = state.copyWith(email: email, clearEmailErrorKey: true);
  }

  void setAssistantId(String assistantId) {
    state = state.copyWith(assistantId: assistantId, clearIdErrorKey: true);
  }

  void setAddMethod(TeamAddMethod method) {
    state = state.copyWith(
      addMethod: method,
      clearIdErrorKey: true,
      clearIdMessageKey: true,
    );
  }

  void toggleEmailPerm(String key) {
    state = state.copyWith(
      emailPerms: state.emailPerms.toggled(key),
      clearEmailErrorKey: true,
      clearEmailMessageKey: true,
    );
  }

  void toggleIdPerm(String key) {
    state = state.copyWith(
      idPerms: state.idPerms.toggled(key),
      clearIdErrorKey: true,
      clearIdMessageKey: true,
    );
  }

  /// الدعوة بالبريد — مرآة `handleEmailInvite` في `TeamPage.tsx`.
  Future<void> inviteByEmail() async {
    if (state.savingEmail) return;
    if (state.data?.limits?.atLimit == true) {
      state = state.copyWith(
        emailErrorKey: 'settings_team_limit_reached',
        clearEmailMessageKey: true,
      );
      return;
    }
    final email = normalizeInviteEmail(state.email);
    if (!inviteEmailRe.hasMatch(email)) {
      state = state.copyWith(
        emailErrorKey: 'settings_email_invite_invalid',
        clearEmailMessageKey: true,
      );
      return;
    }
    final ownEmail = ref.read(authGatewayProvider).currentUserEmail;
    if (ownEmail != null && email == normalizeInviteEmail(ownEmail)) {
      state = state.copyWith(
        emailErrorKey: 'settings_email_invite_own',
        clearEmailMessageKey: true,
      );
      return;
    }
    state = state.copyWith(
      savingEmail: true,
      clearEmailErrorKey: true,
      clearEmailMessageKey: true,
    );
    try {
      final teacherId = await _teamTeacherId();
      await _repo.invite(
        teacherId,
        InviteInput.byEmail(email: email, permissions: state.emailPerms),
      );
      state = state.copyWith(
        email: '',
        clearEmailNonce: state.clearEmailNonce + 1,
        emailMessageKey: 'settings_email_invite_created',
      );
      await _reload();
    } on AppError catch (e) {
      state = state.copyWith(emailErrorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(emailErrorKey: 'settings_email_invite_failed');
    } finally {
      state = state.copyWith(savingEmail: false);
    }
  }

  /// الإضافة باليوزرنيم/التليفون — مرآة `handleInvite` في
  /// `TeamPage.tsx`: الحلّ داخلي بالكامل والـUUID لا يظهر أبدًا؛
  /// غياب دالة الحل = حالة «لسه مش مفعّلة» المصممة.
  Future<void> inviteById() async {
    if (state.savingId) return;
    if (state.data?.limits?.atLimit == true) {
      state = state.copyWith(
        idErrorKey: 'settings_team_limit_reached',
        clearIdMessageKey: true,
      );
      return;
    }
    final typed = state.assistantId.trim();
    final String unavailableKey;
    final String notFoundKey;
    final Future<FoundAccount?> Function() resolve;
    if (state.addMethod == TeamAddMethod.phone) {
      if (!isValidEgPhone(typed)) {
        state = state.copyWith(
          idErrorKey: 'settings_invite_invalid_phone',
          clearIdMessageKey: true,
        );
        return;
      }
      resolve = () => _repo.findAccountByPhone(typed);
      unavailableKey = 'settings_invite_phone_unavailable';
      notFoundKey = 'settings_invite_phone_not_found';
    } else {
      final handle = normalizeHandleInput(
        typed.startsWith('@') ? typed.substring(1) : typed,
      );
      if (!isValidHandle(handle) || isReservedHandle(handle)) {
        state = state.copyWith(
          idErrorKey: 'settings_invite_invalid_id',
          clearIdMessageKey: true,
        );
        return;
      }
      resolve = () => _repo.findAccountByHandle(handle);
      unavailableKey = 'settings_invite_handle_unavailable';
      notFoundKey = 'settings_invite_handle_not_found';
    }
    state = state.copyWith(
      savingId: true,
      clearIdErrorKey: true,
      clearIdMessageKey: true,
    );
    try {
      final found = await resolve();
      if (found == null) {
        state = state.copyWith(idErrorKey: unavailableKey);
        return;
      }
      if (!found.found || found.accountId == null) {
        state = state.copyWith(idErrorKey: notFoundKey);
        return;
      }
      final uid = ref.read(authGatewayProvider).currentUserId;
      if (uid != null && found.accountId == uid) {
        state = state.copyWith(idErrorKey: 'settings_invite_own_id');
        return;
      }
      final teacherId = await _teamTeacherId();
      await _repo.invite(
        teacherId,
        InviteInput.byId(
          userId: found.accountId!,
          permissions: state.idPerms,
        ),
      );
      state = state.copyWith(
        assistantId: '',
        clearIdNonce: state.clearIdNonce + 1,
        idMessageKey: 'settings_invite_added',
      );
      await _reload();
    } on AppError catch (e) {
      state = state.copyWith(idErrorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(idErrorKey: 'settings_invite_add_failed');
    } finally {
      state = state.copyWith(savingId: false);
    }
  }

  /// تبديل صلاحية عضو — مرآة `toggleMemberPerm` في `TeamSection.tsx`
  /// (معطّل عند الإيقاف/الحفظ؛ المالية مقفلة في `toggled` نفسه).
  Future<void> toggleMemberPerm(TeamMember member, String key) async {
    if (state.savingMemberIds.contains(member.id) ||
        member.status == MemberStatus.suspended) {
      return;
    }
    final updated = member.permissions.toggled(key);
    state = state.copyWith(
      savingMemberIds: {...state.savingMemberIds, member.id},
      clearRowErrorKey: true,
    );
    try {
      final teacherId = await _teamTeacherId();
      await _repo.setPermissions(teacherId, member.id, updated);
      await _reload();
    } catch (_) {
      state = state.copyWith(rowErrorKey: 'settings_perm_save_failed_toast');
    } finally {
      state = state.copyWith(
        savingMemberIds:
            state.savingMemberIds.where((id) => id != member.id).toSet(),
      );
    }
  }

  /// الإيقاف بتأكيد خطوتين (مرآة `TeamSection.tsx`).
  Future<void> suspend(TeamMember member) async {
    if (state.savingMemberIds.contains(member.id)) return;
    if (!state.confirmSuspendIds.contains(member.id)) {
      state = state.copyWith(
        confirmSuspendIds: {...state.confirmSuspendIds, member.id},
      );
      return;
    }
    state = state.copyWith(
      savingMemberIds: {...state.savingMemberIds, member.id},
      confirmSuspendIds:
          state.confirmSuspendIds.where((id) => id != member.id).toSet(),
      clearRowErrorKey: true,
    );
    try {
      final teacherId = await _teamTeacherId();
      await _repo.setSuspended(teacherId, member.id, true);
      await _reload();
    } catch (_) {
      state = state.copyWith(
        rowErrorKey: 'settings_suspend_member_failed_toast',
      );
    } finally {
      state = state.copyWith(
        savingMemberIds:
            state.savingMemberIds.where((id) => id != member.id).toSet(),
      );
    }
  }

  /// إعادة التفعيل — بلا تأكيد (مرآة `TeamSection.tsx`).
  Future<void> reactivate(TeamMember member) async {
    if (state.savingMemberIds.contains(member.id)) return;
    state = state.copyWith(
      savingMemberIds: {...state.savingMemberIds, member.id},
      clearRowErrorKey: true,
    );
    try {
      final teacherId = await _teamTeacherId();
      await _repo.setSuspended(teacherId, member.id, false);
      await _reload();
    } catch (_) {
      state = state.copyWith(
        rowErrorKey: 'settings_reactivate_member_failed_toast',
      );
    } finally {
      state = state.copyWith(
        savingMemberIds:
            state.savingMemberIds.where((id) => id != member.id).toSet(),
      );
    }
  }

  /// الإزالة بتأكيد خطوتين (مرآة `TeamSection.tsx`).
  Future<void> remove(TeamMember member) async {
    if (state.savingMemberIds.contains(member.id)) return;
    if (!state.confirmRemoveIds.contains(member.id)) {
      state = state.copyWith(
        confirmRemoveIds: {...state.confirmRemoveIds, member.id},
      );
      return;
    }
    state = state.copyWith(
      savingMemberIds: {...state.savingMemberIds, member.id},
      confirmRemoveIds:
          state.confirmRemoveIds.where((id) => id != member.id).toSet(),
      clearRowErrorKey: true,
    );
    try {
      final teacherId = await _teamTeacherId();
      await _repo.remove(teacherId, member.id);
      await _reload();
    } catch (_) {
      state = state.copyWith(rowErrorKey: 'settings_remove_member_failed_toast');
    } finally {
      state = state.copyWith(
        savingMemberIds:
            state.savingMemberIds.where((id) => id != member.id).toSet(),
      );
    }
  }

  /// إلغاء دعوة معلّقة بتأكيد خطوتين (مرآة `TeamSection.tsx`).
  Future<void> cancelInvite(TeamMember invite) async {
    if (state.savingMemberIds.contains(invite.id)) return;
    if (!state.confirmCancelIds.contains(invite.id)) {
      state = state.copyWith(
        confirmCancelIds: {...state.confirmCancelIds, invite.id},
      );
      return;
    }
    state = state.copyWith(
      savingMemberIds: {...state.savingMemberIds, invite.id},
      confirmCancelIds:
          state.confirmCancelIds.where((id) => id != invite.id).toSet(),
      clearRowErrorKey: true,
    );
    try {
      final teacherId = await _teamTeacherId();
      await _repo.cancelInvite(teacherId, invite.id);
      await _reload();
    } catch (_) {
      state = state.copyWith(
        rowErrorKey: 'settings_cancel_invite_failed_toast',
      );
    } finally {
      state = state.copyWith(
        savingMemberIds:
            state.savingMemberIds.where((id) => id != invite.id).toSet(),
      );
    }
  }

  void cancelSuspendConfirm(String memberId) {
    if (state.confirmSuspendIds.contains(memberId)) {
      state = state.copyWith(
        confirmSuspendIds:
            state.confirmSuspendIds.where((id) => id != memberId).toSet(),
      );
    }
  }

  void cancelRemoveConfirm(String memberId) {
    if (state.confirmRemoveIds.contains(memberId)) {
      state = state.copyWith(
        confirmRemoveIds:
            state.confirmRemoveIds.where((id) => id != memberId).toSet(),
      );
    }
  }

  void cancelCancelConfirm(String inviteId) {
    if (state.confirmCancelIds.contains(inviteId)) {
      state = state.copyWith(
        confirmCancelIds:
            state.confirmCancelIds.where((id) => id != inviteId).toSet(),
      );
    }
  }
}

final teamViewModelProvider =
    NotifierProvider<TeamViewModel, TeamState>(TeamViewModel.new);
