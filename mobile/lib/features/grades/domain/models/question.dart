// بنك أسئلة التقييم — مرآة `src/features/grades/api.ts` في الويب:
// لا جدول بنك مستقل؛ الأسئلة تعيش في assessment_questions مرتبطة
// بتقييم واحد بترتيب position (QUESTION_COLS حرفيًا).

/// enum المخطط `question_type` حرفيًا.
enum QuestionType {
  mcq,
  essay;

  static QuestionType fromDb(String db) =>
      db == 'essay' ? QuestionType.essay : QuestionType.mcq;

  String get dbValue => name;
}

/// سؤال في بنك تقييم — جدول assessment_questions.
class AssessmentQuestion {
  const AssessmentQuestion({
    required this.id,
    required this.teacherId,
    required this.assessmentId,
    required this.position,
    required this.type,
    required this.text,
    this.options,
    this.correctAnswer,
    required this.points,
    required this.createdAt,
  });

  factory AssessmentQuestion.fromJson(Map<String, dynamic> json) =>
      AssessmentQuestion(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        assessmentId: json['assessment_id'] as String,
        position: (json['position'] as num).toInt(),
        type: QuestionType.fromDb(json['type'] as String),
        text: json['text'] as String,
        options: (json['options'] as List?)?.map((o) => '$o').toList(),
        correctAnswer: json['correct_answer'] as String?,
        points: (json['points'] as num?)?.toDouble() ?? 0,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String assessmentId;
  final int position;
  final QuestionType type;
  final String text;

  /// اختيارات MCQ (حتى 4) — null للمقالي.
  final List<String>? options;

  /// الإجابة الصحيحة/النموذجية — null عند غيابها.
  final String? correctAnswer;
  final double points;
  final DateTime createdAt;
}

/// دخل إضافة/تعديل سؤال — QuestionInput في الويب حرفيًا.
class QuestionInput {
  const QuestionInput({
    required this.type,
    required this.text,
    this.options,
    this.correctAnswer,
    required this.points,
  });

  final QuestionType type;
  final String text;
  final List<String>? options;
  final String? correctAnswer;
  final double points;

  Map<String, dynamic> toJson() => {
        'type': type.dbValue,
        'text': text,
        'options': options,
        'correct_answer': correctAnswer,
        'points': points,
      };
}

/// أخطاء حقول السؤال بمفاتيح ARB — validateQuestionInput في الويب
/// (3A-952): النص إلزامي، والدرجة رقم محدود ≥ 0.
class QuestionFieldErrors {
  const QuestionFieldErrors({this.textKey, this.pointsKey});

  final String? textKey;
  final String? pointsKey;

  bool get isValid => textKey == null && pointsKey == null;

  /// أول خطأ — للرمي من طبقة الريبو (questionInputError في الويب).
  String? get firstKey => textKey ?? pointsKey;
}

QuestionFieldErrors validateQuestionInput({
  required String text,
  required double points,
}) {
  return QuestionFieldErrors(
    textKey: text.trim().isEmpty ? 'grades_builder_text_required' : null,
    pointsKey: (!points.isFinite || points < 0)
        ? 'grades_builder_points_invalid'
        : null,
  );
}

/// تطبيع الأرقام العربية (٠-٩ و۰-۹) للاتينية قبل التحليل —
/// normalizeArabicNumberText في الويب (MR-D80).
String normalizeArabicNumberText(String raw) {
  final buffer = StringBuffer();
  for (final unit in raw.codeUnits) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      buffer.writeCharCode(0x30 + unit - 0x0660);
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      buffer.writeCharCode(0x30 + unit - 0x06F0);
    } else if (unit == 0x066B) {
      buffer.write('.');
    } else {
      buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}

/// تحليل خام حقل الدرجة — parseScoreRaw في الويب: فارغ = مسح صالح،
/// وسالب/غير رقمي = غير صالح يُبلَّغ لا يُبتلع (MR-D26).
({double? score, bool valid}) parseScoreRaw(String raw) {
  final text = normalizeArabicNumberText(raw).trim();
  if (text.isEmpty) return (score: null, valid: true);
  final n = double.tryParse(text);
  return (n != null && n.isFinite && n >= 0)
      ? (score: n, valid: true)
      : (score: null, valid: false);
}
