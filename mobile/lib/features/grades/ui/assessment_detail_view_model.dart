import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';

/// صف إدخال درجة: طالب من roster مجموعة التقييم + درجته الحالية.
class ScoreRowData {
  const ScoreRowData({required this.member, required this.score});

  final GroupMember member;

  /// null = لا درجة مسجلة (غياب الصف في الويب).
  final Score? score;
}

/// بيانات تفاصيل التقييم — التفاصيل + صفوف طلاب مجموعته بدرجاتهم.
class AssessmentDetailData {
  const AssessmentDetailData({required this.detail, required this.rows});

  final AssessmentDetail detail;
  final List<ScoreRowData> rows;

  int get scoredCount => rows.where((r) => r.score != null).length;
  int get passedCount => rows
      .where((r) => r.score != null && r.score!.score >= detail.assessment.passScore)
      .length;
  int get below50Count => rows.where((r) {
        final s = r.score;
        if (s == null) return false;
        final pct = pctOf(s.score, detail.assessment.maxScore);
        return pct != null && pct < 50;
      }).length;
}

/// فيوموديل تفاصيل التقييم (family بمعرّف التقييم) — إدخال الدرجات
/// يدويًا فقط هنا؛ درجات الامتحان الإلكتروني أونلاين (F2-T5b).
class AssessmentDetailViewModel
    extends FamilyNotifier<UiState<AssessmentDetailData>, String> {
  @override
  UiState<AssessmentDetailData> build(String assessmentId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final detail =
          await ref.read(gradesRepositoryProvider).get(teacherId, arg);
      final members = await ref
          .read(groupsRepositoryProvider)
          .listMembers(teacherId, detail.assessment.groupId);
      final byStudent = {for (final s in detail.scores) s.studentId: s};
      state = UiState.data(
        AssessmentDetailData(
          detail: detail,
          rows: [
            for (final m in members)
              ScoreRowData(member: m, score: byStudent[m.studentId]),
          ],
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// حفظ درجة طالب (أو مسحها عند null) — عبر الحفظ الجماعي
  /// (v2.2: قائمة بعنصر واحد)؛ يعيد AppError عند الفشل.
  Future<AppError?> saveScore(String studentId, double? score) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(gradesRepositoryProvider).saveScores(
            teacherId,
            arg,
            [ScoreEntry(studentId: studentId, score: score)],
          );
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  /// حذف التقييم نهائيًا (أسئلته ودرجاته تُحذف معه) — AppError عند الفشل.
  Future<AppError?> deleteAssessment() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(gradesRepositoryProvider).delete(teacherId, arg);
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final assessmentDetailViewModelProvider = NotifierProvider.family<
    AssessmentDetailViewModel, UiState<AssessmentDetailData>, String>(
  AssessmentDetailViewModel.new,
);
