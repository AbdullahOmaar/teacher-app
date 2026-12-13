import 'dart:async';

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/phone/egyptian_phone.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/domain/group_slots.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/domain/session_resync.dart';

/// تنفيذ GroupsRepository — مرآة `src/features/groups/api.ts` +
/// `sessionResync.ts` حرفيًا: أعمدة الويب، تسامح غياب عمود slots
/// (مهاجرة 0070 — نمط #27)، تنظيف النصوص، بصمة/حذف آمن، تسجيل
/// نشاط الأرشفة/الحذف، وإعادة مزامنة الحصص (MR-D126).
class GroupsRepositoryImpl implements GroupsRepository {
  GroupsRepositoryImpl(this._service, {ActivityWriter? activityWriter})
      : _activityWriter = activityWriter;

  final SupabaseService _service;
  final ActivityWriter? _activityWriter;

  static const String groupCols =
      'id, teacher_id, name, billing_type, price, days, start_time, duration_minutes, slots, room, capacity, assistant_name, links, archived_at, created_at, updated_at';

  /// قائمة الأعمدة قبل مهاجرة 0070 — عند كشف غياب عمود slots.
  static const String groupColsLegacy =
      'id, teacher_id, name, billing_type, price, days, start_time, duration_minutes, room, capacity, assistant_name, links, archived_at, created_at, updated_at';
  static const String waitlistCols =
      'id, teacher_id, group_id, name, phone, note, source, wants_trial, created_at';
  static const String enrollmentCols =
      'id, teacher_id, student_id, group_id, price_override, prepaid_sessions, created_at';
  static const String sessionCols =
      'id, session_date, start_time, duration_minutes, status, note, origin_session_id';

  /// كشف غياب عمود slots — مرآة `isMissingSlotsColumn` (PGRST204؛
  /// النص الخام لا يصلنا عبر AppError فالكود هو الإشارة).
  static bool isMissingSlotsColumn(AppError e) => e.postgresCode == 'PGRST204';

  Future<List<Map<String, dynamic>>> _selectGroups(
    Map<String, Object> filters,
  ) async {
    try {
      return await _service.select(
        'groups',
        columns: groupCols,
        filters: filters,
      );
    } on AppError catch (e) {
      if (!isMissingSlotsColumn(e)) rethrow;
      return _service.select(
        'groups',
        columns: groupColsLegacy,
        filters: filters,
      );
    }
  }

  @override
  Future<List<Group>> list(String teacherId) async {
    final rows = await _selectGroups({'teacher_id': teacherId});
    return rows.map(Group.fromJson).toList();
  }

  @override
  Future<Group?> get(String teacherId, String groupId) async {
    final rows = await _selectGroups({'teacher_id': teacherId, 'id': groupId});
    return rows.isEmpty ? null : Group.fromJson(rows.first);
  }

  @override
  Future<Group> create(String teacherId, GroupInput input) async {
    try {
      final row = await _service.insertRow('groups', input.toJson(teacherId));
      return Group.fromJson(row);
    } on AppError catch (e) {
      if (!isMissingSlotsColumn(e) || input.slots.isEmpty) rethrow;
      // قاعدة بلا 0070: المرايا في الحمولة نفسها تكفي — نسقط slots
      final row = await _service.insertRow(
        'groups',
        input.toJson(teacherId, includeSlots: false),
      );
      return Group.fromJson(row);
    }
  }

  @override
  Future<Group> update(
    String teacherId,
    String groupId,
    GroupInput input,
  ) async {
    try {
      final row = await _service.updateRow(
        'groups',
        input.toJson(teacherId),
        filters: {'teacher_id': teacherId, 'id': groupId},
      );
      return Group.fromJson(row);
    } on AppError catch (e) {
      if (!isMissingSlotsColumn(e) || input.slots.isEmpty) rethrow;
      final row = await _service.updateRow(
        'groups',
        input.toJson(teacherId, includeSlots: false),
        filters: {'teacher_id': teacherId, 'id': groupId},
      );
      return Group.fromJson(row);
    }
  }

