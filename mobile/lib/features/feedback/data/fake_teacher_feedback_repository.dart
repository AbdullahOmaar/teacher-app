import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/data/teacher_feedback_repository.dart';

/// وهمية حتمية للملاحظات الواردة — بذور ثابتة (تواريخ 2026-11-28
/// 18:30) للاختبارات واللقطات؛ `errorToThrow` يحاكي فشل القراءة/الحفظ.
class FakeTeacherFeedbackRepository implements TeacherFeedbackRepository {
  FakeTeacherFeedbackRepository({
    List<TeacherFeedbackRow>? rows,
    this.submitAuthorUserId = 'owner-uid',
  }) : _rows = List.of(rows ?? _seed);

  static final List<TeacherFeedbackRow> _seed = [
    TeacherFeedbackRow(
      id: 'fb-1',
      teacherId: 'fake-teacher',
      authorUserId: 'assistant-1',
      kind: FeedbackKind.problem,
      body: 'رابط الحجز لا يفتح من بعض الهواتف.',
      status: FeedbackStatus.new_,
      createdAt: DateTime.utc(2026, 11, 28, 16, 30),
      updatedAt: DateTime.utc(2026, 11, 28, 16, 30),
    ),
    TeacherFeedbackRow(
      id: 'fb-2',
      teacherId: 'fake-teacher',
      authorUserId: 'owner-1',
      kind: FeedbackKind.suggestion,
      body: 'أضيفوا تذكيرًا قبل الحصة بساعة.',
      status: FeedbackStatus.read,
      createdAt: DateTime.utc(2026, 11, 28, 12, 30),
      updatedAt: DateTime.utc(2026, 11, 28, 14, 30),
    ),
    TeacherFeedbackRow(
      id: 'fb-3',
      teacherId: 'fake-teacher',
      authorUserId: 'assistant-1',
      kind: FeedbackKind.praise,
      body: 'التطبيق الجديد سهّل متابعة الحصص.',
      status: FeedbackStatus.closed,
      createdAt: DateTime.utc(2026, 11, 27, 18, 30),
      updatedAt: DateTime.utc(2026, 11, 28, 10, 30),
    ),
  ];

  final List<TeacherFeedbackRow> _rows;

  /// الخطأ الذي تُرميه العمليات (null = النجاح).
  AppError? errorToThrow;

  /// ما سُجّل من تغييرات حالة (id, status) — للفحص في الاختبارات.
  final List<({String id, FeedbackStatus status})> statusChanges = [];

  /// ما سُجّل من عمليات إرسال (kind, body) — للفحص في الاختبارات.
  final List<({FeedbackKind kind, String body})> submitted = [];

  /// كاتب الصفوف المُرسَلة من الوهمية — الافتراضي يطابق
  /// `FakeAuthGateway` الافتراضي (`owner-uid`) حتى يحلّ «أنت»
  /// في الاختبارات بعد الإرسال.
  final String submitAuthorUserId;

  /// نسخة من الصفوف الحالية (الأحدث أولًا).
  List<TeacherFeedbackRow> get rows =>
      List.of(_rows..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  @override
  Future<List<TeacherFeedbackRow>> list(String teacherId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return _rows
        .where((row) => row.teacherId == teacherId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<int> unreadCount(String teacherId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return _rows
        .where(
          (row) =>
              row.teacherId == teacherId &&
              row.status == FeedbackStatus.new_,
        )
        .length;
  }

  @override
  Future<void> setStatus(String id, FeedbackStatus status) async {
    if (errorToThrow != null) throw errorToThrow!;
    final index = _rows.indexWhere((row) => row.id == id);
    if (index == -1) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'feedback_status_error',
      );
    }
    statusChanges.add((id: id, status: status));
    final old = _rows[index];
    _rows[index] = TeacherFeedbackRow(
      id: old.id,
      teacherId: old.teacherId,
      authorUserId: old.authorUserId,
      kind: old.kind,
      body: old.body,
      status: status,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 11, 28, 18, 30),
    );
  }

  @override
  Future<SubmittedFeedback> submit(
    String teacherId,
    FeedbackKind kind,
    String body,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    submitted.add((kind: kind, body: body));
    final row = TeacherFeedbackRow(
      id: 'fb-submitted-${submitted.length}',
      teacherId: teacherId,
      authorUserId: submitAuthorUserId,
      kind: kind,
      body: body,
      status: FeedbackStatus.new_,
      // المرساة المثبّتة — حتى لا تتعفّن اللقطات بانزياح التاريخ.
      createdAt: DateTime.utc(2026, 11, 28, 18, 30),
      updatedAt: DateTime.utc(2026, 11, 28, 18, 30),
    );
    _rows.add(row);
    return SubmittedFeedback(id: row.id, status: FeedbackStatus.new_);
  }
}
