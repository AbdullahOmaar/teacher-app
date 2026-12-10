import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';

/// عقود فيز 2 v2.2 (§8-2) — واجهة GradesRepository (grades/api.ts).
/// توسعة مطابقة 2026-12-10: بنك الأسئلة (fetchQuestions/addQuestion/
/// updateQuestion/deleteQuestion) ومزامنة النهائية (syncAssessmentMax)
/// من api.ts حرفيًا — كانت غائبة من العقد فلا سطح لها في فلاتر.
/// نقطة ربط: تنفيذ PR #387 الحقيقي يحتاج تنفيذ الخمسة عند الريباز.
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

  /// أسئلة التقييم بترتيب position ثم الإنشاء — fetchQuestions.
  Future<List<AssessmentQuestion>> questions(
    String teacherId,
    String assessmentId,
  );

  /// إضافة سؤال في نهاية القائمة (position = عدد الأسئلة الحالي) —
  /// addQuestion؛ تحقق validateQuestionInput قبل أي كتابة.
  Future<AssessmentQuestion> addQuestion(
    String teacherId,
    String assessmentId,
    QuestionInput input,
    int position,
  );

  /// تعديل سؤال في مكانه — نفس الـ id والـ position (3A-952).
  Future<AssessmentQuestion> updateQuestion(
    String teacherId,
    String questionId,
    QuestionInput input,
  );

  /// حذف سؤال فوري بلا تأكيد — deleteQuestion.
  Future<void> deleteQuestion(String teacherId, String questionId);

  /// مزامنة النهائية لمجموع درجات الأسئلة والنجاح لنصفها مقربًا
  /// (§5.7) — syncAssessmentMax؛ يعيد التقييم المحدّث.
  Future<Assessment> syncMax(
    String teacherId,
    String assessmentId,
    double questionsTotal,
  );
}
