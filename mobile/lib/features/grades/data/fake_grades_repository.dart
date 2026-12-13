import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/grades/data/grades_repository.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';

/// تنفيذ وهمي لـ GradesRepository بنفس واجهة عقد v2.2 §8-2 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
class FakeGradesRepository implements GradesRepository {
  FakeGradesRepository([FakeDatabase? db]) : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<AssessmentListItem>> list(String teacherId) async {
    await _delay();
    final items = _db.assessments.map((a) {
      final scores = _db.scores.where((s) => s.assessmentId == a.id).toList();
      int? avgPct;
      if (scores.isNotEmpty && a.maxScore > 0) {
        final sum = scores.fold<double>(
          0,
          (acc, s) => acc + s.score / a.maxScore * 100,
        );
        avgPct = (sum / scores.length).round();
      }
      return AssessmentListItem(
        id: a.id,
        teacherId: a.teacherId,
        groupId: a.groupId,
        title: a.title,
        type: a.type,
        assessDate: a.assessDate,
        maxScore: a.maxScore,
        passScore: a.passScore,
        createdAt: a.createdAt,
        updatedAt: a.updatedAt,
        groupName: _groupName(a.groupId),
        scoredCount: scores.length,
        avgPct: avgPct,
        questionsCount: _db.assessmentQuestions[a.id]?.length ?? 0,
      );
    }).toList()
      // الأحدث أولًا (بالتاريخ ثم الإنشاء) — كالويب.
      ..sort((a, b) {
        final byDate = b.assessDate.compareTo(a.assessDate);
        return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
      });
    return items;
  }

  @override
  Future<AssessmentDetail> get(String teacherId, String assessmentId) async {
    await _delay();
    final a = _find(assessmentId);
    return AssessmentDetail(
      assessment: a,
      groupName: _groupName(a.groupId),
      scores: _db.scores.where((s) => s.assessmentId == assessmentId).toList(),
    );
  }

  @override
  Future<Assessment> create(String teacherId, AssessmentInput input) async {
    await _delay();
    final now = DateTime.now();
    final a = Assessment(
      id: 'a-new-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      groupId: input.groupId,
      title: input.title,
      type: input.type,
      assessDate: input.assessDate,
      maxScore: input.maxScore,
      passScore: input.passScore,
      createdAt: now,
      updatedAt: now,
    );
    _db.assessments.add(a);
    return a;
  }

  @override
  Future<Assessment> update(
    String teacherId,
    String assessmentId,
    AssessmentInput input,
  ) async {
    await _delay();
    final index = _db.assessments.indexWhere((a) => a.id == assessmentId);
    final old = _db.assessments[index];
    final updated = Assessment(
      id: old.id,
      teacherId: old.teacherId,
      groupId: input.groupId,
      title: input.title,
      type: input.type,
      assessDate: input.assessDate,
      maxScore: input.maxScore,
      passScore: input.passScore,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _db.assessments[index] = updated;
    return updated;
  }

  @override
  Future<void> delete(String teacherId, String assessmentId) async {
    await _delay();
    _db.assessments.removeWhere((a) => a.id == assessmentId);
    // أسئلته ودرجاته تُحذف معه (ON DELETE CASCADE في المخطط).
    _db.scores.removeWhere((s) => s.assessmentId == assessmentId);
    _db.assessmentQuestions.remove(assessmentId);
  }

  /// حفظ جماعي (v2.2): upsert واحد لكل درجة مدخلة + حذف صفوف
  /// الدرجات الممسوحة — كما في saveScores في الويب حرفيًا.
  @override
  Future<void> saveScores(
    String teacherId,
    String assessmentId,
    List<ScoreEntry> entries,
  ) async {
    await _delay();
    final now = DateTime.now();
    for (final entry in entries) {
      _db.scores.removeWhere(
        (s) => s.assessmentId == assessmentId && s.studentId == entry.studentId,
      );
      final score = entry.score;
      if (score == null) continue; // مسح الدرجة = حذف الصف (كالويب).
      _db.scores.add(
        Score(
          teacherId: teacherId,
          assessmentId: assessmentId,
          studentId: entry.studentId,
          score: score,
          // إدخال يدوي صريح من شاشة الدرجات (كالويب).
          source: ScoreSource.manual,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  }

  @override
  Future<List<AssessmentQuestion>> questions(
    String teacherId,
    String assessmentId,
  ) async {
    await _delay();
    final list = [...?_db.assessmentQuestions[assessmentId]]..sort((a, b) {
        final byPos = a.position.compareTo(b.position);
        return byPos != 0 ? byPos : a.createdAt.compareTo(b.createdAt);
      });
    return list;
  }

  @override
  Future<AssessmentQuestion> addQuestion(
    String teacherId,
    String assessmentId,
    QuestionInput input,
    int position,
  ) async {
    await _delay();
    final invalid =
        validateQuestionInput(text: input.text, points: input.points).firstKey;
    if (invalid != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: invalid);
    }
    final now = DateTime.now();
    final q = AssessmentQuestion(
      id: 'q-new-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      assessmentId: assessmentId,
      position: position,
      type: input.type,
      text: input.text,
      options: input.options,
      correctAnswer: input.correctAnswer,
      points: input.points,
      createdAt: now,
    );
    (_db.assessmentQuestions[assessmentId] ??= []).add(q);
    return q;
  }

  @override
  Future<AssessmentQuestion> updateQuestion(
    String teacherId,
    String questionId,
    QuestionInput input,
  ) async {
    await _delay();
    final invalid =
        validateQuestionInput(text: input.text, points: input.points).firstKey;
    if (invalid != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: invalid);
    }
    for (final list in _db.assessmentQuestions.values) {
      final index = list.indexWhere((q) => q.id == questionId);
      if (index < 0) continue;
      final old = list[index];
      final updated = AssessmentQuestion(
        id: old.id,
        teacherId: old.teacherId,
        assessmentId: old.assessmentId,
        position: old.position,
        type: input.type,
        text: input.text,
        options: input.options,
        correctAnswer: input.correctAnswer,
        points: input.points,
        createdAt: old.createdAt,
      );
      list[index] = updated;
      return updated;
    }
    throw AppError.unknown();
  }

  @override
  Future<void> deleteQuestion(String teacherId, String questionId) async {
    await _delay();
    for (final list in _db.assessmentQuestions.values) {
      list.removeWhere((q) => q.id == questionId);
    }
  }

  /// مزامنة النهائية (§5.7): max = مجموع الأسئلة، والنجاح نصفها مقربًا.
  @override
  Future<Assessment> syncMax(
    String teacherId,
    String assessmentId,
    double questionsTotal,
  ) async {
    await _delay();
    final index = _db.assessments.indexWhere((a) => a.id == assessmentId);
    final old = _db.assessments[index];
    final updated = Assessment(
      id: old.id,
      teacherId: old.teacherId,
      groupId: old.groupId,
      title: old.title,
      type: old.type,
      assessDate: old.assessDate,
      maxScore: questionsTotal,
      passScore: (questionsTotal / 2).roundToDouble(),
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _db.assessments[index] = updated;
    return updated;
  }

  Assessment _find(String assessmentId) =>
      _db.assessments.firstWhere((a) => a.id == assessmentId);

  String _groupName(String groupId) {
    for (final g in _db.groups) {
      if (g.id == groupId) return g.name;
    }
    return '—';
  }
}
