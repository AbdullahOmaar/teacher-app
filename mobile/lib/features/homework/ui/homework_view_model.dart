import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/homework/domain/homework_picker.dart';
import 'package:mister/features/homework/domain/models/homework.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// صف علامة واجب مع اسم الطالب وكوده (الربط من قائمة الطلاب —
/// العلامة نفسها بلا اسم في العقد كما في الويب).
class HomeworkMarkRow {
  const HomeworkMarkRow({
    required this.mark,
    required this.studentName,
    required this.studentCode,
  });

  final HomeworkMark mark;
  final String studentName;
  final String studentCode;

  bool get attended =>
      mark.status == AttendanceStatus.present ||
      mark.status == AttendanceStatus.late ||
      mark.status == AttendanceStatus.makeup;
}

/// بيانات شاشة متابعة الواجبات: مجموعات + حصص المجموعة المختارة
/// مقسّمة ماضيًا/قادمة كما الويب (W1-2) بملخصات المعروض منها +
/// علامات الحصة المختارة وملخصها (من summarize النقي).
class HomeworkData {
  const HomeworkData({
    required this.groups,
    required this.selectedGroupId,
    required this.pastSessions,
    required this.futureSessions,
    required this.sessionSummaries,
    required this.selectedSessionId,
    required this.futureOpen,
    required this.rows,
    required this.summary,
  });

  final List<Group> groups;
  final String? selectedGroupId;

  /// الماضي واليوم — الأحدث أولًا (ترتيب الـ API التنازلي كما هو).
  final List<Session> pastSessions;

  /// القادمة — أقرب حصة أولًا، وتُعرض في قسم مطوي منفصل.
  final List<Session> futureSessions;

  /// ملخص كل حصة معروضة (شارة نسبة التسليم في صف الحصة).
  final Map<String, HomeworkSummary> sessionSummaries;
  final String? selectedSessionId;

  /// قسم «الحصص القادمة» مفتوح يدويًا — ويظهر مفتوحًا باشتقاق لو
  /// الحصة المختارة نفسها قادمة (futureShown في الويب).
  final bool futureOpen;
  final List<HomeworkMarkRow> rows;

  /// ملخص الحصة المختارة — من HomeworkRepository.summarize حصرًا.
  final HomeworkSummary? summary;

  List<Session> get shownPast => homeworkShownSessions(pastSessions);
  List<Session> get shownFuture => homeworkShownSessions(futureSessions);
  bool get pastOverflows => homeworkSectionOverflows(pastSessions);
  bool get futureOverflows => homeworkSectionOverflows(futureSessions);
  bool get hasSessions => pastSessions.isNotEmpty || futureSessions.isNotEmpty;

  Session? get selectedSession {
    for (final s in [...pastSessions, ...futureSessions]) {
      if (s.id == selectedSessionId) return s;
    }
    return null;
  }

  bool get selectedCancelled =>
      selectedSession?.status == SessionStatus.cancelled;

  /// MR-D92: الحصة المختارة قادمة — التعليم مقفول لحد يومها.
  bool selectedFutureLocked(DateTime today) {
    final selected = selectedSession;
    return selected != null && homeworkFutureLocked(selected, today);
  }

  /// قسم القادمة ظاهر: مفتوح يدويًا أو الحصة المختارة قادمة.
  bool futureShown(DateTime today) =>
      futureOpen || selectedFutureLocked(today);

  List<HomeworkMarkRow> get submitted =>
      rows.where((r) => r.attended && r.mark.homeworkDone).toList();
  List<HomeworkMarkRow> get pending =>
      rows.where((r) => r.attended && !r.mark.homeworkDone).toList();
  List<HomeworkMarkRow> get others => rows.where((r) => !r.attended).toList();
}

/// فيوموديل متابعة الواجبات — اختيار مجموعة ← حصصها مقسّمة
/// ماضيًا/قادمة ← علامات حصة. الافتراضي آخر حصة فاتت/النهاردة
/// وإلا أقرب قادمة (مرآة HomeworkPage في الويب).
/// الكتابة أونلاين فقط في V1 (تعليم التسليم الأوفلاين مرشح V1.1).
class HomeworkViewModel extends Notifier<UiState<HomeworkData>> {
  String? _groupId;
  String? _sessionId;
  bool _futureOpen = false;

  @override
  UiState<HomeworkData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      final active = groups.where((g) => g.archivedAt == null).toList();
      if (active.isEmpty) {
        state = UiState.data(
          HomeworkData(
            groups: active,
            selectedGroupId: null,
            pastSessions: const [],
            futureSessions: const [],
            sessionSummaries: const {},
            selectedSessionId: null,
            futureOpen: _futureOpen,
            rows: const [],
            summary: null,
          ),
        );
        return;
      }
      _groupId = _groupId != null && active.any((g) => g.id == _groupId)
          ? _groupId
          : active.first.id;
      await _loadGroup(teacherId, active);
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  Future<void> selectGroup(String groupId) async {
    _groupId = groupId;
    _sessionId = null;
    _futureOpen = false;
    await load();
  }

