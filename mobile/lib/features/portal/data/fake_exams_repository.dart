// تنفيذ وهمي لـ ExamsRepository — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. بيانات عيّنة ثابتة بلا شبكة.
import 'package:mister/features/portal/data/exams_repository.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

class FakeExamsRepository implements ExamsRepository {
  FakeExamsRepository() {
    _exam = const OnlineExam(
      id: 'exam-fake-1',
      teacherId: 't-1',
      assessmentId: 'asmt-1',
      groupId: 'g-1',
      status: OnlineExamStatus.published,
      durationMinutes: 30,
      maxAttempts: 1,
      startsAt: null,
      endsAt: null,
      allowReview: true,
      shuffleQuestions: true,
      shuffleOptions: true,
      createdAt: '2026-11-29T00:00:00.000Z',
      updatedAt: '2026-11-29T00:00:00.000Z',
    );
    _tokens = [
      const ExamToken(
        id: 'et-fake-1',
        teacherId: 't-1',
        examId: 'exam-fake-1',
        expiresAt: '2026-12-29T00:00:00.000Z',
        revokedAt: null,
        lastUsedAt: null,
        createdAt: '2026-11-29T00:00:00.000Z',
      ),
    ];
    _attempts = [
      const ExamAttemptItem(
        id: 'att-fake-1',
        teacherId: 't-1',
        examId: 'exam-fake-1',
        studentId: 'st-1',
        attemptNo: 1,
        status: 'submitted',
        seed: null,
        presentation: [],
        answers: {},
        startedAt: '2026-11-29T15:00:00.000Z',
        submittedAt: '2026-11-29T15:20:00.000Z',
        score: 8,
        maxScore: 10,
        pct: 80,
        scorePosted: true,
        createdAt: '2026-11-29T00:00:00.000Z',
        updatedAt: '2026-11-29T00:00:00.000Z',
        studentName: 'طالب تجريبي',
        studentCode: 'T-001',
      ),
    ];
  }

  late OnlineExam _exam;
  late final List<ExamToken> _tokens;
  late final List<ExamAttemptItem> _attempts;

  int _tokenCounter = 1;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<OnlineExam?> getForAssessment(
    String teacherId,
    String assessmentId,
  ) async {
    await _delay();
    return _exam.assessmentId == assessmentId ? _exam : null;
  }

  @override
  Future<OnlineExam> create(
    String teacherId,
    String assessmentId,
    String groupId,
  ) async {
    await _delay();
    _exam = OnlineExam(
      id: 'exam-fake-new',
      teacherId: teacherId,
      assessmentId: assessmentId,
      groupId: groupId,
      status: OnlineExamStatus.draft,
      durationMinutes: null,
      maxAttempts: 1,
      startsAt: null,
      endsAt: null,
      allowReview: false,
      shuffleQuestions: true,
      shuffleOptions: true,
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
    );
    return _exam;
  }

  @override
  Future<OnlineExam> update(
    String teacherId,
    String examId,
    OnlineExamInput input,
  ) async {
    await _delay();
    _exam = OnlineExam(
      id: _exam.id,
      teacherId: _exam.teacherId,
      assessmentId: _exam.assessmentId,
      groupId: _exam.groupId,
      status: input.status ?? _exam.status,
      durationMinutes: input.durationMinutes ?? _exam.durationMinutes,
      maxAttempts: input.maxAttempts ?? _exam.maxAttempts,
      startsAt: input.startsAt ?? _exam.startsAt,
      endsAt: input.endsAt ?? _exam.endsAt,
      allowReview: input.allowReview ?? _exam.allowReview,
      shuffleQuestions: input.shuffleQuestions ?? _exam.shuffleQuestions,
      shuffleOptions: input.shuffleOptions ?? _exam.shuffleOptions,
      createdAt: _exam.createdAt,
      updatedAt: DateTime.now().toIso8601String(),
    );
    return _exam;
  }

