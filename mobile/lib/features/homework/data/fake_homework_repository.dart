import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/homework/data/homework_repository.dart';
import 'package:mister/features/homework/domain/models/homework.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// تنفيذ وهمي لـ HomeworkRepository بنفس واجهة عقد v2.2 §8-2 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
/// العلامات تُولّد حتميًا من تسجيلات المجموعة وتُحفَظ في ذاكرة التنفيذ
/// حتى ينعكس saveMark على القراءات اللاحقة داخل الجلسة.
class FakeHomeworkRepository implements HomeworkRepository {
  FakeHomeworkRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;
  final Map<String, List<HomeworkMark>> _marksCache = {};

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<Session>> groupSessions(String teacherId, String groupId) async {
    await _delay();
    // مرساة «الآن» من FakeDatabase.nowFn (تُثبَّت في اختبارات اللقطات) —
    // لا DateTime.now() الحقيقية: النافذة المنزلقة بها كسرت ذهبيتي
    // الواجبات بانزياح +5 أيام (فرق 3.44%) رغم ثبات البذور نفسها.
    final now = FakeDatabase.nowFn();
    final sessions = _db
        .sessionsInRange(
          now.subtract(const Duration(days: 120)),
          now.add(const Duration(days: 60)),
        )
        .where((s) => s.groupId == groupId)
        .toList()
      // الأحدث أولًا (التاريخ ثم الميعاد تنازليًا) — كالويب، وبحد 24.
      ..sort((a, b) {
        final byDate = b.sessionDate.compareTo(a.sessionDate);
        return byDate != 0 ? byDate : b.startTime.compareTo(a.startTime);
      });
    return sessions.take(24).toList();
  }

  /// علامات مجموعة حصص دفعة واحدة (v2.2) — بترتيب sessionIds
  /// كما يعيدها الاستعلام الواحد في الويب.
  @override
  Future<List<HomeworkMark>> marks(
    String teacherId,
    List<String> sessionIds,
  ) async {
    await _delay();
    if (sessionIds.isEmpty) return [];
    return [
      for (final sessionId in sessionIds) ..._marksFor(sessionId),
    ];
  }

  @override
  Future<void> saveMark(String teacherId, HomeworkMarkInput input) async {
    await _delay();
    final list = _marksFor(input.sessionId);
    final index = list.indexWhere((m) => m.studentId == input.studentId);
    if (index >= 0) {
      list[index] = list[index].copyWith(homeworkDone: input.homeworkDone);
    }
  }

  @override
  HomeworkSummary summarize(List<HomeworkMark> marks) {
    // summarizeHomework في الويب حرفيًا: الحاضرون (p/l/m) أساس العدّ.
    var attended = 0;
    var submitted = 0;
    for (final m in marks) {
      final attendedStatus = m.status == AttendanceStatus.present ||
          m.status == AttendanceStatus.late ||
          m.status == AttendanceStatus.makeup;
      if (!attendedStatus) continue;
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

  /// علامات حصة: من تسجيلات مجموعة الحصة، بحالات حتمية متنوعة
  /// (حاضر/متأخر/غائب/بلا حالة) حتى تُمارَس كل أقسام الشاشة.
  List<HomeworkMark> _marksFor(String sessionId) {
    final cached = _marksCache[sessionId];
    if (cached != null) return cached;
    final now = FakeDatabase.nowFn();
    Session? session;
    for (final s in _db.sessionsInRange(
      now.subtract(const Duration(days: 120)),
      now.add(const Duration(days: 60)),
    )) {
      if (s.id == sessionId) {
        session = s;
        break;
      }
    }
    if (session == null) return _marksCache[sessionId] = [];
    final enrolled = _db.enrollments
        .where((e) => e.groupId == session!.groupId)
        .map((e) => e.studentId)
        .toList();
    const pattern = <AttendanceStatus?>[
      AttendanceStatus.present,
      AttendanceStatus.present,
      AttendanceStatus.late,
      AttendanceStatus.present,
      AttendanceStatus.absent,
      AttendanceStatus.present,
      null,
      AttendanceStatus.makeup,
    ];
    final seed = sessionId.hashCode.abs();
    final marks = <HomeworkMark>[];
    for (var i = 0; i < enrolled.length; i++) {
      final status = pattern[(seed + i) % pattern.length];
      final attended = status == AttendanceStatus.present ||
          status == AttendanceStatus.late ||
          status == AttendanceStatus.makeup;
      marks.add(
        HomeworkMark(
          sessionId: sessionId,
          studentId: enrolled[i],
          status: status,
          homeworkDone: attended && (seed + i) % 3 != 2,
        ),
      );
    }
    return _marksCache[sessionId] = marks;
  }
}
