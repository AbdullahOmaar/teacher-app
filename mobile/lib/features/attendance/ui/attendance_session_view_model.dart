import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// صف طالب في قائمة تحضير حصة: الطالب + قيمته الحالية (المحفوظة
/// أو المعلّقة في الطابور — الأحدث يكسب بعقد LWW) + الانصراف.
class AttendanceStudentRow {
  const AttendanceStudentRow({
    required this.student,
    required this.value,
    this.leftAt,
    this.pending = false,
    this.failed = false,
  });

  final Student student;
  final AttendanceValue value;
  final DateTime? leftAt;

  /// قيمة في طابور الأوفلاين لم تُزامَن بعد.
  final bool pending;

  /// قيمة فشل مزامنتها نهائيًا (بعد MAX_ATTEMPTS) — ظاهرة للمستخدم.
  final bool failed;

  AttendanceStudentRow copyWith({
    AttendanceValue? value,
    DateTime? leftAt,
    bool? pending,
    bool? failed,
  }) {
    return AttendanceStudentRow(
      student: student,
      value: value ?? this.value,
      leftAt: leftAt ?? this.leftAt,
      pending: pending ?? this.pending,
      failed: failed ?? this.failed,
    );
  }
}

/// بيانات شاشة حضور حصة واحدة.
class AttendanceSessionData {
  const AttendanceSessionData({
    required this.session,
    required this.groupName,
    required this.rows,
    required this.pendingCount,
  });

  final Session session;
  final String groupName;
  final List<AttendanceStudentRow> rows;

  /// عدد تغييرات هذه الحصة المعلّقة في الطابور (بلا الفاشلة نهائيًا).
  final int pendingCount;

  bool get isCancelled => session.status == SessionStatus.cancelled;

  int get unmarkedCount => rows.where((r) => r.value.status == null).length;

  AttendanceSessionData copyWith({
    List<AttendanceStudentRow>? rows,
    int? pendingCount,
  }) {
    return AttendanceSessionData(
      session: session,
      groupName: groupName,
      rows: rows ?? this.rows,
      pendingCount: pendingCount ?? this.pendingCount,
    );
  }
}

