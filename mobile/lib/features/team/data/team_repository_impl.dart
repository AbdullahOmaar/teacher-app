import 'dart:async';

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/team/data/team_repository.dart';
import 'package:mister/features/team/domain/models/team.dart';

/// أعمدة الاستعلام حرفيًا من الويب (`MEMBER_COLS` — `auth/api.ts:777`).
const memberCols =
    'id, teacher_id, user_id, invited_email, role, permissions, status, created_at, updated_at';

/// تنفيذ TeamRepository الحقيقي — عقود v3.6 §9-8.
/// كل الطفرات على `teacher_members` مباشرة عبر الخدمة الوحيدة
/// (بلا RPC عدا فحص `teacher_account_exists`)؛ وكل طفرة ناجحة
/// تسجّل حدثها نار-وانسى عبر `ActivityWriter` (لا ترمي أبدًا —
/// عقد `logActivity` في الويب). ادعاء الدعوات (`member_joined`)
/// حلّ مصادقة — خارج هذا الريبو.
class TeamRepositoryImpl implements TeamRepository {
  TeamRepositoryImpl(this._service, this._plans, this._activity);

  final SupabaseService _service;
  final PlanRepository _plans;
  final ActivityWriter _activity;

  @override
  Future<List<TeamMember>> members(String teacherId) async {
    final rows = await _service.select(
      'teacher_members',
      columns: memberCols,
      filters: {'teacher_id': teacherId},
    );
    return rows.map(TeacherMember.fromJson).toList();
  }

  @override
  Future<TeamLimits?> limits(String teacherId) async {
    final used = (await members(teacherId)).length;
    final entitlements = await _plans.myEntitlements(teacherId);
    if (entitlements == null) return null;
    return TeamLimits.resolve(
      used: used,
      maxTeamMembers: entitlements.limits.maxTeamMembers,
    );
  }

  @override
  Future<void> invite(String teacherId, InviteInput input) async {
    if (input.userId != null) {
      await _inviteById(teacherId, input.userId!, input.permissions);
    } else if (input.email != null) {
      await _inviteByEmail(teacherId, input.email!, input.permissions);
    } else {
      throw ArgumentError('InviteInput: userId أو email واحد فقط');
    }
  }

