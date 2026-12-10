import 'package:mister/core/data/services.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/homework/data/homework_repository.dart';
import 'package:mister/features/homework/domain/models/homework.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// تنفيذ HomeworkRepository الحقيقي — مرآة `src/features/homework/api.ts`
/// في الويب حرفيًا (الأعمدة والترتيب والحد كما هي).
///
/// الواجب ليس كيانًا مستقلًا: هو `homework_done` في صف attendance نفسه.
/// الكتابة في الويب تمر عبر مسار حفظ الحضور الموحّد بقيمة الصف الكاملة
/// (status/homework_done/starred) مع حذف الصف الفارغ تمامًا؛ عقد فلاتر
/// يحمل ما يتغيّر فقط، فهنا نقرأ الصف القائم ونعيد بناء قيمته الكاملة
/// قبل الـupsert حتى لا تُمسّ حالة الحضور أو النجمة أبدًا.
class HomeworkRepositoryImpl implements HomeworkRepository {
  HomeworkRepositoryImpl(this._service);

  final SupabaseService _service;

  /// SESSION_COLS في الويب حرفيًا.
  static const String sessionCols =
      'id, teacher_id, group_id, session_date, start_time, '
      'duration_minutes, kind, status, origin_session_id, note, '
      'created_at, updated_at';

  /// حد منتقي الحصص في الويب (fetchGroupSessions limit=24).
  static const int sessionsLimit = 24;

  @override
  Future<List<Session>> groupSessions(String teacherId, String groupId) async {
    final rows = await _service.selectOrdered(
      'sessions',
      columns: sessionCols,
      filters: {'teacher_id': teacherId, 'group_id': groupId},
      // الأحدث أولًا: التاريخ ثم الميعاد تنازليًا — كالويب حرفيًا.
      order: const [
        (column: 'session_date', ascending: false),
        (column: 'start_time', ascending: false),
      ],
      limit: sessionsLimit,
    );
    return rows.map(Session.fromJson).toList();
  }

  @override
  Future<List<HomeworkMark>> marks(
    String teacherId,
    List<String> sessionIds,
  ) async {
    // الويب: قائمة فارغة ← [] بلا استعلام.
    if (sessionIds.isEmpty) return const [];
    final rows = await _service.selectIn(
      'attendance',
      columns: 'session_id, student_id, status, homework_done',
      filters: {'teacher_id': teacherId},
      inColumn: 'session_id',
      inValues: sessionIds,
    );
    return rows.map(HomeworkMark.fromJson).toList();
  }

  @override
  Future<void> saveMark(String teacherId, HomeworkMarkInput input) async {
    // إعادة بناء الصف الكامل (ملاحظة العقد في HomeworkMarkInput):
    // نقرأ القيمة القائمة حتى يتبدّل homework_done وحده كما في الويب.
    final rows = await _service.select(
      'attendance',
      columns: 'status, homework_done, starred',
      filters: {
        'teacher_id': teacherId,
        'session_id': input.sessionId,
        'student_id': input.studentId,
      },
    );
    final current = rows.isEmpty
        ? AttendanceValue.empty
        : AttendanceValue.fromJson(rows.first);
    final next = current.copyWith(homeworkDone: input.homeworkDone);
    if (next.isEmpty) {
      // دلالة مسار الحضور الموحّد: القيمة الفارغة تمامًا = حذف الصف.
      if (rows.isNotEmpty) {
        await _service.deleteRow(
          'attendance',
          filters: {
            'teacher_id': teacherId,
            'session_id': input.sessionId,
            'student_id': input.studentId,
          },
        );
      }
      return;
    }
    await _service.upsertRow(
      'attendance',
      {
        'teacher_id': teacherId,
        'session_id': input.sessionId,
        'student_id': input.studentId,
        'status': AttendanceValue.statusChar(next.status),
        'homework_done': next.homeworkDone,
        'starred': next.starred,
      },
      onConflict: 'session_id,student_id',
    );
  }

  @override
  HomeworkSummary summarize(List<HomeworkMark> marks) {
    // summarizeHomework في الويب حرفيًا: الحاضرون فعليًا (p/l/m)
    // أساس العدّ — الغائب وبلا حالة لا يدخلون مهما كانت علامتهم.
    var attended = 0;
    var submitted = 0;
    for (final m in marks) {
      final isAttended = m.status == AttendanceStatus.present ||
          m.status == AttendanceStatus.late ||
          m.status == AttendanceStatus.makeup;
      if (!isAttended) continue;
      attended += 1;
      if (m.homeworkDone) submitted += 1;
    }
    return HomeworkSummary(
      attended: attended,
      submitted: submitted,
      pending: attended - submitted,
      rate: attended > 0 ? (submitted / attended * 100).round() : null,
    );
  }
}
