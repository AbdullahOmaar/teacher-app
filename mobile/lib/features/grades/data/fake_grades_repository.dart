import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/grades/data/grades_repository.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';

/// تنفيذ وهمي لـ GradesRepository بنفس واجهة عقد v2.0 §8-2 حرفيًا —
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
        questionsCount: _db.assessmentQuestions[a.id] ?? 0,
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

  @override
  Future<void> saveScore(String teacherId, ScoreInput input) async {
    await _delay();
    _db.scores.removeWhere(
      (s) =>
          s.assessmentId == input.assessmentId &&
          s.studentId == input.studentId,
    );
    final score = input.score;
    if (score == null) return; // مسح الدرجة = حذف الصف (كالويب).
    final now = DateTime.now();
    _db.scores.add(
      Score(
        teacherId: teacherId,
        assessmentId: input.assessmentId,
        studentId: input.studentId,
        score: score,
        // إدخال يدوي صريح من شاشة الدرجات (كالويب).
        source: ScoreSource.manual,
        createdAt: now,
        updatedAt: now,
      ),
    );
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
