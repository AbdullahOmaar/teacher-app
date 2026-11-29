import 'package:mister/features/homework/domain/models/homework.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// عقود فيز 2 v2.2 (§8-2) — واجهة HomeworkRepository (homework/api.ts).
abstract class HomeworkRepository {
  Future<List<Session>> groupSessions(String teacherId, String groupId);

  /// علامات مجموعة حصص دفعة واحدة (v2.2) — fetchHomeworkMarks:
  /// استعلام واحد بـ .in('session_id', …)؛ [] ← [].
  Future<List<HomeworkMark>> marks(String teacherId, List<String> sessionIds);
  Future<void> saveMark(String teacherId, HomeworkMarkInput input);

  /// نقي — summarizeHomework في الويب.
  HomeworkSummary summarize(List<HomeworkMark> marks);
}
