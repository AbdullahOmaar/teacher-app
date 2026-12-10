import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';

/// تنفيذ وهمي لـ ScheduleRepository بنفس واجهة عقد F1-T1 v1.1 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط. الحصص تُولّد من قواعد
/// المجموعات في FakeDatabase (كالخادم: العميل يعرض فقط).
class FakeScheduleRepository implements ScheduleRepository {
  FakeScheduleRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<Session>> sessionsInRange(
    String teacherId,
    DateTime from,
    DateTime to,
  ) async {
    await _delay();
    return _db.sessionsInRange(from, to);
  }

  @override
  Future<Session?> sessionById(String teacherId, String sessionId) async {
    await _delay();
    for (final s in _db.extraSessions) {
      if (s.id == sessionId) return s;
    }
    // الحصص المنتظمة مولّدة حتميًا من القواعد — بحث في نافذة واسعة
    // حول «اليوم» الوهمي يكفي كل روابط الاختبارات العميقة.
    final now = FakeDatabase.nowFn();
    final found = _db.sessionsInRange(
      now.subtract(const Duration(days: 370)),
      now.add(const Duration(days: 370)),
    );
    for (final s in found) {
      if (s.id == sessionId) return s;
    }
    return null;
  }

  @override
  Future<List<Holiday>> holidays(String teacherId) async {
    await _delay();
    return List.of(_db.holidays);
  }

  @override
  Future<void> generateTeacherSessions(String teacherId) async {
    await _delay();
    // التوليد الحقيقي RPC خادمي (0022) — الوهمي لا يفعل شيئًا:
    // الحصص مشتقة من قواعد المجموعات أصلًا في FakeDatabase.
  }

  bool _isHoliday(DateTime date) => _db.holidays
      .any((h) => dateOnly(h.holidayDate) == dateOnly(date));

  @override
  Future<Session> createExtraSession(
    String teacherId,
    ExtraSessionInput input,
  ) async {
    await _delay();
    final now = FakeDatabase.nowFn();
    final session = Session(
      id: 'sess-extra-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      groupId: input.groupId,
      sessionDate: input.sessionDate,
      startTime: '${input.startTime}:00',
      durationMinutes: input.durationMinutes,
      kind: SessionKind.extra,
      // يوم إجازة → تُنشأ ملغاة، كالتنفيذ الحقيقي والويب.
      status: _isHoliday(input.sessionDate)
          ? SessionStatus.cancelled
          : SessionStatus.scheduled,
      note: input.note,
      createdAt: now,
      updatedAt: now,
    );
    _db.extraSessions.add(session);
    return session;
  }

  void _applyStatus(String sessionId, SessionStatus status) {
    if (status == SessionStatus.cancelled) {
      _db.cancelledSessionIds.add(sessionId);
    } else {
      _db.cancelledSessionIds.remove(sessionId);
    }
    // الإضافية/المنقولة تحمل حالتها في صفّها نفسه أيضًا (تُنشأ ملغاة
    // في يوم إجازة بلا دخول مجموعة الإلغاءات).
    final i = _db.extraSessions.indexWhere((s) => s.id == sessionId);
    if (i >= 0) {
      _db.extraSessions[i] = _db.extraSessions[i].copyWith(status: status);
    }
  }

  @override
  Future<void> setSessionStatus(
    String teacherId,
    String sessionId,
    SessionStatus status,
  ) async {
    await _delay();
    _applyStatus(sessionId, status);
  }

  @override
  Future<void> moveSession(
    String teacherId,
    Session session,
    DateTime newDate,
    String newTime,
  ) async {
    await _delay();
    if (dateOnly(newDate).isBefore(dateOnly(FakeDatabase.nowFn()))) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'schedule_move_past_date_error',
      );
    }
    if (session.kind != SessionKind.regular) {
      final i = _db.extraSessions.indexWhere((s) => s.id == session.id);
      if (i >= 0) {
        _db.extraSessions[i] = _db.extraSessions[i].copyWith(
          sessionDate: dateOnly(newDate),
          startTime: '$newTime:00',
        );
      }
      return;
    }
    final now = FakeDatabase.nowFn();
    _db.extraSessions.add(
      Session(
        id: 'sess-moved-${now.microsecondsSinceEpoch}',
        teacherId: teacherId,
        groupId: session.groupId,
        sessionDate: dateOnly(newDate),
        startTime: '$newTime:00',
        durationMinutes: session.durationMinutes,
        kind: SessionKind.moved,
        status: _isHoliday(newDate)
            ? SessionStatus.cancelled
            : SessionStatus.scheduled,
        originSessionId: session.id,
        note: session.note,
        createdAt: now,
        updatedAt: now,
      ),
    );
    _applyStatus(session.id, SessionStatus.cancelled);
  }

  @override
  Future<void> addHolidayDates(
    String teacherId,
    List<DateTime> dates,
    String? name,
  ) async {
    await _delay();
    final trimmed = name?.trim();
    for (final date in dates) {
      if (_isHoliday(date)) continue;
      _db.holidays.add(
        Holiday(
          id: 'h-${dateOnly(date).millisecondsSinceEpoch}',
          teacherId: teacherId,
          holidayDate: dateOnly(date),
          name: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
          createdAt: FakeDatabase.nowFn(),
        ),
      );
    }
    for (final date in dates) {
      for (final s in _db.sessionsInRange(date, date)) {
        if (s.status == SessionStatus.scheduled) {
          _applyStatus(s.id, SessionStatus.cancelled);
        }
      }
    }
  }

  @override
  Future<void> deleteHoliday(String teacherId, Holiday holiday) async {
    await _delay();
    _db.holidays.removeWhere((h) => h.id == holiday.id);
    for (final s in _db.sessionsInRange(holiday.holidayDate, holiday.holidayDate)) {
      if (s.status == SessionStatus.cancelled) {
        _applyStatus(s.id, SessionStatus.scheduled);
      }
    }
  }
}
