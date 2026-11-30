// موديلات الملاحظات الواردة — عقود v3.0 §9-6 (F3-T9).
// منقولة حرفيًا من `src/types/database.ts` (FeedbackKind /
// FeedbackStatus / TeacherFeedbackRow) + `src/features/feedback/api.ts`
// (FEEDBACK_COLS). القيم السلكية (kind / status) هي سلاسل الويب نفسها.

/// نوع ملاحظة المدرس — مرآة FeedbackKind في الويب.
enum FeedbackKind { suggestion, problem, praise, other }

/// حالة ملاحظة المدرس — مرآة FeedbackStatus في الويب
/// (جديدة ← مقروءة ← مغلقة).
enum FeedbackStatus { new_, read, closed }

/// صف `teacher_feedback` — ملاحظة واردة لحساب المدرّس.
class TeacherFeedbackRow {
  const TeacherFeedbackRow({
    required this.id,
    required this.teacherId,
    required this.authorUserId,
    required this.kind,
    required this.body,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory TeacherFeedbackRow.fromJson(Map<String, dynamic> json) =>
      TeacherFeedbackRow(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        authorUserId: json['author_user_id'] as String,
        kind: _kindFromWire(json['kind'] as String),
        body: json['body'] as String,
        status: _statusFromWire(json['status'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String authorUserId;
  final FeedbackKind kind;
  final String body;
  final FeedbackStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// القيمة السلكية لحالة الملاحظة (`new` كلمة محجوزة في Dart —
/// القيمة تُكتب `new_` في الكود).
String feedbackStatusWire(FeedbackStatus status) => switch (status) {
      FeedbackStatus.new_ => 'new',
      FeedbackStatus.read => 'read',
      FeedbackStatus.closed => 'closed',
    };

/// القيمة السلكية لنوع الملاحظة (مرآة `FeedbackKind` في الويب).
String feedbackKindWire(FeedbackKind kind) => switch (kind) {
      FeedbackKind.suggestion => 'suggestion',
      FeedbackKind.problem => 'problem',
      FeedbackKind.praise => 'praise',
      FeedbackKind.other => 'other',
    };

/// نتيجة الإرسال — مرآة رد `submitFeedback` في الويب
/// (`{id, status}` — عقود v3.8 §9-6).
///
/// الحالة تُطبَّع كما في الويب: `read`/`closed` كما هما، وأي
/// قيمة أخرى (ومنها الغياب) ⇒ `new`.
class SubmittedFeedback {
  const SubmittedFeedback({required this.id, required this.status});

  factory SubmittedFeedback.fromJson(Map<String, dynamic> json) =>
      SubmittedFeedback(
        id: json['id'] as String? ?? '',
        status: switch (json['status'] as String? ?? 'new') {
          'read' => FeedbackStatus.read,
          'closed' => FeedbackStatus.closed,
          _ => FeedbackStatus.new_,
        },
      );

  final String id;
  final FeedbackStatus status;
}

FeedbackKind _kindFromWire(String value) => switch (value) {
      'suggestion' => FeedbackKind.suggestion,
      'problem' => FeedbackKind.problem,
      'praise' => FeedbackKind.praise,
      'other' => FeedbackKind.other,
      _ => throw ArgumentError.value(value, 'kind', 'قيمة نوع غير معروفة'),
    };

FeedbackStatus _statusFromWire(String value) => switch (value) {
      'new' => FeedbackStatus.new_,
      'read' => FeedbackStatus.read,
      'closed' => FeedbackStatus.closed,
      _ => throw ArgumentError.value(value, 'status', 'قيمة حالة غير معروفة'),
    };
