import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/grades/data/grades_repository.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';

/// تنفيذ GradesRepository الحقيقي — مرآة `src/features/grades/api.ts`
/// في الويب حرفيًا: نفس الجداول والأعمدة والترتيب والحراس
/// (validateAssessmentInput / MR-D81 / validateScoreEntries).
/// أخطاء التحقق تخرج AppError بمفاتيح ARB القائمة — لا نص خام.
class GradesRepositoryImpl implements GradesRepository {
  GradesRepositoryImpl(this._service);

  final SupabaseService _service;

  /// ASSESS_COLS في الويب حرفيًا.
  static const String assessCols =
      'id, teacher_id, group_id, title, type, assess_date, max_score, '
      'pass_score, created_at, updated_at';

  /// SCORE_COLS في الويب حرفيًا.
  static const String scoreCols =
      'teacher_id, assessment_id, student_id, score, source, '
      'exam_attempt_id, created_at, updated_at';

  /// أقصى نهائية معقولة (MAX_ASSESSMENT_SCORE — MR-D24 في الويب).
  static const double maxAssessmentScore = 10000;

  @override
  Future<List<AssessmentListItem>> list(String teacherId) async {
    final rows = await _service.selectOrdered(
      'assessments',
      columns: '$assessCols, groups(name)',
      filters: {'teacher_id': teacherId},
      // الأحدث أولًا: التاريخ ثم الإنشاء — كالويب حرفيًا.
      order: const [
        (column: 'assess_date', ascending: false),
        (column: 'created_at', ascending: false),
      ],
    );
    if (rows.isEmpty) return const [];
    final bases = [for (final row in rows) _assessment(row)];
    final ids = [for (final a in bases) a.id];
    final maxById = {for (final a in bases) a.id: a.maxScore};

    // إحصاءات الدرجات دفعة واحدة (fetchAssessments في الويب).
    final scoreRows = await _service.selectIn(
      'scores',
      columns: 'assessment_id, score',
      filters: {'teacher_id': teacherId},
      inColumn: 'assessment_id',
      inValues: ids,
    );
    final agg = <String, ({int count, double pctSum})>{};
    for (final s in scoreRows) {
      final assessmentId = s['assessment_id'] as String;
      final max = maxById[assessmentId] ?? 0;
      final cur = agg[assessmentId] ?? (count: 0, pctSum: 0.0);
      agg[assessmentId] = (
        count: cur.count + 1,
        pctSum: cur.pctSum + (max > 0 ? _num(s['score']) / max * 100 : 0),
      );
    }

    final questionRows = await _service.selectIn(
      'assessment_questions',
      columns: 'assessment_id',
      filters: {'teacher_id': teacherId},
      inColumn: 'assessment_id',
      inValues: ids,
    );
    final qCount = <String, int>{};
    for (final q in questionRows) {
      final assessmentId = q['assessment_id'] as String;
      qCount[assessmentId] = (qCount[assessmentId] ?? 0) + 1;
    }

    return [
      for (var i = 0; i < bases.length; i++)
        AssessmentListItem(
          id: bases[i].id,
          teacherId: bases[i].teacherId,
          groupId: bases[i].groupId,
          title: bases[i].title,
          type: bases[i].type,
          assessDate: bases[i].assessDate,
          maxScore: bases[i].maxScore,
          passScore: bases[i].passScore,
          createdAt: bases[i].createdAt,
          updatedAt: bases[i].updatedAt,
          groupName: _groupName(rows[i]),
          scoredCount: agg[bases[i].id]?.count ?? 0,
          avgPct: agg[bases[i].id] != null && agg[bases[i].id]!.count > 0
              ? (agg[bases[i].id]!.pctSum / agg[bases[i].id]!.count).round()
              : null,
          questionsCount: qCount[bases[i].id] ?? 0,
        ),
    ];
  }