  /// مرآة `inviteAssistant` (`auth/api.ts:1073`).
  Future<void> _inviteById(
    String teacherId,
    String rawId,
    MemberPermissions perms,
  ) async {
    final assistantId = rawId.trim();
    // فحص الوجود الصريح أولًا (MR-D23 — 0084): فشل الفحص نفسه
    // (شبكة) لا يُترجم لـ«غير موجود» — نكمل للإدراج وقيد 23503
    // هو الضمان الأخير.
    bool? exists;
    try {
      exists = await _service.rpcScalar<bool>(
        'teacher_account_exists',
        {'p_user_id': assistantId},
      );
    } on AppError {
      exists = null;
    }
    if (exists == false) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'auth_auth_api_assistant_id_not_found',
      );
    }
    try {
      final row = await _service.insertRow('teacher_members', {
        'teacher_id': teacherId,
        'user_id': assistantId,
        'role': 'assistant',
        'permissions': perms.toJson(),
        'status': 'active',
      });
      final member = TeacherMember.fromJson(row);
      unawaited(
        _activity.logActivity(
          teacherId,
          ActivityEvent(
            type: ActivityEventType.memberInvited,
            entityType: 'teacher_member',
            entityId: member.id,
            entityLabel: assistantId,
            details: {
              'invited_via': 'user_id',
              'member_user_id': assistantId,
            },
          ),
        ),
      );
    } on AppError catch (e) {
      throw _mapInviteByIdError(e);
    }
  }

  AppError _mapInviteByIdError(AppError e) {
    if (e.postgresCode == '23505') {
      return const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'auth_auth_api_assistant_already_added',
      );
    }
    if (e.postgresCode == '23503') {
      return const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'auth_auth_api_assistant_id_not_found',
      );
    }
    return e;
  }

  /// مرآة `inviteAssistantByEmail` (`auth/api.ts:1145`).
  Future<void> _inviteByEmail(
    String teacherId,
    String rawEmail,
    MemberPermissions perms,
  ) async {
    final email = normalizeInviteEmail(rawEmail);
    if (!inviteEmailRe.hasMatch(email)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'auth_auth_api_invite_email_invalid',
      );
    }
    // الفحوصات الودودة أولًا (بريد عضو قائم / دعوة معلّقة مكررة) —
    // والقيد الفريد الجزئي في القاعدة هو الضمان الأخير ضد السباقات.
    final rows = await _service.select(
      'teacher_members',
      columns: memberCols,
      filters: {'teacher_id': teacherId, 'invited_email': email},
    );
    final existing = rows.map(TeacherMember.fromJson).toList();
    if (existing.any((m) => m.userId != null)) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'auth_auth_api_assistant_already_member',
      );
    }
    if (existing.any(
      (m) => m.userId == null && m.status == MemberStatus.invited,
    )) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'auth_auth_api_invite_pending_long',
      );
    }
    try {
      final row = await _service.insertRow('teacher_members', {
        'teacher_id': teacherId,
        'user_id': null,
        'invited_email': email,
        'role': 'assistant',
        'permissions': perms.toJson(),
        'status': 'invited',
      });
      final member = TeacherMember.fromJson(row);
      unawaited(
        _activity.logActivity(
          teacherId,
          ActivityEvent(
            type: ActivityEventType.memberInvited,
            entityType: 'teacher_member',
            entityId: member.id,
            entityLabel: email,
            details: {'invited_via': 'email', 'invited_email': email},
          ),
        ),
      );
    } on AppError catch (e) {
      if (e.postgresCode == '23505') {
        throw const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'auth_auth_api_invite_pending_short',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> cancelInvite(String teacherId, String inviteId) async {
    final before = await _memberRow(teacherId, inviteId);
    await _service.deleteRowIsNull(
      'teacher_members',
      filters: {'teacher_id': teacherId, 'id': inviteId},
      nullColumn: 'user_id',
    );
    unawaited(
      _activity.logActivity(
        teacherId,
        ActivityEvent(
          type: ActivityEventType.memberInviteCancelled,
          entityType: 'teacher_member',
          entityId: inviteId,
          entityLabel: before?.invitedEmail,
          details: before?.invitedEmail != null
              ? {'invited_email': before!.invitedEmail}
              : const {},
        ),
      ),
    );
  }

  @override
  Future<void> setPermissions(
    String teacherId,
    String memberId,
    MemberPermissions perms,
  ) async {
    await _service.updateRow(
      'teacher_members',
      {'permissions': perms.toJson()},
      filters: {'teacher_id': teacherId, 'id': memberId},
    );
    unawaited(
      _activity.logActivity(
        teacherId,
        ActivityEvent(
          type: ActivityEventType.memberPermissionsUpdated,
          entityType: 'teacher_member',
          entityId: memberId,
          details: {'permissions': perms.toJson()},
        ),
      ),
    );
  }

  @override
  Future<void> setSuspended(
    String teacherId,
    String memberId,
    bool suspended,
  ) async {
    final before = await _memberRow(teacherId, memberId);
    try {
      await _service.updateRow(
        'teacher_members',
        {'status': suspended ? 'suspended' : 'active'},
        filters: {
          'teacher_id': teacherId,
          'id': memberId,
          'status': suspended ? 'active' : 'suspended',
        },
      );
    } on AppError catch (e) {
      // لا صف مطابق لشرط الحالة (سباق حالة قديمة — العضو موقوف
      // أصلًا أو مفعّل أصلًا): تحديث الويب لا يفحص عدد الصفوف
      // فيسجّل الحدث رغم ذلك؛ نكمل للتسجيل بنفس المعنى.
      if (e.postgresCode != 'PGRST116') rethrow;
    }
    final (:label, :details) = _labelAndDetails(before);
    unawaited(
      _activity.logActivity(
        teacherId,
        ActivityEvent(
          type: suspended
              ? ActivityEventType.memberSuspended
              : ActivityEventType.memberReactivated,
          entityType: 'teacher_member',
          entityId: memberId,
          entityLabel: label,
          details: details,
        ),
      ),
    );
  }

  @override
  Future<void> remove(String teacherId, String memberId) async {
    final before = await _memberRow(teacherId, memberId);
    await _service.deleteRow(
      'teacher_members',
      filters: {'teacher_id': teacherId, 'id': memberId},
    );
    final (:label, :details) = _labelAndDetails(before);
    unawaited(
      _activity.logActivity(
        teacherId,
        ActivityEvent(
          type: ActivityEventType.memberRemoved,
          entityType: 'teacher_member',
          entityId: memberId,
          entityLabel: label,
          details: details,
        ),
      ),
    );
  }

  /// قراءة الصف قبل الطفرة — للتسمية في حدث النشاط
  /// (مرآة `beforeRow` في الويب).
  Future<TeacherMember?> _memberRow(String teacherId, String memberId) async {
    final rows = await _service.select(
      'teacher_members',
      columns: memberCols,
      filters: {'teacher_id': teacherId, 'id': memberId},
    );
    if (rows.isEmpty) return null;
    return TeacherMember.fromJson(rows.first);
  }

  /// التسمية والتفاصيل من الصف السابق — مرآة الويب حرفيًا:
  /// التسمية = `invited_email ?? user_id`؛ التفاصيل تحمل
  /// المفتاح الحاضر فقط من الاثنين.
  ({String? label, Map<String, Object?> details}) _labelAndDetails(
    TeacherMember? before,
  ) {
    return (
      label: before?.invitedEmail ?? before?.userId,
      details: {
        if (before?.invitedEmail != null)
          'invited_email': before!.invitedEmail,
        if (before?.userId != null) 'member_user_id': before!.userId,
      },
    );
  }

  static bool _isMissingRpc(AppError e) =>
      e.postgresCode == 'PGRST202' ||
      e.postgresCode == '42883' ||
      e.arbKey == 'common_schema_missing';

  @override
  Future<Map<String, TeamDirectoryEntry>> directory(String teacherId) async {
    try {
      final rows = await _service.rpcList('my_team_directory', {
        'p_teacher_id': teacherId,
      });
      return parseTeamDirectory(rows);
    } catch (_) {
      // مرآة الويب: أي خطأ في الدليل = خريطة فاضية، والعرض يرجع
      // لبريد الدعوة أو وسم «مساعد» — لا خطأ يصل للمستخدم.
      return const {};
    }
  }

  @override
  Future<FoundAccount?> findAccountByHandle(String handle) async {
    try {
      final row = await _service.rpc('find_account_by_handle', {
        'p_handle': handle,
      });
      return parseFoundAccount(row);
    } on AppError catch (e) {
      if (_isMissingRpc(e)) return null;
      rethrow;
    }
  }

  @override
  Future<FoundAccount?> findAccountByPhone(String phone) async {
    try {
      final row = await _service.rpc('find_account_by_phone', {
        'p_phone': normalizeEgPhoneInput(phone),
      });
      return parseFoundAccount(row);
    } on AppError catch (e) {
      if (_isMissingRpc(e)) return null;
      rethrow;
    }
  }
}
