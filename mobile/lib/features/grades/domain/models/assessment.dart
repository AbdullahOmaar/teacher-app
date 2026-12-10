// موديلات الدرجات — عقود فيز 2 v2.0 (§8-2). منقولة حرفيًا من
// `src/features/grades/api.ts` و`src/types/database.ts` في الويب
// (ASSESS_COLS / QUESTION_COLS / SCORE_COLS).

/// enum المخطط `assessment_type` حرفيًا.
enum AssessmentType {
  exam,
  homework;

  static AssessmentType fromDb(String db) =>
      db == 'homework' ? AssessmentType.homework : AssessmentType.exam;

  String get dbValue => name;
}

/// مصدر الدرجة — قيد CHECK في المخطط (migration ‏0010).
enum ScoreSource {
  manual,
  onlineExam;

  static ScoreSource fromDb(String db) =>
      db == 'online_exam' ? ScoreSource.onlineExam : ScoreSource.manual;

  String get dbValue =>
      this == ScoreSource.onlineExam ? 'online_exam' : 'manual';
}

/// تقييم (امتحان/واجب) فوق مجموعة — جدول assessments.
class Assessment {
  const Assessment({
    required this.id,
    required this.teacherId,
    required this.groupId,
    required this.title,
    required this.type,
    required this.assessDate,
    required this.maxScore,
    required this.passScore,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Assessment.fromJson(Map<String, dynamic> json) => Assessment(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        groupId: json['group_id'] as String,
        title: json['title'] as String,
        type: AssessmentType.fromDb(json['type'] as String),
        assessDate: json['assess_date'] as String,
        maxScore: (json['max_score'] as num).toDouble(),
        passScore: (json['pass_score'] as num).toDouble(),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String groupId;
  final String title;
  final AssessmentType type;

  /// 'YYYY-MM-DD'.
  final String assessDate;
  final double maxScore;
  final double passScore;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// عنصر قائمة التقييمات — Assessment + إحصاءات محسوبة في الويب
/// (fetchAssessments): اسم المجموعة وعدّ الدرجات ومتوسط النسب وعدّ الأسئلة.
class AssessmentListItem extends Assessment {
  const AssessmentListItem({
    required super.id,
    required super.teacherId,
    required super.groupId,
    required super.title,
    required super.type,
    required super.assessDate,
    required super.maxScore,
    required super.passScore,
    required super.createdAt,
    required super.updatedAt,
    required this.groupName,
    required this.scoredCount,
    required this.avgPct,
    required this.questionsCount,
  });

  final String groupName;

  /// عدد الدرجات المسجلة في scores.
  final int scoredCount;

  /// متوسط نسب الطلاب المسجلين % — null عند غياب أي درجة.
  final int? avgPct;

  /// عدد أسئلة البنك المرتبطة (assessment_questions).
  final int questionsCount;
}

/// درجة طالب في تقييم — جدول scores، مفتاحه (assessment_id, student_id).
/// غياب الصف = لا درجة مسجلة.
class Score {
  const Score({
    required this.teacherId,
    required this.assessmentId,
    required this.studentId,
    required this.score,
    required this.source,
    this.examAttemptId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Score.fromJson(Map<String, dynamic> json) => Score(
        teacherId: json['teacher_id'] as String,
        assessmentId: json['assessment_id'] as String,
        studentId: json['student_id'] as String,
        score: (json['score'] as num).toDouble(),
        source: ScoreSource.fromDb(json['source'] as String),
        examAttemptId: json['exam_attempt_id'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String teacherId;
  final String assessmentId;
  final String studentId;
  final double score;
  final ScoreSource source;

  /// محاولة الامتحان الإلكتروني المرحّلة منها الدرجة — null للإدخال اليدوي.
  final String? examAttemptId;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// تفاصيل تقييم — عقود §8-2 (`GradesRepository.get`) — v2.2 مؤكد:
/// الويب لا يعرف نوعًا بهذا الاسم؛ التفاصيل مركّبة من
/// fetchAssessment (التقييم + اسم مجموعته) وfetchAssessmentScores
/// (درجاته — ScoreRow = صف جدول scores كما في `Score` هنا) —
/// وهذا الموديل يجمعهما كما هما بلا حقول إضافية.
class AssessmentDetail {
  const AssessmentDetail({
    required this.assessment,
    required this.groupName,
    required this.scores,
  });

  final Assessment assessment;

  /// من join ‏groups(name) — '—' عند غيابه في الويب.
  final String groupName;
  final List<Score> scores;
}

/// حقول إنشاء/تعديل تقييم — AssessmentInput في types/database.ts حرفيًا.
class AssessmentInput {
  const AssessmentInput({
    required this.groupId,
    required this.title,
    required this.type,
    required this.assessDate,
    required this.maxScore,
    required this.passScore,
  });

  final String groupId;
  final String title;
  final AssessmentType type;

  /// 'YYYY-MM-DD'.
  final String assessDate;
  final double maxScore;
  final double passScore;

  Map<String, dynamic> toJson() => {
        'group_id': groupId,
        'title': title,
        'type': type.dbValue,
        'assess_date': assessDate,
        'max_score': maxScore,
        'pass_score': passScore,
      };
}

/// عنصر حفظ درجة في الحفظ الجماعي — ScoreEntry في الويب حرفيًا
/// (grades/api.ts — v2.2): طالب + درجته؛ ‏score == null = مسح الدرجة
/// (حذف الصف). assessmentId معامل منفصل في `saveScores` لا جزء من الدخل.
class ScoreEntry {
  const ScoreEntry({required this.studentId, required this.score});

  final String studentId;

  /// null = مسح الدرجة.
  final double? score;

  Map<String, dynamic> toJson() => {
        'student_id': studentId,
        'score': score,
      };
}

/// النسبة = الدرجة ÷ النهائية × 100 (المرجع §3.4) — pctOf في الويب.
int? pctOf(double score, double max) {
  if (!(max > 0)) return null;
  return (score / max * 100).round();
}

/// لون شارة النسبة: أخضر إن ≥ نسبة النجاح، أحمر إن < 50%، وإلا كهرماني؛
/// وبلا درجة = none — pctTone في الويب.
enum PctTone { ok, warn, bad, none }

PctTone pctTone(int? pct, Assessment assessment) {
  if (pct == null) return PctTone.none;
  final passPct = assessment.maxScore > 0
      ? assessment.passScore / assessment.maxScore * 100
      : 0.0;
  if (pct >= passPct) return PctTone.ok;
  if (pct < 50) return PctTone.bad;
  return PctTone.warn;
}

/// تنسيق رقم درجة/نهائية: بلا كسور زائدة — fmtScore في الويب.
String fmtScore(double n) => '${(n * 100).round() / 100}';

/// درجة طالب في تبويب درجات ملفه — `StudentScoreItem` في الويب
/// حرفيًا (grades/api.ts — المرجع §3.4).
class StudentScoreItem {
  const StudentScoreItem({
    required this.assessmentId,
    required this.title,
    required this.type,
    required this.assessDate,
    required this.groupId,
    required this.groupName,
    required this.maxScore,
    required this.passScore,
    required this.score,
    required this.source,
    required this.pct,
  });

  final String assessmentId;
  final String title;
  final AssessmentType type;

  /// 'YYYY-MM-DD'.
  final String assessDate;
  final String groupId;
  final String groupName;
  final double maxScore;
  final double passScore;
  final double score;
  final ScoreSource source;

  /// النسبة % مقربة — محسوبة دائمًا من الدرجة والنهائية (كالويب).
  final int pct;
}
