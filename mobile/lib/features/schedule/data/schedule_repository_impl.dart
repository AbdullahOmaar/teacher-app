import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';

/// تنفيذ ScheduleRepository — أعمدة الويب حرفيًا (features/schedule/api.ts).
/// توليد الحصص خادمي فقط (RPC 0022) — لا توليد محلي أبدًا (عقود §3).
class ScheduleRepositoryImpl implements ScheduleRepository {
  ScheduleRepositoryImpl(this._service);

  final SupabaseService _service;

  static const String sessionCols =
      'id, teacher_id, group_id, session_date, start_time, duration_minutes, kind, status, origin_session_id, note, created_at, updated_at';
  static const String holidayCols =
      'id, teacher_id, holiday_date, name, created_at';

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<Session>> sessionsInRange(
      String teacherId, DateTime from, DateTime to,) async {
    final rows = await _service.selectRange(
      'sessions',
      columns: sessionCols,
      filters: {'teacher_id': teacherId},
      rangeColumn: 'session_date',
      from: _date(from),
      to: _date(to),
    );
    return rows.map(Session.fromJson).toList();
  }

  @override
  Future<Session?> sessionById(String teacherId, String sessionId) async {
    final rows = await _service.select(
      'sessions',
      columns: sessionCols,
      filters: {'teacher_id': teacherId, 'id': sessionId},
    );
    if (rows.isEmpty) return null;
    return Session.fromJson(rows.first);
  }

  @override
  Future<List<Holiday>> holidays(String teacherId) async {
    final rows = await _service.select('holidays',
        columns: holidayCols, filters: {'teacher_id': teacherId},);
    return rows.map(Holiday.fromJson).toList();
  }

  @override
  Future<void> generateTeacherSessions(String teacherId) async {
    await _service
        .rpc('generate_teacher_sessions', {'p_teacher_id': teacherId});
  }

  /// هل التاريخ يوم إجازة؟ (مرآة `isHolidayDate` في الويب).
  Future<bool> _isHolidayDate(String teacherId, DateTime date) async {
    final rows = await _service.select('holidays',
        columns: 'id',
        filters: {'teacher_id': teacherId, 'holiday_date': _date(date)},);
    return rows.isNotEmpty;
  }

  @override
  Future<Session> createExtraSession(
      String teacherId, ExtraSessionInput input,) async {
    // حصة تُنشأ في يوم إجازة تُنشأ ملغاة اتساقًا مع دالة التوليد —
    // حذف الإجازة بعد كده بيرجّعها (مرآة `createExtraSession`).
    final onHoliday = await _isHolidayDate(teacherId, input.sessionDate);
    final row = await _service.insertRow(
      'sessions',
      input.toJson(
        teacherId,
        status:
            onHoliday ? SessionStatus.cancelled : SessionStatus.scheduled,
      ),
    );
    return Session.fromJson(row);
  }

  @override
  Future<void> setSessionStatus(
      String teacherId, String sessionId, SessionStatus status,) {
    return _service.updateRow('sessions', {'status': status.name},
        filters: {'teacher_id': teacherId, 'id': sessionId},);
  }

  @override
  Future<void> moveSession(String teacherId, Session session,
      DateTime newDate, String newTime,) async {
    // النقل لتاريخ فات مرفوض (MR-D20) — فحص عميل مرآة الويب،
    // وحاجز خادمي (trigger ‏0083) يُترجم لرسالة نفسها.
    if (dateOnly(newDate).isBefore(dateOnly(DateTime.now()))) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'schedule_move_past_date_error',
      );
    }
    if (session.kind != SessionKind.regular) {
      // إضافية/منقولة: تعديل الصف نفسه — حالتها لا تتبدل ولو نقلت
      // ليوم إجازة (مرآة الويب حرفيًا).
      await _service.updateRow(
        'sessions',
        {'session_date': _date(newDate), 'start_time': newTime},
        filters: {'teacher_id': teacherId, 'id': session.id},
      );
      return;
    }
    // منتظمة: نسخة `moved` تشير للأصل أولًا، ثم إلغاء الأصل —
    // وفشل الإلغاء يعوّض بحذف النسخة حتى لا يتضاعف الموعد.
    final onHoliday = await _isHolidayDate(teacherId, newDate);
    final copy = await _service.insertRow('sessions', {
      'teacher_id': teacherId,
      'group_id': session.groupId,
      'session_date': _date(newDate),
      'start_time': newTime,
      'duration_minutes': session.durationMinutes,
      'kind': 'moved',
      'status': onHoliday ? 'cancelled' : 'scheduled',
      'origin_session_id': session.id,
      'note': session.note,
    });
    try {
      await setSessionStatus(teacherId, session.id, SessionStatus.cancelled);
    } catch (_) {
      await _service.deleteRow('sessions',
          filters: {'teacher_id': teacherId, 'id': copy['id'] as Object},);
      rethrow;
    }
  }

  @override
  Future<void> addHolidayDates(
      String teacherId, List<DateTime> dates, String? name,) async {
    if (dates.isEmpty) return;
    final dateStrs = dates.map(_date).toList();
    // الويب: upsert بتجاهل المكرر — هنا قراءة الموجود وإدخال الناقص
    // فقط، بنفس النتيجة (الأيام القائمة لا تُلمس ولا يتبدل اسمها).
    final existing = await _service.selectIn('holidays',
        columns: 'holiday_date',
        filters: {'teacher_id': teacherId},
        inColumn: 'holiday_date',
        inValues: dateStrs,);
    final existingStrs = existing
        .map((r) => r['holiday_date'].toString().substring(0, 10))
        .toSet();
    final trimmed = name?.trim();
    for (final dateStr in dateStrs) {
      if (existingStrs.contains(dateStr)) continue;
      await _service.insertRow('holidays', {
        'teacher_id': teacherId,
        'holiday_date': dateStr,
        'name': (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      });
    }
    // إلغاء حصص تلك الأيام القائمة (لا حذف — استرجاعها عند حذف الإجازة).
    final sessions = await _service.selectIn('sessions',
        columns: 'id, status',
        filters: {'teacher_id': teacherId},
        inColumn: 'session_date',
        inValues: dateStrs,);
    for (final row in sessions) {
      if (row['status'] != 'scheduled') continue;
      await setSessionStatus(
          teacherId, row['id'] as String, SessionStatus.cancelled,);
    }
  }

  @override
  Future<void> deleteHoliday(String teacherId, Holiday holiday) async {
    await _service.deleteRow('holidays',
        filters: {'teacher_id': teacherId, 'id': holiday.id},);
    // استرجاع حصص اليوم الملغاة — بما فيها الملغاة يدويًا في نفس
    // اليوم (لا حقل سبب إلغاء؛ سلوك الويب الموثّق حرفيًا).
    final sessions = await _service.select('sessions',
        columns: 'id, status',
        filters: {
          'teacher_id': teacherId,
          'session_date': _date(holiday.holidayDate),
        },);
    for (final row in sessions) {
      if (row['status'] != 'cancelled') continue;
      await setSessionStatus(
          teacherId, row['id'] as String, SessionStatus.scheduled,);
    }
  }
}