  Future<void> _setArchived(
    String teacherId,
    String groupId, {
    required bool archived,
  }) async {
    Group? before;
    try {
      before = await get(teacherId, groupId);
    } catch (_) {
      // اسم المجموعة للسجل فقط — فشل قراءته لا يمنع الأرشفة (الويب).
    }
    await _service.updateRow(
      'groups',
      {
        'archived_at':
            archived ? DateTime.now().toUtc().toIso8601String() : null,
      },
      filters: {'teacher_id': teacherId, 'id': groupId},
    );
    final writer = _activityWriter;
    if (writer != null) {
      unawaited(
        writer.logActivity(
          teacherId,
          ActivityEvent(
            type: archived
                ? ActivityEventType.groupArchived
                : ActivityEventType.groupUnarchived,
            entityType: 'group',
            entityId: groupId,
            entityLabel: before?.name,
          ),
        ),
      );
    }
  }

  @override
  Future<void> archive(String teacherId, String groupId) =>
      _setArchived(teacherId, groupId, archived: true);

  @override
  Future<void> unarchive(String teacherId, String groupId) =>
      _setArchived(teacherId, groupId, archived: false);

  @override
  Future<GroupFootprint> footprint(String teacherId, String groupId) async {
    Future<int> count(String table) => _service.countExact(
          table,
          filters: {'teacher_id': teacherId, 'group_id': groupId},
        );
    final counts = await Future.wait([
      count('enrollments'),
      count('sessions'),
      count('invoices'),
      count('assessments'),
      count('group_waitlist'),
    ]);
    return GroupFootprint(
      enrollmentCount: counts[0],
      sessionCount: counts[1],
      invoiceCount: counts[2],
      assessmentCount: counts[3],
      waitlistCount: counts[4],
    );
  }

