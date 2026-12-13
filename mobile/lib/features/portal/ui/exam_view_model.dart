// فيوموديل أداء الامتحان — عقود v2.1 §8-5 (مرآة ExamPage.tsx في الويب).
// التصحيح كله خادمي؛ العميل يعرض فقط ويجمع الإجابات. المؤقّت التنازلي
// عرضٌ في الـView من deadline_at؛ التسليم التلقائي عند الصفر مرة واحدة.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/data/exam_answers_store.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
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
    this.accountStudentName,
    this.viaAccount = false,
  });

  final ExamStep step;
  final ExamInfo info;
  final ExamStartResult? startResult;
  final ExamAnswers answers;
  final ExamSubmitResult? submitResult;
  final String? accountStudentName;
  final bool viaAccount;

  ExamData copyWith({
    ExamStep? step,
    ExamInfo? info,
    ExamStartResult? startResult,
    ExamAnswers? answers,
    ExamSubmitResult? submitResult,
    String? accountStudentName,
    bool clearAccount = false,
    bool? viaAccount,
  }) =>
      ExamData(
        step: step ?? this.step,
        info: info ?? this.info,
        startResult: startResult ?? this.startResult,
        answers: answers ?? this.answers,
        submitResult: submitResult ?? this.submitResult,
        accountStudentName: clearAccount ? null : accountStudentName ?? this.accountStudentName,
        viaAccount: viaAccount ?? this.viaAccount,
      );

  /// عدد الأسئلة المجابة (من عرض المحاولة الحالية).
  int get answeredCount => answers.length;

  int get totalQuestions => startResult?.presentation.length ?? 0;
}

/// فيوموديل أداء الامتحان (family بالتوكن الخام من المسار).
class ExamViewModel extends FamilyNotifier<UiState<ExamData>, String> {
  String? _accountSession;

  /// مسودة الإجابات على الجهاز — غياب المخزن لا يمنع البدء أو الإجابة.
  ExamAnswersStore? _answersStore() {
    try {
      return ref.read(examAnswersStoreProvider);
    } catch (_) {
      return null;
    }
  }
  bool _starting = false;

  @override
  UiState<ExamData> build(String rawToken) {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final info = await ref.read(examsRepositoryProvider).info(arg);
      final accountName = await _savedAccountName();
      state = UiState.data(ExamData(step: ExamStep.intro, info: info, accountStudentName: accountName));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  Future<String?> _savedAccountName() async {
    _accountSession = null;
    try {
      final store = ref.read(portalSessionStoreProvider);
      final auth = ref.read(portalAuthServiceProvider);
      final saved = await store.read(PortalAccountRole.student);
      if (saved == null || saved.isEmpty) return null;
      final result = await auth.sessionStudents(saved);
      if (result.role != PortalAccountRole.student || result.studentId == null) {
        await store.clear(PortalAccountRole.student);
        return null;
      }
      _accountSession = saved;
      return _studentName(result);
    } on AppError catch (error) {
      if (error.arbKey == 'portal_link_invalid_error') {
        await ref.read(portalSessionStoreProvider).clear(PortalAccountRole.student);
      }
      return null;
    } catch (_) {
      // A failed account lookup does not block entry by exam code.
      return null;
    }
  }

  String _studentName(PortalLoginResult result) => result.students
      .where((student) => student.id == result.studentId)
      .firstOrNull?.name ?? result.username;

  Future<List<PortalLoginChoice>> loginForExam(String username, String password) async {
    final outcome = await ref.read(portalAuthServiceProvider).login(username, password);
    switch (outcome) {
      case PortalLoginChoices(:final choices):
        return choices;
      case PortalLoginSession(:final result):
        await _acceptStudentSession(result);
        return const [];
    }
  }

  Future<void> chooseCentreForExam(String username, String password, String accountId) async {
    final result = await ref.read(portalAuthServiceProvider).chooseCentre(username, password, accountId);
    await _acceptStudentSession(result);
  }

  Future<void> _acceptStudentSession(PortalLoginResult result) async {
    final token = result.sessionToken;
    if (token == null || token.isEmpty) throw AppError.unknown();
    if (result.role != PortalAccountRole.student || result.studentId == null) {
      await ref.read(portalAuthServiceProvider).logout(token);
      throw const AppError(kind: AppErrorKind.auth, arbKey: 'exam_error_student_account');
    }
    await ref.read(portalSessionStoreProvider).save(PortalAccountRole.student, token);
    _accountSession = token;
    try {
      await startWithAccount();
    } finally {
      final data = state;
      if (_accountSession != null && data is UiData<ExamData> && data.value.step == ExamStep.intro) {
        state = UiState.data(data.value.copyWith(accountStudentName: _studentName(result)));
      }
    }
  }

  Future<void> switchAccount() async {
    final token = _accountSession;
    _accountSession = null;
    await ref.read(portalSessionStoreProvider).clear(PortalAccountRole.student);
    final data = state;
    if (data is UiData<ExamData>) {
      state = UiState.data(data.value.copyWith(clearAccount: true));
    }
    if (token != null) await ref.read(portalAuthServiceProvider).logout(token);
  }

  Future<void> startWithAccount() async {
    final token = _accountSession;
    if (token == null) return;
    try {
      await _begin(() => ref.read(examsRepositoryProvider).startAttemptWithAccount(arg, token), viaAccount: true);
    } on AppError catch (error) {
      if (error.arbKey == 'exam_error_account_session') await switchAccount();
      rethrow;
    }
  }

  /// Start by student code without altering a saved account.
  Future<void> start(String studentCode) async {
    final code = normalizeStudentCode(studentCode);
    if (code.isEmpty) return;
    await _begin(() => ref.read(examsRepositoryProvider).startAttempt(arg, code), viaAccount: false);
  }

  Future<void> _begin(Future<ExamStartResult> Function() startAttempt, {required bool viaAccount}) async {
    final data = state;
    if (data is! UiData<ExamData> || data.value.step != ExamStep.intro || _starting) return;
    _starting = true;
    try {
      final result = await startAttempt();
      final latest = state;
      if (latest is UiData<ExamData> && latest.value.step == ExamStep.intro) {
        final saved =
            await _answersStore()?.read(result.attemptId) ?? const {};
        state = UiState.data(
          latest.value.copyWith(
            step: ExamStep.answering,
            startResult: result,
            answers: saved,
            viaAccount: viaAccount,
          ),
        );
      }
    } finally {
      _starting = false;
    }
  }

  /// اختيار إجابة سؤال — حالة عرض محلية فقط (بلا نداء خادم).
  void setAnswer(String questionId, String chosen) {
    final data = state;
    if (data is! UiData<ExamData>) return;
    final answers = Map<String, String>.of(data.value.answers);
    answers[questionId] = chosen;
    state = UiState.data(data.value.copyWith(answers: answers));
    final attemptId = data.value.startResult?.attemptId;
    final store = _answersStore();
    if (attemptId != null && store != null) {
      unawaited(store.write(attemptId, answers));
    }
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
    await _answersStore()?.clear(start.attemptId);
  }

  /// محاولة تانية (إن بقيت) — إعادة تحميل المقدمة من جديد.
  Future<void> retry() => load();
}

final examViewModelProvider =
    NotifierProvider.family<ExamViewModel, UiState<ExamData>, String>(
  ExamViewModel.new,
);
