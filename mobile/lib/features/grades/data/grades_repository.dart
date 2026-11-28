import 'package:mister/features/grades/domain/models/assessment.dart';

/// عقود فيز 2 v2.0 (§8-2) — واجهة GradesRepository (grades/api.ts).
abstract class GradesRepository {
  Future<List<AssessmentListItem>> list(String teacherId);
  Future<AssessmentDetail> get(String teacherId, String assessmentId);
  Future<Assessment> create(String teacherId, AssessmentInput input);
  Future<Assessment> update(
    String teacherId,
    String assessmentId,
    AssessmentInput input,
  );
  Future<void> delete(String teacherId, String assessmentId);
  Future<void> saveScore(String teacherId, ScoreInput input);
}
