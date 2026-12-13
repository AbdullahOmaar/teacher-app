import 'package:mister/core/data/services.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/domain/generation.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// تنفيذ ScheduleRepository — أعمدة الويب حرفيًا (features/schedule/api.ts).
/// توليد الحصص خادمي فقط (RPC 0022) — لا توليد محلي أبدًا (عقود §3).
class ScheduleRepositoryImpl implements ScheduleRepository {
  ScheduleRepositoryImpl(
    this._service, {
    GenerationCache? generationCache,
    Future<void> Function(Duration)? sleeper,
  })  : _generationCache = generationCache ?? GenerationCache(),
        _sleeper = sleeper ?? Future<void>.delayed;

  final SupabaseService _service;

  /// ذاكرة جلسة التوليد (D132-ب) — تعيش بعمر نسخة الريبو الواحدة
  /// (provider) طوال جلسة التطبيق، كـ`ensuredKeys` في الويب.
  final GenerationCache _generationCache;

  /// انتظار بين محاولات التوليد — قابل للحقن حتى لا تنام الاختبارات.
  final Future<void> Function(Duration) _sleeper;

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
  Future<void> generateTeacherSessions(String teacherId,
      {List<String>? months,}) async {
    await _service.rpc('generate_teacher_sessions', {
      'p_teacher_id': teacherId,
      if (months != null) 'p_months': months,
    });
  }

  @override
  Future<void> ensureSessionsGenerated(
      String teacherId, List<Group> groups, List<String> monthStarts,) async {
    // مرآة ensureSessionsGenerated في الويب: نشطة ذات مواعيد فقط،
    // أرضية الإنشاء، ثم استدعاء مجمّع واحد للشهور غير المضمونة.
    final active = schedulableGroups(groups);
    if (active.isEmpty || monthStarts.isEmpty) return;
    final wantedMonths = monthsToGenerate(active, monthStarts);
    if (wantedMonths.isEmpty) return;
    final pendingMonths =
        _generationCache.pendingMonths(teacherId, active, wantedMonths);
    if (pendingMonths.isEmpty) return;
    // 3 إعادة محاولات (MR-D57 — retry: 3 في useGeneration بالويب):
    // ردّ مقطوع في المنتصف كان يستنفد المحاولة الوحيدة فيعلّق
    // السلسلة؛ إعادة المحاولة آمنة لأن لا شهر يُعلَّم مضموناً عند
    // الخطأ فتُعاد الدعوة كاملة.
    Object? lastError;
    for (var attempt = 0; attempt < 4; attempt++) {
      if (attempt > 0) {
        await _sleeper(Duration(seconds: 1 << (attempt - 1)));
      }
      try {
        await generateTeacherSessions(teacherId, months: pendingMonths);
        _generationCache.markEnsured(teacherId, active, pendingMonths);
        return;
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError!;
  }

  @override
  void resetGenerationCache() => _generationCache.reset();

  @override
  Future<Session> createExtraSession(
      String teacherId, ExtraSessionInput input,) async {
    final row = await _service.insertRow('sessions', input.toJson(teacherId));
    return Session.fromJson(row);
  }

  @override
  Future<void> cancelSession(String teacherId, String sessionId) {
    return _service.updateRow('sessions', {'status': 'cancelled'},
        filters: {'teacher_id': teacherId, 'id': sessionId},);
  }
}
