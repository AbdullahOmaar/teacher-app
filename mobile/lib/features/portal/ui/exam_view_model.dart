// فيوموديل أداء الامتحان — عقود v2.1 §8-5 (مرآة ExamPage.tsx في الويب).
// التصحيح كله خادمي؛ العميل يعرض فقط ويجمع الإجابات. المؤقّت التنازلي
// عرضٌ في الـView من deadline_at؛ التسليم التلقائي عند الصفر مرة واحدة.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

/// خطوة أداء الامتحان الحالية.
enum ExamStep { intro, answering, result }

/// بيانات أداء الامتحان — خطوة واحدة + محتواها.
class ExamData {
  const ExamData({
    required this.step,
    required this.info,
    this.startResult,
    this.answers = const {},
    this.submitResult,
  });

  final ExamStep step;
  final ExamInfo info;
  final ExamStartResult? startResult;
  final ExamAnswers answers;
  final ExamSubmitResult? submitResult;

  ExamData copyWith({
    ExamStep? step,
    ExamInfo? info,
    ExamStartResult? startResult,
    ExamAnswers? answers,
    ExamSubmitResult? submitResult,
  }) =>
      ExamData(
        step: step ?? this.step,
        info: info ?? this.info,
        startResult: startResult ?? this.startResult,
        answers: answers ?? this.answers,
        submitResult: submitResult ?? this.submitResult,
      );

  /// عدد الأسئلة المجابة (من عرض المحاولة الحالية).
  int get answeredCount => answers.length;

  int get totalQuestions => startResult?.presentation.length ?? 0;
}

/// فيوموديل أداء الامتحان (family بالتوكن الخام من المسار).
class ExamViewModel extends FamilyNotifier<UiState<ExamData>, String> {
  @override
  UiState<ExamData> build(String rawToken) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final info = await ref.read(examsRepositoryProvider).info(arg);
      state = UiState.data(ExamData(step: ExamStep.intro, info: info));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// بدء المحاولة بكود الطالب (تطبيع الكود حرفيًا — trim + upper).
  Future<void> start(String studentCode) async {
    final data = state;
    if (data is! UiData<ExamData>) return;
    final code = normalizeStudentCode(studentCode);
    if (code.isEmpty) return;
    final result = await ref
        .read(examsRepositoryProvider)
        .startAttempt(arg, code);
    state = UiState.data(
      data.value.copyWith(step: ExamStep.answering, startResult: result),
    );
  }

  /// اختيار إجابة سؤال — حالة عرض محلية فقط (بلا نداء خادم).
  void setAnswer(String questionId, String chosen) {
    final data = state;
    if (data is! UiData<ExamData>) return;
    final answers = Map<String, String>.of(data.value.answers);
    answers[questionId] = chosen;
    state = UiState.data(data.value.copyWith(answers: answers));
  }

  /// تسليم المحاولة — النتيجة والتصحيح من الخادم فقط.
  Future<void> submit() async {
    final data = state;
    if (data is! UiData<ExamData>) return;
    final start = data.value.startResult;
    if (start == null) return;
    final result = await ref.read(examsRepositoryProvider).submitAttempt(
          arg,
          start.attemptId,
          data.value.answers,
        );
    state = UiState.data(
      data.value.copyWith(step: ExamStep.result, submitResult: result),
    );
  }

  /// محاولة تانية (إن بقيت) — إعادة تحميل المقدمة من جديد.
  Future<void> retry() => load();
}

final examViewModelProvider =
    NotifierProvider.family<ExamViewModel, UiState<ExamData>, String>(
  ExamViewModel.new,
);
