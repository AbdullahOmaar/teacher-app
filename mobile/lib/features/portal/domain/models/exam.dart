// موديلات الامتحانات أونلاين — عقود v2.1 §8-5 (من exams/api.ts حرفيًا).
// التصحيح كله خادمي؛ العميل يعرض فقط — لا إجابات صحيحة تصل للعميل
// قبل التسليم أبدًا.
import 'package:mister/features/portal/domain/models/portal.dart';

/// حالة الامتحان أونلاين.
enum OnlineExamStatus {
  draft,
  published,
  closed;

  String toDb() => name;

  static OnlineExamStatus fromDb(String value) => switch (value) {
        'published' => OnlineExamStatus.published,
        'closed' => OnlineExamStatus.closed,
        _ => OnlineExamStatus.draft,
      };
}

/// صف online_exams (EXAM_COLS).
class OnlineExam {
  const OnlineExam({
    required this.id,
    required this.teacherId,
    required this.assessmentId,
    required this.groupId,
    required this.status,
    required this.durationMinutes,
    required this.maxAttempts,
    required this.startsAt,
    required this.endsAt,
    required this.allowReview,
    required this.shuffleQuestions,
    required this.shuffleOptions,
    required this.createdAt,
    required this.updatedAt,
  });

  factory OnlineExam.fromJson(Map<String, dynamic> json) => OnlineExam(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        assessmentId: json['assessment_id'] as String,
        groupId: json['group_id'] as String,
        status: OnlineExamStatus.fromDb(json['status'] as String),
        durationMinutes: (json['duration_minutes'] as num?)?.toInt(),
        maxAttempts: (json['max_attempts'] as num?)?.toInt() ?? 1,
        startsAt: json['starts_at'] as String?,
        endsAt: json['ends_at'] as String?,
        allowReview: json['allow_review'] as bool? ?? false,
        shuffleQuestions: json['shuffle_questions'] as bool? ?? true,
        shuffleOptions: json['shuffle_options'] as bool? ?? true,
        createdAt: json['created_at'] as String,
        updatedAt: json['updated_at'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'assessment_id': assessmentId,
        'group_id': groupId,
        'status': status.toDb(),
        'duration_minutes': durationMinutes,
        'max_attempts': maxAttempts,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'allow_review': allowReview,
        'shuffle_questions': shuffleQuestions,
        'shuffle_options': shuffleOptions,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  final String id;
  final String teacherId;
  final String assessmentId;
  final String groupId;
  final OnlineExamStatus status;
  final int? durationMinutes;
  final int maxAttempts;
  final String? startsAt;
  final String? endsAt;
  final bool allowReview;
  final bool shuffleQuestions;
  final bool shuffleOptions;
  final String createdAt;
  final String updatedAt;
}

/// دخل تحديث الامتحان — كل الحقول اختيارية (الإنشاء بمسودة افتراضية).
class OnlineExamInput {
  const OnlineExamInput({
    this.status,
    this.durationMinutes,
    this.maxAttempts,
    this.startsAt,
    this.endsAt,
    this.allowReview,
    this.shuffleQuestions,
    this.shuffleOptions,
  });

  /// تحقق العميل قبل الإرسال (يطابق تحقق الويب حرفيًا):
  /// max_attempts ≥ 1، وduration > 0 إن ضُبط، وends_at > starts_at إن ضُبطا.
  /// يعيد مفتاح ARB للخطأ، أو null إن كان الدخل صالحًا.
  String? validate() {
    if (maxAttempts != null && maxAttempts! < 1) {
      return 'exams_api_error_max_attempts';
    }
    if (durationMinutes != null && durationMinutes! <= 0) {
      return 'exams_api_error_duration';
    }
    if (startsAt != null && endsAt != null) {
      final start = DateTime.tryParse(startsAt!);
      final end = DateTime.tryParse(endsAt!);
      if (start != null && end != null && !end.isAfter(start)) {
        return 'exams_api_error_window_order';
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        if (status != null) 'status': status!.toDb(),
        if (durationMinutes != null) 'duration_minutes': durationMinutes,
        if (maxAttempts != null) 'max_attempts': maxAttempts,
        if (startsAt != null) 'starts_at': startsAt,
        if (endsAt != null) 'ends_at': endsAt,
        if (allowReview != null) 'allow_review': allowReview,
        if (shuffleQuestions != null) 'shuffle_questions': shuffleQuestions,
        if (shuffleOptions != null) 'shuffle_options': shuffleOptions,
      };

  final OnlineExamStatus? status;
  final int? durationMinutes;
  final int? maxAttempts;
  final String? startsAt;
  final String? endsAt;
  final bool? allowReview;
  final bool? shuffleQuestions;
  final bool? shuffleOptions;
}

/// صف رابط امتحان (TOKEN_COLS — بلا token_hash أبدًا).
class ExamToken {
  const ExamToken({
    required this.id,
    required this.teacherId,
    required this.examId,
    required this.expiresAt,
    required this.revokedAt,
    required this.lastUsedAt,
    required this.createdAt,
  });

  factory ExamToken.fromJson(Map<String, dynamic> json) => ExamToken(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        examId: json['exam_id'] as String,
        expiresAt: json['expires_at'] as String,
        revokedAt: json['revoked_at'] as String?,
        lastUsedAt: json['last_used_at'] as String?,
        createdAt: json['created_at'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'exam_id': examId,
        'expires_at': expiresAt,
        'revoked_at': revokedAt,
        'last_used_at': lastUsedAt,
        'created_at': createdAt,
      };

  final String id;
  final String teacherId;
  final String examId;
  final String expiresAt;
  final String? revokedAt;
  final String? lastUsedAt;
  final String createdAt;
}

/// نتيجة إنشاء رابط امتحان — الخام يُعرض مرة واحدة (0008).
class CreatedExamLink {
  const CreatedExamLink({required this.rawToken, required this.expiresAt});

  final String rawToken;
  final String expiresAt;
}

/// سؤال كما يُعرض للطالب — بلا إجابة صحيحة أبدًا.
class ExamPresentationQuestion {
  const ExamPresentationQuestion({
    required this.id,
    required this.text,
    required this.points,
    required this.options,
  });

  factory ExamPresentationQuestion.fromJson(Map<String, dynamic> json) =>
      ExamPresentationQuestion(
        id: json['id'] as String,
        text: json['text'] as String,
        points: (json['points'] as num?)?.toDouble() ?? 0,
        options: (json['options'] as List? ?? const [])
            .map((o) => o as String)
            .toList(),
      );

  final String id;
  final String text;
  final double points;
  final List<String> options;
}

/// صف محاولة امتحان (ATTEMPT_COLS).
class ExamAttempt {
  const ExamAttempt({
    required this.id,
    required this.teacherId,
    required this.examId,
    required this.studentId,
    required this.attemptNo,
    required this.status,
    required this.seed,
    required this.presentation,
    required this.answers,
    required this.startedAt,
    required this.submittedAt,
    required this.score,
    required this.maxScore,
    required this.pct,
    required this.scorePosted,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ExamAttempt.fromJson(Map<String, dynamic> json) => ExamAttempt(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        examId: json['exam_id'] as String,
        studentId: json['student_id'] as String,
        attemptNo: (json['attempt_no'] as num?)?.toInt() ?? 0,
        status: json['status'] as String,
        seed: json['seed'] as String?,
        presentation: (json['presentation'] as List? ?? const [])
            .map(
              (q) => ExamPresentationQuestion.fromJson(q as Map<String, dynamic>),
            )
            .toList(),
        answers: (json['answers'] as Map<String, dynamic>?) ?? const {},
        startedAt: json['started_at'] as String?,
        submittedAt: json['submitted_at'] as String?,
        score: (json['score'] as num?)?.toDouble(),
        maxScore: (json['max_score'] as num?)?.toDouble(),
        pct: (json['pct'] as num?)?.toDouble(),
        scorePosted: json['score_posted'] as bool? ?? false,
        createdAt: json['created_at'] as String,
        updatedAt: json['updated_at'] as String,
      );

  final String id;
  final String teacherId;
  final String examId;
  final String studentId;
  final int attemptNo;

  /// 'in_progress' | 'submitted' | 'graded' | 'expired'.
  final String status;
  final String? seed;
  final List<ExamPresentationQuestion> presentation;

  /// {questionId: chosen}.
  final Map<String, dynamic> answers;
  final String? startedAt;
  final String? submittedAt;
  final double? score;
  final double? maxScore;
  final double? pct;
  final bool scorePosted;
  final String createdAt;
  final String updatedAt;
}

/// محاولة + اسم الطالب وكوده (للائحة المدرس).
class ExamAttemptItem extends ExamAttempt {
  const ExamAttemptItem({
    required super.id,
    required super.teacherId,
    required super.examId,
    required super.studentId,
    required super.attemptNo,
    required super.status,
    required super.seed,
    required super.presentation,
    required super.answers,
    required super.startedAt,
    required super.submittedAt,
    required super.score,
    required super.maxScore,
    required super.pct,
    required super.scorePosted,
    required super.createdAt,
    required super.updatedAt,
    required this.studentName,
    required this.studentCode,
  });

  factory ExamAttemptItem.fromJson(Map<String, dynamic> json) {
    final base = ExamAttempt.fromJson(json);
    final student = json['students'] as Map<String, dynamic>?;
    return ExamAttemptItem(
      id: base.id,
      teacherId: base.teacherId,
      examId: base.examId,
      studentId: base.studentId,
      attemptNo: base.attemptNo,
      status: base.status,
      seed: base.seed,
      presentation: base.presentation,
      answers: base.answers,
      startedAt: base.startedAt,
      submittedAt: base.submittedAt,
      score: base.score,
      maxScore: base.maxScore,
      pct: base.pct,
      scorePosted: base.scorePosted,
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
      studentName: (student?['name'] as String?)?.isNotEmpty == true
          ? student!['name'] as String
          : '—',
      studentCode: student?['public_code'] as String? ?? '',
    );
  }

  final String studentName;
  final String studentCode;
}

/// معلومات الامتحان للطالب صاحب الرابط (exam_info_by_token).
class ExamInfo {
  const ExamInfo({
    required this.title,
    required this.groupName,
    required this.status,
    required this.durationMinutes,
    required this.maxAttempts,
    required this.startsAt,
    required this.endsAt,
    required this.allowReview,
    required this.questionsCount,
    required this.totalPoints,
    required this.passScore,
    required this.brand,
  });

  factory ExamInfo.fromJson(Map<String, dynamic> json) {
    final exam = json['exam'] as Map<String, dynamic>;
    final brand = json['brand'] as Map<String, dynamic>?;
    return ExamInfo(
      title: exam['title'] as String,
      groupName: exam['group_name'] as String?,
      status: OnlineExamStatus.fromDb(exam['status'] as String),
      durationMinutes: (exam['duration_minutes'] as num?)?.toInt(),
      maxAttempts: (exam['max_attempts'] as num?)?.toInt() ?? 1,
      startsAt: exam['starts_at'] as String?,
      endsAt: exam['ends_at'] as String?,
      allowReview: exam['allow_review'] as bool? ?? false,
      questionsCount: (exam['questions_count'] as num?)?.toInt() ?? 0,
      totalPoints: (exam['total_points'] as num?)?.toDouble() ?? 0,
      passScore: (exam['pass_score'] as num?)?.toDouble() ?? 0,
      brand: PortalBrand.fromJson(brand),
    );
  }

  final String title;
  final String? groupName;
  final OnlineExamStatus status;
  final int? durationMinutes;
  final int maxAttempts;
  final String? startsAt;
  final String? endsAt;
  final bool allowReview;
  final int questionsCount;
  final double totalPoints;
  final double passScore;

  /// بلا show_mascot (عرض الامتحان لا يرندر التميمة).
  final PortalBrand brand;
}

/// نتيجة بدء محاولة (exam_start_attempt) — قد تكون استئنافًا.
class ExamStartResult {
  const ExamStartResult({
    required this.attemptId,
    required this.resumed,
    required this.attemptNo,
    required this.startedAt,
    required this.deadlineAt,
    required this.durationMinutes,
    required this.maxAttempts,
    required this.attemptsUsed,
    required this.studentName,
    required this.examTitle,
    required this.allowReview,
    required this.presentation,
  });

  factory ExamStartResult.fromJson(Map<String, dynamic> json) {
    final student = json['student'] as Map<String, dynamic>?;
    final exam = json['exam'] as Map<String, dynamic>?;
    return ExamStartResult(
      attemptId: json['attempt_id'] as String,
      resumed: json['resumed'] as bool? ?? false,
      attemptNo: (json['attempt_no'] as num?)?.toInt() ?? 1,
      startedAt: json['started_at'] as String,
      deadlineAt: json['deadline_at'] as String?,
      durationMinutes: (json['duration_minutes'] as num?)?.toInt(),
      maxAttempts: (json['max_attempts'] as num?)?.toInt() ?? 1,
      attemptsUsed: (json['attempts_used'] as num?)?.toInt() ?? 1,
      studentName: student?['name'] as String? ?? '',
      examTitle: exam?['title'] as String? ?? '',
      allowReview: exam?['allow_review'] as bool? ?? false,
      presentation: (json['presentation'] as List? ?? const [])
          .map(
            (q) => ExamPresentationQuestion.fromJson(q as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final String attemptId;
  final bool resumed;
  final int attemptNo;
  final String startedAt;
  final String? deadlineAt;
  final int? durationMinutes;
  final int maxAttempts;
  final int attemptsUsed;
  final String studentName;
  final String examTitle;
  final bool allowReview;
  final List<ExamPresentationQuestion> presentation;
}

/// سطر مراجعة بعد التسليم (يظهر فقط إن allow_review).
class ExamReviewItem {
  const ExamReviewItem({
    required this.questionId,
    required this.chosen,
    required this.correctAnswer,
    required this.isCorrect,
  });

  factory ExamReviewItem.fromJson(Map<String, dynamic> json) =>
      ExamReviewItem(
        questionId: json['question_id'] as String,
        chosen: json['chosen'] as String?,
        correctAnswer: json['correct_answer'] as String?,
        isCorrect: json['is_correct'] as bool? ?? false,
      );

  final String questionId;
  final String? chosen;
  final String? correctAnswer;
  final bool isCorrect;
}

/// نتيجة تسليم محاولة (exam_submit_attempt).
class ExamSubmitResult {
  const ExamSubmitResult({
    required this.alreadySubmitted,
    required this.score,
    required this.maxScore,
    required this.pct,
    required this.passed,
    required this.attemptNo,
    required this.attemptsUsed,
    required this.attemptsLeft,
    required this.review,
  });

  factory ExamSubmitResult.fromJson(Map<String, dynamic> json) =>
      ExamSubmitResult(
        alreadySubmitted: json['already_submitted'] as bool? ?? false,
        score: (json['score'] as num?)?.toDouble(),
        maxScore: (json['max_score'] as num?)?.toDouble(),
        pct: (json['pct'] as num?)?.toDouble(),
        passed: json['passed'] as bool?,
        attemptNo: (json['attempt_no'] as num?)?.toInt() ?? 0,
        attemptsUsed: (json['attempts_used'] as num?)?.toInt() ?? 0,
        attemptsLeft: (json['attempts_left'] as num?)?.toInt() ?? 0,
        review: (json['review'] as List?)
            ?.map((r) => ExamReviewItem.fromJson(r as Map<String, dynamic>))
            .toList(),
      );

  final bool alreadySubmitted;
  final double? score;
  final double? maxScore;
  final double? pct;
  final bool? passed;
  final int attemptNo;
  final int attemptsUsed;
  final int attemptsLeft;

  /// null = لا مراجعة (allow_review مغلق أو لم تُنشر الدرجة بعد).
  final List<ExamReviewItem>? review;
}

/// إجابات الطالب: {questionId: chosen}.
typedef ExamAnswers = Map<String, String>;