  Future<void> selectSession(String sessionId) async {
    _sessionId = sessionId;
    await load();
  }

  /// طي/فتح قسم «الحصص القادمة» — حالة عرض محلية بلا إعادة جلب.
  void toggleFuture() {
    _futureOpen = !_futureOpen;
    final current = state;
    if (current is UiData<HomeworkData>) {
      final d = current.value;
      state = UiState.data(
        HomeworkData(
          groups: d.groups,
          selectedGroupId: d.selectedGroupId,
          pastSessions: d.pastSessions,
          futureSessions: d.futureSessions,
          sessionSummaries: d.sessionSummaries,
          selectedSessionId: d.selectedSessionId,
          futureOpen: _futureOpen,
          rows: d.rows,
          summary: d.summary,
        ),
      );
    }
  }

  Future<void> _loadGroup(String teacherId, List<Group> groups) async {
    final repo = ref.read(homeworkRepositoryProvider);
    final today = homeworkToday(ref.read(nowProvider)());
    final sessions = await repo.groupSessions(teacherId, _groupId!);
    final past = homeworkPastSessions(sessions, today);
    final future = homeworkFutureSessions(sessions, today);
    if (sessions.isEmpty) {
      state = UiState.data(
        HomeworkData(
          groups: groups,
          selectedGroupId: _groupId,
          pastSessions: const [],
          futureSessions: const [],
          sessionSummaries: const {},
          selectedSessionId: null,
          futureOpen: _futureOpen,
          rows: const [],
          summary: null,
        ),
      );
      return;
    }
    // الافتراضي كما الويب: آخر حصة فاتت/النهاردة وإلا أقرب قادمة —
    // لا أول القائمة التنازلية (أبعد قادمة عمليًا).
    _sessionId = _sessionId != null && sessions.any((s) => s.id == _sessionId)
        ? _sessionId
        : homeworkDefaultSessionId(sessions, today);
    // ملخصات المعروض في القسمين + الحصة المختارة دائمًا — جلب جماعي
    // واحد (marksSessionIds في الويب) بدل علامات كل الحصص.
    final shownIds = <String>[
      for (final s in homeworkShownSessions(past)) s.id,
      for (final s in homeworkShownSessions(future)) s.id,
    ];
    if (_sessionId != null && !shownIds.contains(_sessionId)) {
      shownIds.add(_sessionId!);
    }
    final allMarks = await repo.marks(teacherId, shownIds);
    final bySession = <String, List<HomeworkMark>>{};
    for (final m in allMarks) {
      (bySession[m.sessionId] ??= []).add(m);
    }
    final summaries = <String, HomeworkSummary>{
      for (final id in shownIds) id: repo.summarize(bySession[id] ?? const []),
    };
    final marks = bySession[_sessionId!] ?? const [];
    final students = await ref.read(studentsRepositoryProvider).list(teacherId);
    final byId = {for (final s in students) s.id: s};
    state = UiState.data(
      HomeworkData(
        groups: groups,
        selectedGroupId: _groupId,
        pastSessions: past,
        futureSessions: future,
        sessionSummaries: summaries,
        selectedSessionId: _sessionId,
        futureOpen: _futureOpen,
        rows: [
          for (final m in marks)
            HomeworkMarkRow(
              mark: m,
              studentName: byId[m.studentId]?.name ?? '—',
              studentCode: byId[m.studentId]?.publicCode ?? '',
            ),
        ],
        summary: repo.summarize(marks),
      ),
    );
  }

  /// تبديل علامة تسليم طالب — يعيد AppError عند الفشل وnull عند النجاح.
  /// حارس القفل كما الويب: ملغاة أو قادمة = لا كتابة أصلًا.
  Future<AppError?> toggleMark(HomeworkMarkRow row) async {
    final current = state;
    if (current is UiData<HomeworkData>) {
      final today = homeworkToday(ref.read(nowProvider)());
      if (current.value.selectedCancelled ||
          current.value.selectedFutureLocked(today)) {
        return null;
      }
    }
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(homeworkRepositoryProvider).saveMark(
            teacherId,
            HomeworkMarkInput(
              sessionId: row.mark.sessionId,
              studentId: row.mark.studentId,
              homeworkDone: !row.mark.homeworkDone,
            ),
          );
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }
}

final homeworkViewModelProvider =
    NotifierProvider<HomeworkViewModel, UiState<HomeworkData>>(
  HomeworkViewModel.new,
);