  @override
  Future<AssessmentDetail> get(String teacherId, String assessmentId) async {
    final rows = await _service.select(
      'assessments',
      columns: '$assessCols, groups(name)',
      filters: {'teacher_id': teacherId, 'id': assessmentId},
    );
    if (rows.isEmpty) {
      // الويب يعيد null وتعرض الشاشة «التقييم غير موجود»؛ عقد فلاتر
      // غير قابل لـnull فالحالة المصممة نفسها تخرج AppError بمفتاحها.
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'grades_detail_not_found_title',
        display: DisplayStyle.inline,
      );
    }
    final scoreRows = await _service.select(
      'scores',
      columns: scoreCols,
      filters: {'teacher_id': teacherId, 'assessment_id': assessmentId},
    );
    return AssessmentDetail(
      assessment: _assessment(rows.first),
      groupName: _groupName(rows.first),
      scores: [for (final row in scoreRows) _score(row)],
    );
  }

  @override
  Future<Assessment> create(String teacherId, AssessmentInput input) async {
    _validateInput(input);
    final row = await _service.insertRow('assessments', {
      'teacher_id': teacherId,
      ...input.toJson(),
    });
    return _assessment(row);
  }

  @override
  Future<Assessment> update(
    String teacherId,
    String assessmentId,
    AssessmentInput input,
  ) async {
    _validateInput(input);
    // منع صارم (MR-D81 في الويب): النهائية لا تنزل تحت أعلى درجة
    // محفوظة — يُفحص قبل أي كتابة مهما كان مصدر النداء.
    final top = await _topRecordedScore(teacherId, assessmentId);
    if (top != null && input.maxScore < top) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: 'grades_max_below_recorded_score',
        params: {'max': fmtScore(input.maxScore), 'top': fmtScore(top)},
      );
    }
    final row = await _service.updateRow(
      'assessments',
      input.toJson(),
      filters: {'teacher_id': teacherId, 'id': assessmentId},
    );
    return _assessment(row);
  }

  @override
  Future<void> delete(String teacherId, String assessmentId) async {
    // أسئلته ودرجاته تُحذف بقيود ON DELETE CASCADE — كالويب.
    await _service.deleteRow(
      'assessments',
      filters: {'teacher_id': teacherId, 'id': assessmentId},
    );
  }

  @override
  Future<void> saveScores(
    String teacherId,
    String assessmentId,
    List<ScoreEntry> entries,
  ) async {
    // النهائية هي الحاكم: أي درجة خارج 0..النهائية تُرفض قبل أي
    // كتابة (validateScoreEntries في الويب — 3A-913).
    final assessRows = await _service.select(
      'assessments',
      columns: 'max_score',
      filters: {'teacher_id': teacherId, 'id': assessmentId},
    );
    if (assessRows.isNotEmpty) {
      final max = _num(assessRows.first['max_score']);
      for (final e in entries) {
        final score = e.score;
        if (score == null) continue;
        if (!score.isFinite || score < 0 || score > max) {
          throw AppError(
            kind: AppErrorKind.validation,
            arbKey: 'grades_score_above_max',
            params: {'max': fmtScore(max)},
          );
        }
      }
    }
    final upserts = <Map<String, dynamic>>[
      for (final e in entries)
        if (e.score != null)
          {
            'teacher_id': teacherId,
            'assessment_id': assessmentId,
            'student_id': e.studentId,
            'score': e.score,
            // إدخال يدوي صريح (0010): حفظ شاشة الدرجات يصفّر مصدر
            // الامتحان الإلكتروني — كالويب حرفيًا.
            'source': 'manual',
            'exam_attempt_id': null,
          },
    ];
    if (upserts.isNotEmpty) {
      await _service.upsertRows(
        'scores',
        upserts,
        onConflict: 'assessment_id,student_id',
      );
    }
    final deletions = <Object>[
      for (final e in entries)
        if (e.score == null) e.studentId,
    ];
    if (deletions.isNotEmpty) {
      await _service.deleteIn(
        'scores',
        filters: {'teacher_id': teacherId, 'assessment_id': assessmentId},
        inColumn: 'student_id',
        inValues: deletions,
      );
    }
  }

  /// validateAssessmentInput في الويب (3A-928 + MR-D24) — أول خطأ
  /// يخرج بمفتاح ARB القائم نفسه الذي يعرضه النموذج.
  void _validateInput(AssessmentInput input) {
    if (!input.maxScore.isFinite || input.maxScore <= 0) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'grades_max_score_invalid',
      );
    }
    if (input.maxScore > maxAssessmentScore) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'grades_max_score_too_large',
      );
    }
    if (!input.passScore.isFinite || input.passScore < 0) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'grades_pass_score_invalid',
      );
    }
    if (input.passScore > input.maxScore) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: 'grades_pass_above_max',
        params: {
          'pass': fmtScore(input.passScore),
          'max': fmtScore(input.maxScore),
        },
      );
    }
  }

  Future<double?> _topRecordedScore(
    String teacherId,
    String assessmentId,
  ) async {
    final rows = await _service.select(
      'scores',
      columns: 'score',
      filters: {'teacher_id': teacherId, 'assessment_id': assessmentId},
    );
    double? top;
    for (final row in rows) {
      final v = _num(row['score']);
      if (top == null || v > top) top = v;
    }
    return top;
  }

  /// toAssessment في الويب: numeric قد يصل نصًا من PostgREST فيُطبَّع
  /// رقمًا قبل نموذج فلاتر (الذي يفترض num).
  Assessment _assessment(Map<String, dynamic> row) => Assessment.fromJson({
        ...row,
        'max_score': _num(row['max_score']),
        'pass_score': _num(row['pass_score']),
      });

  Score _score(Map<String, dynamic> row) => Score.fromJson({
        ...row,
        'score': _num(row['score']),
      });

  String _groupName(Map<String, dynamic> row) {
    final groups = row['groups'];
    if (groups is Map && groups['name'] is String) {
      return groups['name'] as String;
    }
    return '—';
  }

  double _num(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
}
