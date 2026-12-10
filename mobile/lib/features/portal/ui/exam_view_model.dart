// فيوموديل أداء الامتحان — عقود v2.1 §8-5 (مرآة ExamPage.tsx في الويب).
// التصحيح كله خادمي؛ العميل يعرض فقط ويجمع الإجابات. المؤقّت التنازلي
// عرضٌ في الـView من deadline_at؛ التسليم التلقائي عند الصفر مرة واحدة.
// الدخول بالكود أو بحساب الطالب (0121) بنفس نموذج/جلسة بوابة الطالب،
// والإجابات تُحفظ محليًا وتُستعاد عند استئناف المحاولة.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/data/portal_error_mapper.dart';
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
    this.sessionStudentName,
    this.choices = const [],
  });

  final ExamStep step;
  final ExamInfo info;
  final ExamStartResult? startResult;
  final ExamAnswers answers;
  final ExamSubmitResult? submitResult;

  /// اسم الطالب صاحب جلسة الحساب المحفوظة/الحية — null بلا جلسة.
  final String? sessionStudentName;

  /// سناتر الاختيار عند تعدد مطابقات دخول الحساب (0099).
  final List<PortalLoginChoice> choices;

  ExamData copyWith({
    ExamStep? step,
    ExamInfo? info,
    ExamStartResult? startResult,
    ExamAnswers? answers,
    ExamSubmitResult? submitResult,
    String? sessionStudentName,
    bool clearSessionStudentName = false,
    List<PortalLoginChoice>? choices,
  }) =>
      ExamData(
        step: step ?? this.step,
        info: info ?? this.info,
        startResult: startResult ?? this.startResult,
        answers: answers ?? this.answers,
        submitResult: submitResult ?? this.submitResult,
        sessionStudentName: clearSessionStudentName
            ? null
            : sessionStudentName ?? this.sessionStudentName,
        choices: choices ?? this.choices,
      );

  /// عدد الأسئلة المجابة (من عرض المحاولة الحالية).
  int get answeredCount => answers.length;

  int get totalQuestions => startResult?.presentation.length ?? 0;
}

/// فيوموديل أداء الامتحان (family بالتوكن الخام من المسار).
class ExamViewModel extends FamilyNotifier<UiState<ExamData>, String> {
  String? _sessionToken;

  // اعتماد دخول الحساب أثناء اختيار السنتر — ذاكرة فقط.
  String? _pendingUsername;
  String? _pendingPassword;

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
      await _restoreSession();
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// جلسة حساب طالب محفوظة (بوابة الطالب) تُتحقق خادميًا — نفس نمط
  /// StudentPortalPage: دور غير الطالب أو جلسة ميتة تُمسح محليًا.
  Future<void> _restoreSession() async {
    final store = ref.read(portalSessionStoreProvider);
    final saved = await store.read(PortalAccountRole.student);
    if (saved == null) return;
    try {
      final info =
          await ref.read(portalAuthServiceProvider).sessionStudents(saved);
      if (info.role != PortalAccountRole.student || info.studentId == null) {
        await store.clear(PortalAccountRole.student);
        return;
      }
      _sessionToken = saved;
      _setSessionName(info);
    } catch (_) {
      await store.clear(PortalAccountRole.student);
    }
  }

  void _setSessionName(PortalSessionInfo info) {
    final data = state;
    if (data is! UiData<ExamData>) return;
    final name = info.students
            .where((s) => s.id == info.studentId)
            .map((s) => s.name)
            .firstOrNull ??
        info.students.firstOrNull?.name ??
        '';
    state = UiState.data(
      data.value.copyWith(sessionStudentName: name),
    );
  }

  Future<void> _begin(ExamStartResult result) async {
    final data = state;
    if (data is! UiData<ExamData>) return;
    state = UiState.data(
      data.value.copyWith(
        step: ExamStep.answering,
        startResult: result,
        answers: const {},
        choices: const [],
      ),
    );
    // استئناف محاولة جارية يستعيد إجابات هذا الجهاز إن وُجدت —
    // والمخزن المحلي لا يحجب بدء الامتحان أبدًا: تُطبّق الاستعادة
    // عند وصولها ما لم يكن الطالب اختار إجابة بعد.
    final saved =
        await ref.read(examAnswersStoreProvider).load(result.attemptId);
    final current = state;
    if (saved.isNotEmpty &&
        current is UiData<ExamData> &&
        current.value.step == ExamStep.answering &&
        current.value.startResult?.attemptId == result.attemptId &&
        current.value.answers.isEmpty) {
      state = UiState.data(current.value.copyWith(answers: saved));
    }
  }

  /// بدء المحاولة بكود الطالب (تطبيع الكود حرفيًا — trim + upper).
  Future<void> start(String studentCode) async {
    final code = normalizeStudentCode(studentCode);
    if (code.isEmpty) return;
    final result =
        await ref.read(examsRepositoryProvider).startAttempt(arg, code);
    await _begin(result);
  }

