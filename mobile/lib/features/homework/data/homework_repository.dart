import 'package:mister/features/homework/domain/models/homework.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// عقود فيز 2 v2.0 (§8-2) — واجهة HomeworkRepository (homework/api.ts).
abstract class HomeworkRepository {
  Future<List<Session>> groupSessions(String teacherId, String groupId);
  Future<List<HomeworkMark>> marks(String teacherId, String sessionId);
  Future<void> saveMark(String teacherId, HomeworkMarkInput input);

  /// نقي — summarizeHomework في الويب.
  HomeworkSummary summarize(List<HomeworkMark> marks);
}
