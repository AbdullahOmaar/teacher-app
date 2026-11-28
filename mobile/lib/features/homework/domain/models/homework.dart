import 'package:mister/features/attendance/domain/models/attendance.dart';

/// موديلات الواجبات — عقود فيز 2 v2.0 (§8-2). منقولة حرفيًا من
/// `src/features/homework/api.ts` في الويب.
///
/// الواجب ليس كيانًا مستقلًا في المخطط: هو العمود `homework_done` في صف
/// attendance نفسه، بجانب status (p/a/l/m أو null = لم يُسجَّل).
class HomeworkMark {
  const HomeworkMark({
    required this.sessionId,
    required this.studentId,
    required this.status,
    required this.homeworkDone,
  });

  factory HomeworkMark.fromJson(Map<String, dynamic> json) => HomeworkMark(
        sessionId: json['session_id'] as String,
        studentId: json['student_id'] as String,
        status: AttendanceValue.statusFromChar(json['status'] as String?),
        homeworkDone: json['homework_done'] as bool? ?? false,
      );

  final String sessionId;
  final String studentId;

  /// null = لم يُسجَّل حضور الطالب في الحصة بعد.
  final AttendanceStatus? status;
  final bool homeworkDone;

  HomeworkMark copyWith({bool? homeworkDone}) => HomeworkMark(
        sessionId: sessionId,
        studentId: studentId,
        status: status,
        homeworkDone: homeworkDone ?? this.homeworkDone,
      );

  Map<String, dynamic> toJson() => {
        'session_id': sessionId,
        'student_id': studentId,
        'status': AttendanceValue.statusChar(status),
        'homework_done': homeworkDone,
      };
}

/// دخل حفظ علامة واجب — عقود §8-2 (`saveMark`).
/// ملاحظة عقد: الكتابة في الويب تمرّ عبر مسار حفظ الحضور الموحّد (upsert
/// على صف attendance بقيمته الكاملة) — إعادة بناء الصف الكامل مسؤولية
/// التنفيذ الحقيقي؛ الدخل هنا يحمل ما يتغيّر من شاشة الواجبات فقط.
class HomeworkMarkInput {
  const HomeworkMarkInput({
    required this.sessionId,
    required this.studentId,
    required this.homeworkDone,
  });

  final String sessionId;
  final String studentId;
  final bool homeworkDone;

  Map<String, dynamic> toJson() => {
        'session_id': sessionId,
        'student_id': studentId,
        'homework_done': homeworkDone,
      };
}

/// ملخص واجب حصة — من `summarizeHomework` في الويب حرفيًا:
/// العدّادات للحاضرين فعليًا فقط (status في p/l/m).
class HomeworkSummary {
  const HomeworkSummary({
    required this.attended,
    required this.submitted,
    required this.pending,
    required this.rate,
  });

  /// الحاضرون فعليًا — أساس متابعة الواجب.
  final int attended;

  /// من الحاضرين: سلّموا الواجب.
  final int submitted;

  /// من الحاضرين: لسه ما سلّموش — attended - submitted دائمًا.
  final int pending;

  /// نسبة التسليم % من الحاضرين — null عند غياب أي حاضر (لا صفر مخترع).
  final int? rate;
}