  /// بدء بجلسة الحساب القائمة (محفوظة أو حية بعد دخول للتو).
  Future<void> startWithAccount() async {
    final token = _sessionToken;
    if (token == null) return;
    try {
      final result = await ref
          .read(examsRepositoryProvider)
          .startAttemptAccount(arg, token);
      await _begin(result);
    } on AppError catch (e) {
      // جلسة ماتت بين التحقق والبدء: تُمسح حتى يعود نموذج الدخول
      // بدل زر متابعة بجلسة ميتة (كما الويب حرفيًا).
      if (e.arbKey == 'exam_error_session_invalid') {
        await ref
            .read(portalSessionStoreProvider)
            .clear(PortalAccountRole.student);
        _sessionToken = null;
        final data = state;
        if (data is UiData<ExamData>) {
          state = UiState.data(
            data.value.copyWith(clearSessionStudentName: true),
          );
        }
      }
      rethrow;
    }
  }

  /// دخول بحساب الطالب من بطاقة الامتحان — حساب ولي أمر يُرفض
  /// وتُبطل جلسته فورًا (الخادم يرفضه أصلًا برسالة مصممة).
  Future<void> loginWithAccount(String username, String password) async {
    final auth = ref.read(portalAuthServiceProvider);
    final outcome = await auth.loginStart(username, password);
    switch (outcome.kind) {
      case LoginOutcomeKind.choices:
        _pendingUsername = username;
        _pendingPassword = password;
        final data = state;
        if (data is UiData<ExamData>) {
          state = UiState.data(
            data.value.copyWith(choices: outcome.choices),
          );
        }
      case LoginOutcomeKind.error:
        throw mapPortalAuthError(outcome.message, 'portal_login_error');
      case LoginOutcomeKind.session:
        await _handleLoggedIn(outcome.result!);
    }
  }

  /// إكمال دخول الحساب باختيار سنتر.
  Future<void> chooseCentre(String accountId) async {
    final username = _pendingUsername;
    final password = _pendingPassword;
    if (username == null || password == null) return;
    try {
      final result = await ref
          .read(portalAuthServiceProvider)
          .loginChoose(username, password, accountId);
      _pendingUsername = null;
      _pendingPassword = null;
      await _handleLoggedIn(result);
    } on AppError {
      _pendingUsername = null;
      _pendingPassword = null;
      final data = state;
      if (data is UiData<ExamData>) {
        state = UiState.data(data.value.copyWith(choices: const []));
      }
      rethrow;
    }
  }

  /// رجوع من منتقي السنتر لنموذج دخول الحساب.
  void backFromCentrePicker() {
    _pendingUsername = null;
    _pendingPassword = null;
    final data = state;
    if (data is UiData<ExamData>) {
      state = UiState.data(data.value.copyWith(choices: const []));
    }
  }

  Future<void> _handleLoggedIn(PortalLoginResult result) async {
    if (result.role != PortalAccountRole.student || result.studentId == null) {
      // حساب ولي أمر: تُبطل الجلسة وتُمسح فورًا — الامتحان لا يبدأ
      // إلا بحساب الطالب نفسه.
      final token = result.sessionToken;
      if (token != null) {
        await ref.read(portalAuthServiceProvider).logout(token);
      }
      await ref
          .read(portalSessionStoreProvider)
          .clear(PortalAccountRole.student);
      throw const AppError(
        kind: AppErrorKind.auth,
        arbKey: 'exam_error_student_account_required',
      );
    }
    _sessionToken = result.sessionToken;
    await ref
        .read(portalSessionStoreProvider)
        .save(PortalAccountRole.student, result.sessionToken!);
    _setSessionName(result);
    await startWithAccount();
  }

  /// تبديل الحساب: خروج الجلسة ومسحها حتى يعود نموذج الدخول.
  Future<void> switchAccount() async {
    final token = _sessionToken;
    if (token != null) {
      await ref.read(portalAuthServiceProvider).logout(token);
    }
    await ref.read(portalSessionStoreProvider).clear(PortalAccountRole.student);
    _sessionToken = null;
    final data = state;
    if (data is UiData<ExamData>) {
      state = UiState.data(
        data.value.copyWith(clearSessionStudentName: true),
      );
    }
  }

  /// اختيار إجابة سؤال — يُحفظ محليًا فورًا (استئناف بلا ضياع).
  void setAnswer(String questionId, String chosen) {
    final data = state;
    if (data is! UiData<ExamData>) return;
    final answers = Map<String, String>.of(data.value.answers);
    answers[questionId] = chosen;
    state = UiState.data(data.value.copyWith(answers: answers));
    final attemptId = data.value.startResult?.attemptId;
    if (attemptId != null) {
      // أفضل جهد: فشل التخزين لا يعطّل الحل (كما الويب).
      ref.read(examAnswersStoreProvider).save(attemptId, answers);
    }
  }

  /// تسليم المحاولة — النتيجة والتصحيح من الخادم فقط؛ النجاح يمسح
  /// الإجابات المحلية، والفشل يبقيها لإعادة المحاولة.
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
    // مسح محلي بأفضل جهد — لا يحجب عرض النتيجة أبدًا.
    unawaited(ref.read(examAnswersStoreProvider).clear(start.attemptId));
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
