import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/data/teacher_feedback_repository.dart';

/// تنفيذ TeacherFeedbackRepository — مرآة
/// `src/features/feedback/api.ts` حرفيًا (أعمدة الاستعلامات +
/// الترتيب الأحدث أولًا + حد 100 + عدّ exact + تحديث الحالة +
/// الإرسال عبر RPC بعقود v3.8 §9-6).
/// الأخطاء: الشبكة/المهلة وغياب المخطط يُعادان كما هما، والباقي
/// خطأ تحميل/حفظ عام بمفتاح ARB (نمط `ProfileRepositoryImpl`).
class TeacherFeedbackRepositoryImpl implements TeacherFeedbackRepository {
  TeacherFeedbackRepositoryImpl(this._service);

  final SupabaseService _service;

  static const String feedbackCols =
      'id, teacher_id, author_user_id, kind, body, status, created_at, updated_at';

  /// ترجمة خطأ القراءة: الشبكة/المهلة وغياب المخطط يُعادان كما هما
  /// (المتصل يميّزهما)؛ أي خطأ آخر ⇒ `feedback_list_error`.
  AppError _loadError(AppError e) {
    if (e.arbKey == 'common_network_error' ||
        e.arbKey == 'common_timeout' ||
        e.arbKey == 'common_schema_missing') {
      return e;
    }
    return const AppError(
      kind: AppErrorKind.unknown,
      arbKey: 'feedback_list_error',
    );
  }

  /// ترجمة خطأ تغيير الحالة: كما في القراءة، والباقي ⇒
  /// `feedback_status_error`.
  AppError _statusError(AppError e) {
    if (e.arbKey == 'common_network_error' ||
        e.arbKey == 'common_timeout' ||
        e.arbKey == 'common_schema_missing') {
      return e;
    }
    return const AppError(
      kind: AppErrorKind.unknown,
      arbKey: 'feedback_status_error',
    );
  }

  /// ترجمة خطأ الإرسال: كما في القراءة، والباقي ⇒
  /// `feedback_send_error`.
  AppError _submitError(AppError e) {
    if (e.arbKey == 'common_network_error' ||
        e.arbKey == 'common_timeout' ||
        e.arbKey == 'common_schema_missing') {
      return e;
    }
    return const AppError(
      kind: AppErrorKind.unknown,
      arbKey: 'feedback_send_error',
    );
  }

  @override
  Future<List<TeacherFeedbackRow>> list(String teacherId) async {
    try {
      final rows = await _service.selectDesc(
        'teacher_feedback',
        columns: feedbackCols,
        filters: {'teacher_id': teacherId},
        orderColumn: 'created_at',
        limit: 100,
      );
      return rows.map(TeacherFeedbackRow.fromJson).toList();
    } on AppError catch (e) {
      throw _loadError(e);
    }
  }

  @override
  Future<int> unreadCount(String teacherId) async {
    try {
      return await _service.countExact(
        'teacher_feedback',
        filters: {'teacher_id': teacherId, 'status': 'new'},
      );
    } on AppError catch (e) {
      throw _loadError(e);
    }
  }

  @override
  Future<void> setStatus(String id, FeedbackStatus status) async {
    try {
      await _service.updateRow(
        'teacher_feedback',
        {'status': feedbackStatusWire(status)},
        filters: {'id': id},
      );
    } on AppError catch (e) {
      throw _statusError(e);
    }
  }

  @override
  Future<SubmittedFeedback> submit(
    String teacherId,
    FeedbackKind kind,
    String body,
  ) async {
    try {
      final row = await _service.rpc('submit_teacher_feedback', {
        'p_teacher_id': teacherId,
        'p_kind': feedbackKindWire(kind),
        'p_body': body,
      });
      return SubmittedFeedback.fromJson(row ?? const {});
    } on AppError catch (e) {
      throw _submitError(e);
    }
  }
}
