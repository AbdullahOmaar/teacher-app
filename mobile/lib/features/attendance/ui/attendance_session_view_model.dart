import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/celebration.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/attendance/domain/qr_attendance.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// نتيجة معالجة كود ممسوح/مكتوب — مرآة `ScanOutcome` في الويب.
sealed class ScanOutcome {
  const ScanOutcome();
}

class ScanMarked extends ScanOutcome {
  const ScanMarked(this.studentName);
  final String studentName;
}

class ScanAlready extends ScanOutcome {
  const ScanAlready(this.studentName);
  final String studentName;
}

class ScanUnknown extends ScanOutcome {
  const ScanUnknown(this.code);
  final String code;
}

class ScanCancelled extends ScanOutcome {
  const ScanCancelled();
}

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
    this.groupLinks = const [],
    this.billingType,
    this.contacts = const {},
    this.monthHasInvoices = false,
    this.brandName,
    this.showMascot = true,
    this.flashStudentId,
    this.celebrationVisible = false,
    this.invoicesNoticeDismissed = false,
  });

  final Session session;
  final String groupName;
  final List<AttendanceStudentRow> rows;

  /// عدد تغييرات هذه الحصة المعلّقة في الطابور (بلا الفاشلة نهائيًا).
  final int pendingCount;

  /// روابط ملازم المجموعة (groups.links) — تُصفّى آمنة في العرض.
  final List<String> groupLinks;

  /// نوع فوترة المجموعة — تنبيه الفواتير لفوترة الحضور فقط (الويب).
  final BillingType? billingType;

  /// جهات اتصال أولياء الأمور المرتبطة بمعرّف الطالب.
  final Map<String, GuardianContact> contacts;

  /// صدرت فواتير شهر الحصة لمجموعتها (تنبيه §3.2).
  final bool monthHasInvoices;

  /// اسم السنتر من الهوية البيضاء — يدخل نصوص واتساب وصل/غادر.
  final String? brandName;

  /// مفتاح «إظهار دُفّي» — يحكم شريط الاحتفال كله (الويب).
  final bool showMascot;

  /// آخر طالب سُجّل بالمسح — صفّه يومض في القائمة (الويب: flashId).
  final String? flashStudentId;

  /// شريط احتفال الاكتمال ظاهر الآن (آلة celebration النقية).
  final bool celebrationVisible;

  /// تنبيه الفواتير أُغلق لهذه المجموعة+الشهر في جلسة الشاشة
  /// (الويب: sessionStorage بمفتاح المجموعة+الشهر).
  final bool invoicesNoticeDismissed;

  bool get isCancelled => session.status == SessionStatus.cancelled;

  int get unmarkedCount => rows.where((r) => r.value.status == null).length;

  int get doneCount => rows.length - unmarkedCount;

  bool get isComplete => rows.isNotEmpty && unmarkedCount == 0;

  int countOf(AttendanceStatus status) =>
      rows.where((r) => r.value.status == status).length;

  bool get anyNotPresent =>
      rows.any((r) => r.value.status != AttendanceStatus.present);

  AttendanceSessionData copyWith({
    List<AttendanceStudentRow>? rows,
    int? pendingCount,
    String? flashStudentId,
    bool clearFlash = false,
    bool? celebrationVisible,
    bool? invoicesNoticeDismissed,
  }) {
    return AttendanceSessionData(
      session: session,
      groupName: groupName,
      rows: rows ?? this.rows,
      pendingCount: pendingCount ?? this.pendingCount,
      groupLinks: groupLinks,
      billingType: billingType,
      contacts: contacts,
      monthHasInvoices: monthHasInvoices,
      brandName: brandName,
      showMascot: showMascot,
      flashStudentId:
          clearFlash ? null : (flashStudentId ?? this.flashStudentId),
      celebrationVisible: celebrationVisible ?? this.celebrationVisible,
      invoicesNoticeDismissed:
          invoicesNoticeDismissed ?? this.invoicesNoticeDismissed,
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

  /// آلة احتفال الاكتمال (انتقال فقط + مرة لكل حصة — الويب).
  CelebrationTracker _celebration = CelebrationTracker.initial;

  Future<void> load() async {
    state = const UiState.loading();
    try {
      // بوابة صلاحية المساعد (0079 — مرآة الويب): مساعد بلا صلاحية
      // حضور لا يرى شيئًا بالتصميم (RLS) — بطاقة صلاحية صريحة بدل
      // حالة فراغ مضللة. فشل قراءة العضوية لا يفتح البوابة صامتًا:
      // ينتشر كخطأ مصمم بإعادة محاولة.
      final membership = await ref.read(currentMembershipProvider.future);
      if (membership != null &&
          membership.role == MemberRole.assistant &&
          !membership.permissions.canTakeAttendance) {
        state = const UiState.error(
          AppError(
            kind: AppErrorKind.unknown,
            arbKey: 'attendance_no_permission',
          ),
        );
        return;
      }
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
    Group? group;
    for (final g in groups) {
      if (g.id == session.groupId) {
        group = g;
        break;
      }
    }
    final groupName = group?.name ?? '';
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
    // أدوات الحصة الجانبية (جهات اتصال/فواتير الشهر/هوية) استعلامات
    // مستقلة في الويب — فشل أيٍّ منها لا يحجب القائمة: تسقط لقيم
    // آمنة (بلا جهات مرتبطة/بلا تنبيه/بلا اسم سنتر) كما تسقط
    // استعلاماتها في الويب دون كسر الصفحة.
    var contacts = const <String, GuardianContact>{};
    var monthHasInvoices = false;
    String? brandName;
    var showMascot = true;
    try {
      contacts = await attendanceRepo.guardianContacts(
        teacherId,
        [for (final s in students) s.id],
      );
    } catch (_) {
      // سقوط لحقول الطالب في حلّ ولي الأمر.
    }
    try {
      monthHasInvoices = await attendanceRepo.monthHasInvoices(
        teacherId,
        session.groupId,
        session.sessionDate,
      );
    } catch (_) {
      // بلا تنبيه فواتير عند تعذر القراءة.
    }
    try {
      final settings =
          await ref.read(settingsRepositoryProvider).get(teacherId);
      final brand = settings.brandName?.trim();
      brandName = (brand == null || brand.isEmpty) ? null : brand;
      showMascot = settings.showMascot;
    } catch (_) {
      // هوية افتراضية: بلا اسم سنتر ودُفّي ظاهر.
    }
    final data = AttendanceSessionData(
      session: session,
      groupName: groupName,
      rows: rows,
      pendingCount:
          queuedByStudent.values.where((i) => !i.failed).length,
      groupLinks: group?.links ?? const [],
      billingType: group?.billingType,
      contacts: contacts,
      monthHasInvoices: monthHasInvoices,
      brandName: brandName,
      showMascot: showMascot,
    );
    // ملاحظة الاكتمال الأولى عند الفتح تُسجَّل ولا تُطلق الاحتفال
    // (حصة تُفتح مكتملة أصلًا لا تحتفل — قاعدة الويب).
    _celebration = _celebration.observe(
      session.id,
      session.status == SessionStatus.cancelled ? null : data.isComplete,
    );
    return data.copyWith(
      celebrationVisible: _celebration.visibleSessionId == session.id,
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
    final next = data.copyWith(
      rows: [
        for (final row in data.rows)
          if (row.student.id == studentId) transform(row) else row,
      ],
    );
    // ملاحظة اكتمال بعد كل تعليم — الانتقال وحده يُطلق الاحتفال.
    _celebration = _celebration.observe(
      next.session.id,
      next.isCancelled ? null : next.isComplete,
    );
    state = UiState.data(
      next.copyWith(
        celebrationVisible:
            _celebration.visibleSessionId == next.session.id,
      ),
    );
  }

  /// إخفاء شريط الاحتفال — الحصة تبقى محتفَلًا بها فلا يعود.
  void dismissCelebration() {
    _celebration = _celebration.dismiss();
    final data = _data;
    if (data != null) {
      state = UiState.data(data.copyWith(celebrationVisible: false));
    }
  }

  /// إغلاق تنبيه فواتير الشهر لجلسة الشاشة (مفتاح مجموعة+شهر).
  void dismissInvoicesNotice() {
    final data = _data;
    if (data != null) {
      state = UiState.data(data.copyWith(invoicesNoticeDismissed: true));
    }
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

  /// تبديل الانصراف (مرآة toggleLeft في الويب): ضبط أول مرة أو
  /// تراجع عنه — التأكيد بخطوتين في العرض قبل التراجع (3A-911).
  /// يعيد (خطأ، هل كان تراجعًا) لرسالة التوست الصحيحة.
  Future<(AppError?, bool)> toggleLeft(String studentId) async {
    final data = _data;
    final row = data == null ? null : _rowOf(data, studentId);
    if (data == null || row == null) return (AppError.unknown(), false);
    final isLeft = row.leftAt != null;
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(attendanceRepositoryProvider);
      if (isLeft) {
        await repo.clearLeft(teacherId, data.session.id, studentId);
      } else {
        await repo.markLeft(teacherId, data.session.id, studentId);
      }
      await load();
      return (null, isLeft);
    } on AppError catch (e) {
      return (e, isLeft);
    } catch (_) {
      return (AppError.unknown(), isLeft);
    }
  }

  /// معالجة كود ممسوح/مكتوب (مرآة handleScan في الويب): المطابقة
  /// ضد قائمة الحصة الحالية فقط، والتسجيل بنفس مسار الحفظ الحالي
  /// حرفيًا. كود غير معروف/طالب خارج الحصة: لا تسجيل.
  Future<ScanOutcome> handleScan(String raw) async {
    final data = _data;
    if (data == null) {
      return ScanUnknown(QrAttendance.normalizeScannedCode(raw) ?? raw.trim());
    }
    final student = QrAttendance.findStudentByCode(
      [for (final r in data.rows) r.student],
      raw,
    );
    if (student == null) {
      return ScanUnknown(QrAttendance.normalizeScannedCode(raw) ?? raw.trim());
    }
    if (data.isCancelled) return const ScanCancelled();
    final row = _rowOf(data, student.id);
    if (row?.value.status == AttendanceStatus.present) {
      return ScanAlready(student.name);
    }
    await _save(
      student.id,
      (row?.value ?? AttendanceValue.empty)
          .copyWith(status: AttendanceStatus.present),
    );
    final current = _data;
    if (current != null) {
      state = UiState.data(current.copyWith(flashStudentId: student.id));
    }
    return ScanMarked(student.name);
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
