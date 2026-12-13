import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// صف إدخال درجة: طالب من roster مجموعة التقييم + درجته الحالية
/// ومسودة الإدخال المحلية وحالة رفض الحفظ (مرآة AssessmentDetailPage).
class ScoreRowData {
  const ScoreRowData({
    required this.member,
    required this.score,
    required this.raw,
    required this.effective,
    required this.invalid,
    this.failedKey,
    this.guardianName,
    this.guardianPhone,
  });

  final GroupMember member;

  /// درجة القاعدة — null = لا درجة مسجلة (غياب الصف في الويب).
  final Score? score;

  /// النص الخام المعروض في الحقل (مسودة أو درجة القاعدة).
  final String raw;

  /// القيمة الفعّالة للإحصاءات/الشارة/الإرسال: مسودة صالحة أو قاعدة؛
  /// والمرفوض حفظها تُحسب بقيمة القاعدة (MR-D27).
  final double? effective;

  /// مسودة سالبة/غير رقمية — تُبلَّغ فورًا (MR-D129).
  final bool invalid;

  /// مفتاح ARB لرسالة رفض الحفظ على هذا الصف، إن وُجد.
  final String? failedKey;

  /// ولي الأمر المحلول (اسم/رقم) — سلسلة الويب: guardian_phone ثم
  /// موبايل الطالب؛ جهة ولي الأمر المرتبطة (guardians) فجوة عقد مسماة.
  final String? guardianName;
  final String? guardianPhone;
}

/// بيانات تفاصيل التقييم — التفاصيل + الصفوف + الأسئلة + حالة الحفظ.
class AssessmentDetailData {
  const AssessmentDetailData({
    required this.detail,
    required this.rows,
    required this.questions,
    required this.pendingChanges,
    required this.saving,
    required this.flushScheduled,
  });

  final AssessmentDetail detail;
  final List<ScoreRowData> rows;
  final List<AssessmentQuestion> questions;

  /// تعديلات مسودة صالحة لم تُحفظ بعد — عدّاد زر «حفظ كل الدرجات».
  final int pendingChanges;
  final bool saving;
  final bool flushScheduled;

  int get scoredCount => rows.where((r) => r.effective != null).length;
  int get passedCount => rows
      .where(
        (r) =>
            r.effective != null && r.effective! >= detail.assessment.passScore,
      )
      .length;
  int get below50Count => rows.where((r) {
        final s = r.effective;
        if (s == null) return false;
        final pct = pctOf(s, detail.assessment.maxScore);
        return pct != null && pct < 50;
      }).length;

  double get questionsTotal => questions.fold(0, (sum, q) => sum + q.points);

  /// عدم تطابق مجموع الأسئلة مع النهائية (§5.7).
  bool get maxMismatch =>
      questions.isNotEmpty &&
      questionsTotal > 0 &&
      questionsTotal != detail.assessment.maxScore;

  /// لوحة الشرف: أعلى 3 بالنسبة (المرجع §3.11).
  List<({ScoreRowData row, int pct})> get honor {
    final scored = [
      for (final r in rows)
        if (r.effective != null)
          (
            row: r,
            pct: pctOf(r.effective!, detail.assessment.maxScore) ?? 0,
          ),
    ]..sort((a, b) => b.pct.compareTo(a.pct));
    return scored.take(3).toList();
  }
}

/// نتيجة عملية حفظ — للتوست في الواجهة بلا نص خام.
typedef SaveOutcome = ({int saved, String? errorKey, bool invalidDraft});