/// فيوموديل حضور حصة (F1-T7) — الحصة تُفتح بمعرّفها فقط (روابط
/// الرئيسية/الجدول/الإشعارات). الحفظ فوري عند كل تعليم: أونلاين =
/// `saveValue`، وعند فشل شبكي تُحفَظ القيمة في طابور الأوفلاين
/// وتظهر «قيد الانتظار» (العقد: الأوفلاين للحضور فقط، LWW).
/// قبل أي حفظ مباشر وبعد رجوع الاتصال يُصرَّف الطابور أولًا حتى
/// لا تسبق قيمة قديمة معلّقة قيمة أحدث محفوظة (ترتيب LWW).
class AttendanceSessionViewModel
    extends FamilyNotifier<UiState<AttendanceSessionData>, String> {
  @override
  UiState<AttendanceSessionData> build(String sessionId) {
    Future.microtask(load);
    return const UiState.loading();
  }

  String get _sessionId => arg;

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final scheduleRepo = ref.read(scheduleRepositoryProvider);
      final session = await scheduleRepo.sessionById(teacherId, _sessionId);
      if (session == null) {
        state = const UiState.error(
          AppError(
            kind: AppErrorKind.unknown,
            arbKey: 'attendance_param_session_missing',
          ),
        );
        return;
      }
      // تصريف أي معلّقات أولًا (أفضل جهد — الفشل لا يمنع العرض).
      await _drainQueueQuietly();
      state = UiState.data(await _assemble(teacherId, session));
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  Future<AttendanceSessionData> _assemble(
    String teacherId,
    Session session,
  ) async {
    final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
    var groupName = '';
    for (final g in groups) {
      if (g.id == session.groupId) {
        groupName = g.name;
        break;
      }
    }
    final studentsRepo = ref.read(studentsRepositoryProvider);
    final enrollments = await studentsRepo.listEnrollments(teacherId);
    final enrolledIds = enrollments
        .where((e) => e.groupId == session.groupId)
        .map((e) => e.studentId)
        .toSet();
    final students = (await studentsRepo.list(teacherId))
        .where((s) => enrolledIds.contains(s.id) && !s.paused)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final attendanceRepo = ref.read(attendanceRepositoryProvider);
    final records =
        await attendanceRepo.roster(teacherId, session.id);
    final recordByStudent = {for (final r in records) r.studentId: r};
    final queue = await attendanceRepo.pendingQueue();
    final queuedByStudent = <String, QueuedAttendanceItem>{};
    for (final item in queue) {
      if (item.sessionId == session.id) {
        queuedByStudent[item.studentId] = item;
      }
    }
    final rows = [
      for (final student in students)
        AttendanceStudentRow(
          student: student,
          value: queuedByStudent[student.id]?.value ??
              recordByStudent[student.id]?.value ??
              AttendanceValue.empty,
          leftAt: recordByStudent[student.id]?.leftAt,
          pending: queuedByStudent[student.id] != null &&
              !(queuedByStudent[student.id]?.failed ?? false),
          failed: queuedByStudent[student.id]?.failed ?? false,
        ),
    ];
    return AttendanceSessionData(
      session: session,
      groupName: groupName,
      rows: rows,
      pendingCount:
          queuedByStudent.values.where((i) => !i.failed).length,
    );
  }

  Future<void> _drainQueueQuietly() async {
    try {
      await ref.read(attendanceRepositoryProvider).syncNow();
    } catch (_) {
      // أفضل جهد فقط: بقاء المعلّقات لا يمنع فتح الشاشة، وتظهر
      // بشارتها وزر مزامنتها.
    }
  }

  AttendanceSessionData? get _data => switch (state) {
        UiData<AttendanceSessionData>(:final value) => value,
        _ => null,
      };

  AttendanceStudentRow? _rowOf(AttendanceSessionData data, String studentId) {
    for (final row in data.rows) {
      if (row.student.id == studentId) return row;
    }
    return null;
  }

  void _updateRow(
    String studentId,
    AttendanceStudentRow Function(AttendanceStudentRow) transform,
  ) {
    final data = _data;
    if (data == null) return;
    state = UiState.data(
      data.copyWith(
        rows: [
          for (final row in data.rows)
            if (row.student.id == studentId) transform(row) else row,
        ],
      ),
    );
  }

  /// حفظ قيمة طالب — تفاؤلي: تُعرَض فورًا، وتُحفَظ أونلاين أو تُعلَّق
  /// في الطابور عند فشل الشبكة. يعيد AppError عند فشل غير شبكي
  /// (تُسترد القيمة القديمة وقتها) وnull في بقية الحالات.
  Future<AppError?> _save(String studentId, AttendanceValue value) async {
    final data = _data;
    if (data == null) return AppError.unknown();
    final teacherId = await ref.read(currentTeacherIdProvider.future);
    final repo = ref.read(attendanceRepositoryProvider);
    final previous = _rowOf(data, studentId);
    if (previous == null) return AppError.unknown();
    _updateRow(
      studentId,
      (row) => row.copyWith(value: value, failed: false),
    );
    try {
      // قيمة معلّقة أقدم لنفس الطالب تُصرَّف قبل الحفظ المباشر
      // حتى يبقى ترتيب الكتابة هو ترتيب LWW.
      if (previous.pending) await _drainQueueQuietly();
      await repo.saveValue(teacherId, data.session.id, studentId, value);
      _updateRow(studentId, (row) => row.copyWith(pending: false));
      if (previous.pending) {
        // المعلّقة القديمة صُرّفت وحلّت الجديدة محلّها على الخادم.
        final current = _data;
        if (current != null && current.pendingCount > 0) {
          state = UiState.data(
            current.copyWith(pendingCount: current.pendingCount - 1),
          );
        }
      }
      return null;
    } on AppError catch (e) {
      if (e.kind == AppErrorKind.network || e.kind == AppErrorKind.timeout) {
        try {
          await repo.enqueue(teacherId, data.session.id, studentId, value);
          _updateRow(studentId, (row) => row.copyWith(pending: true));
          if (!previous.pending) {
            final current = _data;
            if (current != null) {
              state = UiState.data(
                current.copyWith(pendingCount: current.pendingCount + 1),
              );
            }
          }
          return null;
        } catch (_) {
          _updateRow(studentId, (row) => row.copyWith(value: previous.value));
          return AppError.unknown();
        }
      }
      _updateRow(studentId, (row) => row.copyWith(value: previous.value));
      return e;
    } catch (_) {
      _updateRow(studentId, (row) => row.copyWith(value: previous.value));
      return AppError.unknown();
    }
  }

  /// تعليم حالة — الضغط على الحالة نفسها ثانيةً يمسحها («بلا حالة»).
  Future<AppError?> setStatus(
    String studentId,
    AttendanceStatus status,
  ) async {
    final data = _data;
    final row = data == null ? null : _rowOf(data, studentId);
    if (row == null) return AppError.unknown();
    final current = row.value;
    final next = current.status == status
        ? AttendanceValue(
            status: null,
            homeworkDone: current.homeworkDone,
            starred: current.starred,
          )
        : current.copyWith(status: status);
    return _save(studentId, next);
  }

  Future<AppError?> toggleHomework(String studentId) async {
    final data = _data;
    final row = data == null ? null : _rowOf(data, studentId);
    if (row == null) return AppError.unknown();
    return _save(
      studentId,
      row.value.copyWith(homeworkDone: !row.value.homeworkDone),
    );
  }

  Future<AppError?> toggleStar(String studentId) async {
    final data = _data;
    final row = data == null ? null : _rowOf(data, studentId);
    if (row == null) return AppError.unknown();
    return _save(
      studentId,
      row.value.copyWith(starred: !row.value.starred),
    );
  }

  /// «الكل حاضر» — يعليم كل من بلا حالة فقط، واحدًا واحدًا.
  Future<AppError?> markAllPresent() async {
    final data = _data;
    if (data == null) return AppError.unknown();
    AppError? firstError;
    for (final row in data.rows) {
      if (row.value.status != null) continue;
      final error = await _save(
        row.student.id,
        row.value.copyWith(status: AttendanceStatus.present),
      );
      firstError ??= error;
    }
    return firstError;
  }

  /// تسجيل انصراف طالب (يحتاج اتصالًا — دلالة الويب) ثم إعادة تحميل.
  Future<AppError?> markLeft(String studentId) async {
    final data = _data;
    if (data == null) return AppError.unknown();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref
          .read(attendanceRepositoryProvider)
          .markLeft(teacherId, data.session.id, studentId);
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  /// مزامنة الطابور يدويًا (زر الشارة) ثم إعادة التحميل.
  Future<AppError?> syncNow() async {
    try {
      await ref.read(attendanceRepositoryProvider).syncNow();
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final attendanceSessionViewModelProvider = NotifierProvider.family<
    AttendanceSessionViewModel,
    UiState<AttendanceSessionData>,
    String>(
  AttendanceSessionViewModel.new,
);