  @override
  Future<void> delete(String teacherId, String examId) async {
    await _delay();
  }

  @override
  Future<CreatedExamLink> createLink(
    String teacherId,
    String examId,
    String? endsAt,
  ) async {
    await _delay();
    _tokenCounter++;
    final expiry = endsAt ??
        DateTime.now().add(const Duration(days: 30)).toIso8601String();
    _tokens.add(
      ExamToken(
        id: 'et-fake-$_tokenCounter',
        teacherId: teacherId,
        examId: examId,
        expiresAt: expiry,
        revokedAt: null,
        lastUsedAt: null,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
    return CreatedExamLink(
      rawToken: 'fake-exam-token-$_tokenCounter',
      expiresAt: expiry,
    );
  }

  @override
  Future<List<ExamToken>> tokens(String teacherId, String examId) async {
    await _delay();
    return _tokens.where((t) => t.examId == examId).toList();
  }

  @override
  Future<void> revokeToken(String teacherId, String tokenId) async {
    await _delay();
    final index = _tokens.indexWhere((t) => t.id == tokenId);
    if (index >= 0) {
      final old = _tokens[index];
      _tokens[index] = ExamToken(
        id: old.id,
        teacherId: old.teacherId,
        examId: old.examId,
        expiresAt: old.expiresAt,
        revokedAt: DateTime.now().toIso8601String(),
        lastUsedAt: old.lastUsedAt,
        createdAt: old.createdAt,
      );
    }
  }

  @override
  Future<List<ExamAttemptItem>> attempts(
    String teacherId,
    String examId,
  ) async {
    await _delay();
    return _attempts.where((a) => a.examId == examId).toList();
  }

  @override
  Future<ExamInfo> info(String rawToken) async {
    await _delay();
    return const ExamInfo(
      title: 'اختبار تجريبي',
      groupName: 'مجموعة تجريبية',
      status: OnlineExamStatus.published,
      durationMinutes: 30,
      maxAttempts: 1,
      startsAt: null,
      endsAt: null,
      allowReview: true,
      questionsCount: 2,
      totalPoints: 10,
      passScore: 5,
      brand: PortalBrand(
        name: 'منصة تجريبية',
        logoUrl: null,
        accent: '#2563eb',
        showMascot: true,
      ),
    );
  }

  @override
  Future<ExamStartResult> startAttempt(
    String rawToken,
    String studentCode,
  ) async {
    await _delay();
    return const ExamStartResult(
      attemptId: 'att-fake-new',
      resumed: false,
      attemptNo: 1,
      startedAt: '2026-11-29T15:00:00.000Z',
      deadlineAt: null,
      durationMinutes: 30,
      maxAttempts: 1,
      attemptsUsed: 1,
      studentName: 'طالب تجريبي',
      examTitle: 'اختبار تجريبي',
      allowReview: true,
      presentation: [
        ExamPresentationQuestion(
          id: 'q-1',
          text: 'ما ناتج ٢ + ٢؟',
          points: 5,
          options: ['٣', '٤', '٥'],
        ),
        ExamPresentationQuestion(
          id: 'q-2',
          text: 'ما ناتج ٣ × ٣؟',
          points: 5,
          options: ['٦', '٩', '١٢'],
        ),
      ],
    );
  }

  @override
  Future<ExamStartResult> startAttemptAccount(
    String rawToken,
    String sessionToken,
  ) =>
      startAttempt(rawToken, 'T-001');

  @override
  Future<ExamSubmitResult> submitAttempt(
    String rawToken,
    String attemptId,
    ExamAnswers answers,
  ) async {
    await _delay();
    return const ExamSubmitResult(
      alreadySubmitted: false,
      score: 5,
      maxScore: 10,
      pct: 50,
      passed: true,
      attemptNo: 1,
      attemptsUsed: 1,
      attemptsLeft: 0,
      review: null,
    );
  }
}