/// فيوموديل تفاصيل التقييم (family بمعرّف التقييم) — مرآة
/// AssessmentDetailPage: مسودات محلية، تجميع حفظ بعد هدوء 900ms من
/// مغادرة الحقل، «حفظ كل الدرجات» فوري، مرفوضات معلّمة على صفوفها،
/// وبانر مزامنة النهائية ولوحة شرف وإرسال واتساب.
class AssessmentDetailViewModel
    extends FamilyNotifier<UiState<AssessmentDetailData>, String> {
  AssessmentDetail? _detail;
  List<GroupMember> _members = const [];
  Map<String, Student> _students = const {};
  List<AssessmentQuestion> _questions = const [];
  final Map<String, String> _drafts = {};
  final Map<String, String> _failed = {};
  bool _saving = false;
  bool _flushScheduled = false;
  Timer? _flushTimer;

  @override
  UiState<AssessmentDetailData> build(String assessmentId) {
    // فكّ التركيب يفرّغ التعديلات المجدولة فورًا كما الويب.
    ref.onDispose(() {
      _flushTimer?.cancel();
      final entries = _changedEntries();
      if (entries.isNotEmpty) unawaited(_saveEntries(entries));
    });
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(gradesRepositoryProvider);
      _detail = await repo.get(teacherId, arg);
      _members = await ref
          .read(groupsRepositoryProvider)
          .listMembers(teacherId, _detail!.assessment.groupId);
      final students =
          await ref.read(studentsRepositoryProvider).list(teacherId);
      _students = {for (final s in students) s.id: s};
      _questions = await repo.questions(teacherId, arg);
      _publish();
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// إعادة قراءة الأسئلة فقط بعد إغلاق بانِي الأسئلة/الورقة.
  Future<void> reloadQuestions() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      _questions =
          await ref.read(gradesRepositoryProvider).questions(teacherId, arg);
      _publish();
    } catch (_) {
      // فشل إعادة القراءة يبقي المعروض كما هو — لا خطأ خام.
    }
  }

  void setDraft(String studentId, String raw) {
    _failed.remove(studentId);
    _drafts[studentId] = raw;
    _publish();
  }

  /// مغادرة الحقل: تجميع الحفظ بعد هدوء 900ms (أداء 3A-296).
  /// يعيد true إن وُجدت مسودة غير صالحة لتُبلَّغ فورًا.
  bool blurRow(String studentId) {
    if (!_drafts.containsKey(studentId)) return false;
    if (!parseScoreRaw(_drafts[studentId]!).valid) return true;
    _flushTimer?.cancel();
    _flushScheduled = true;
    _publish();
    _flushTimer = Timer(const Duration(milliseconds: 900), () {
      _flushScheduled = false;
      unawaited(_saveEntries(_changedEntries()));
    });
    return false;
  }

  /// «حفظ كل الدرجات» — تفريغ فوري لأي تعديلات متبقية.
  Future<SaveOutcome> saveAll() {
    _flushTimer?.cancel();
    _flushScheduled = false;
    return _saveEntries(_changedEntries());
  }

  List<ScoreEntry> _changedEntries() {
    final server = {
      for (final s in _detail?.scores ?? <Score>[]) s.studentId: s.score,
    };
    final entries = <ScoreEntry>[];
    for (final m in _members) {
      if (!_drafts.containsKey(m.studentId)) continue;
      final parsed = parseScoreRaw(_drafts[m.studentId]!);
      if (!parsed.valid) continue;
      if (parsed.score != server[m.studentId]) {
        entries.add(ScoreEntry(studentId: m.studentId, score: parsed.score));
      }
    }
    return entries;
  }

  Future<SaveOutcome> _saveEntries(List<ScoreEntry> entries) async {
    final invalidDraft = _members.any(
      (m) =>
          _drafts.containsKey(m.studentId) &&
          !parseScoreRaw(_drafts[m.studentId]!).valid,
    );
    if (entries.isEmpty) {
      _publish();
      return (saved: 0, errorKey: null, invalidDraft: invalidDraft);
    }
    // فحص النهائية محليًا قبل أي كتابة (MR-D27).
    final max = _detail!.assessment.maxScore;
    for (final e in entries) {
      final s = e.score;
      if (s != null && (s < 0 || s > max)) {
        _failed[e.studentId] = 'grades_score_above_max';
        _publish();
        return (
          saved: 0,
          errorKey: 'grades_score_above_max',
          invalidDraft: invalidDraft,
        );
      }
    }
    _saving = true;
    _publish();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref
          .read(gradesRepositoryProvider)
          .saveScores(teacherId, arg, entries);
      for (final e in entries) {
        _drafts.remove(e.studentId);
        _failed.remove(e.studentId);
      }
      _detail = await ref.read(gradesRepositoryProvider).get(teacherId, arg);
      _saving = false;
      _publish();
      return (
        saved: entries.length,
        errorKey: null,
        invalidDraft: invalidDraft
      );
    } on AppError catch (e) {
      for (final entry in entries) {
        _failed[entry.studentId] = e.arbKey;
      }
      _saving = false;
      _publish();
      return (saved: 0, errorKey: e.arbKey, invalidDraft: invalidDraft);
    } catch (_) {
      _saving = false;
      _publish();
      return (
        saved: 0,
        errorKey: 'common_unexpected_error',
        invalidDraft: invalidDraft,
      );

    }
  }

  /// مزامنة النهائية لمجموع الأسئلة (§5.7) — AppError عند الفشل.
  Future<AppError?> syncMax() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final total = _questions.fold<double>(0, (s, q) => s + q.points);
      final updated = await ref
          .read(gradesRepositoryProvider)
          .syncMax(teacherId, arg, total);
      _detail = AssessmentDetail(
        assessment: updated,
        groupName: _detail!.groupName,
        scores: _detail!.scores,
      );
      _publish();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  /// رابط واتساب إرسال الدرجة لولي الأمر (§5.6) — null بلا رقم صالح.
  String? scoreWaUrl(ScoreRowData row, String message) {
    final base = buildWaLink(row.guardianPhone);
    if (base == null) return null;
    return '$base?text=${Uri.encodeComponent(message)}';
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

  void _publish() {
    final detail = _detail;
    if (detail == null) return;
    final byStudent = {for (final s in detail.scores) s.studentId: s};
    final rows = [
      for (final m in _members)
        () {
          final server = byStudent[m.studentId];
          final raw = _drafts[m.studentId] ??
              (server == null ? '' : fmtScore(server.score));
          final parsed = parseScoreRaw(raw);
          final failedKey = _failed[m.studentId];
          final effective = failedKey != null
              ? server?.score
              : parsed.valid
                  ? parsed.score
                  : server?.score;
          final student = _students[m.studentId];
          return ScoreRowData(
            member: m,
            score: server,
            raw: raw,
            effective: effective,
            invalid: !parsed.valid,
            failedKey: failedKey,
            guardianName: (student?.guardianName?.trim().isNotEmpty ?? false)
                ? student!.guardianName
                : null,
            guardianPhone: student?.guardianPhone ?? student?.phone,
          );
        }(),
    ];
    state = UiState.data(
      AssessmentDetailData(
        detail: detail,
        rows: rows,
        questions: _questions,
        pendingChanges: _changedEntries().length,
        saving: _saving,
        flushScheduled: _flushScheduled,
      ),
    );
  }
}

final assessmentDetailViewModelProvider = NotifierProvider.family<
    AssessmentDetailViewModel, UiState<AssessmentDetailData>, String>(
  AssessmentDetailViewModel.new,
);