  @override
  Future<void> deleteGroup(String teacherId, String groupId) async {
    Group? before;
    try {
      before = await get(teacherId, groupId);
    } catch (_) {
      // الاسم للسجل فقط (الويب يبتلع فشل القراءة هنا أيضًا).
    }
    try {
      await _service.deleteRow(
        'groups',
        filters: {'teacher_id': teacherId, 'id': groupId},
      );
    } on AppError catch (e) {
      // مرآة friendlyDbError(error, groups.apiDeleteGroupError):
      // الشبكة/المهلة كما هي، والباقي بمفتاح حذف المجموعة المصمم.
      if (e.arbKey == 'common_network_error' || e.arbKey == 'common_timeout') {
        rethrow;
      }
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'groups_api_delete_group_error',
      );
    }
    final writer = _activityWriter;
    if (writer != null) {
      unawaited(
        writer.logActivity(
          teacherId,
          ActivityEvent(
            type: ActivityEventType.groupDeleted,
            entityType: 'group',
            entityId: groupId,
            entityLabel: before?.name,
          ),
        ),
      );
    }
  }

  @override
  Future<ResyncResult> resyncSessions(String teacherId, Group group) async {
    final slots = group.slots;
    if (slots.isEmpty || group.archivedAt != null) {
      return const ResyncResult(deleted: 0, created: 0, kept: []);
    }
    final now = DateTime.now();
    final today = todayStr(now);
    final months = generationWindowMonths(now);
    final windowEnd = monthEndStr(months.last);

    final rows = await _service.selectRange(
      'sessions',
      columns: sessionCols,
      filters: {
        'teacher_id': teacherId,
        'group_id': group.id,
        'kind': 'regular',
      },
      rangeColumn: 'session_date',
      from: today,
      to: windowEnd,
    );
    final sessions = rows.map(SessionLite.fromJson).toList();
    final stale =
        sessions.where((r) => !sessionMatchesSlots(r, slots)).toList();

    var kept = <ResyncKept>[];
    var untouched = <SessionLite>[];
    if (stale.isNotEmpty) {
      final ids = [for (final r in stale) r.id];
      // لو أي استعلام أثر فشل، لا حذف إطلاقًا — الحذف بلا تأكد من
      // الأثر أخطر من بقاء حصة قديمة (الويب حرفيًا).
      final attendance = await _service.selectIn(
        'attendance',
        columns: 'session_id',
        filters: const {},
        inColumn: 'session_id',
        inValues: ids,
      );
      final notifications = await _service.selectIn(
        'guardian_notifications',
        columns: 'session_id',
        filters: const {},
        inColumn: 'session_id',
        inValues: ids,
      );
      final classified = classifyStaleSessions(
        stale,
        withAttendance: {
          for (final x in attendance) x['session_id'] as String,
        },
        withNotification: {
          for (final x in notifications) x['session_id'] as String,
        },
      );
      kept = classified.kept;
      untouched = classified.untouched;
      for (final r in untouched) {
        await _service.deleteRow('sessions', filters: {'id': r.id});
      }
    }

    // نفس اليوم والوقت لكن المدة تغيرت: تحديث في المكان.
    for (final r in sessions) {
      if (!sessionMatchesSlots(r, slots)) continue;
      final slot = slotForDate(r.sessionDate, slots);
      if (slot != null && slot.durationMinutes != r.durationMinutes) {
        await _service.updateRow(
          'sessions',
          {'duration_minutes': slot.durationMinutes},
          filters: {'id': r.id},
        );
      }
    }

    final remaining = sessions.length - untouched.length;
    // التوليد على المواعيد الجديدة بنفس مولّد الخادم القائم على
    // main (`generate_teacher_sessions` بـ p_teacher_id فقط).
    // نقطة ربط: PR #375 يوسّع عقد التوليد (ensure/p_months) —
    // عند دمجه يُستبدل هذا النداء بعقده دون تغيير التصنيف أعلاه.
    await _service.rpc(
      'generate_teacher_sessions',
      {'p_teacher_id': teacherId},
    );

    final after = await _service.selectRange(
      'sessions',
      columns: 'id',
      filters: {
        'teacher_id': teacherId,
        'group_id': group.id,
        'kind': 'regular',
      },
      rangeColumn: 'session_date',
      from: today,
      to: windowEnd,
    );
    final created = after.length - remaining;
    return ResyncResult(
      deleted: untouched.length,
      created: created < 0 ? 0 : created,
      kept: kept,
    );
  }

  @override
  Future<List<GroupMember>> listMembers(
    String teacherId,
    String groupId,
  ) async {
    final rows = await _service.select(
      'enrollments',
      columns: '$enrollmentCols, students(name, public_code, paused)',
      filters: {'teacher_id': teacherId, 'group_id': groupId},
    );
    return rows.map(GroupMember.fromJson).toList();
  }

  @override
  Future<List<GroupWaitlist>> listWaitlist(
    String teacherId,
    String groupId,
  ) async {
    final rows = await _service.select(
      'group_waitlist',
      columns: waitlistCols,
      filters: {'teacher_id': teacherId, 'group_id': groupId},
    );
    return rows.map(GroupWaitlist.fromJson).toList();
  }

  @override
  Future<GroupWaitlist> addWaitlistEntry(
    String teacherId,
    String groupId,
    WaitlistInput input,
  ) async {
    // مرآة الويب: اسم/ملاحظة منظفان + موبايل بصيغة التخزين الموحدة
    // + تحقق مصري (MR-D76) — الفارغ مسموح.
    final phone = normalizeStoredPhone(input.phone);
    if (phone != null &&
        phone.trim().isNotEmpty &&
        validateEgyptianMobile(phone) == null) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'groups_wl_phone_error',
      );
    }
    final row = await _service.insertRow('group_waitlist', {
      'teacher_id': teacherId,
      'group_id': groupId,
      'name': cleanText(input.name),
      'phone': phone,
      'note': input.note == null ? null : cleanText(input.note!),
    });
    return GroupWaitlist.fromJson(row);
  }

  @override
  Future<void> deleteWaitlistEntry(String teacherId, String entryId) {
    return _service.deleteRow(
      'group_waitlist',
      filters: {'teacher_id': teacherId, 'id': entryId},
    );
  }
}
