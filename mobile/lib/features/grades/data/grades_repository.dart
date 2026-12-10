import 'package:mister/features/grades/domain/models/assessment.dart';

/// عقود فيز 2 v2.2 (§8-2) — واجهة GradesRepository (grades/api.ts).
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

  /// حفظ جماعي فقط (v2.2) — ScoreEntry {studentId, score?}؛
  /// null = مسح الدرجة (حذف الصف)؛ تحقق 0..maxScore في الويب
  /// وإلا grades_score_above_max (مع {max}).
  Future<void> saveScores(
    String teacherId,
    String assessmentId,
    List<ScoreEntry> entries,
  );

  /// درجات طالب واحد — تبويب الدرجات في ملفه (المرجع §3.4؛
  /// `fetchStudentScores` في الويب): الأحدث أولًا.
  Future<List<StudentScoreItem>> studentScores(
      String teacherId, String studentId,);
}
