import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/groups/domain/models/group.dart';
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
/// بملخصاتها + علامات الحصة المختارة وملخصها (من summarize النقي).
class HomeworkData {
  const HomeworkData({
    required this.groups,
    required this.selectedGroupId,
    required this.sessions,
    required this.sessionSummaries,
    required this.selectedSessionId,
    required this.rows,
    required this.summary,
  });

  final List<Group> groups;
  final String? selectedGroupId;
  final List<Session> sessions;

  /// ملخص كل حصة في القائمة (لعرض نسبة التسليم في صف الحصة).
  final Map<String, HomeworkSummary> sessionSummaries;
  final String? selectedSessionId;
  final List<HomeworkMarkRow> rows;

  /// ملخص الحصة المختارة — من HomeworkRepository.summarize حصرًا.
  final HomeworkSummary? summary;

  List<HomeworkMarkRow> get submitted =>
      rows.where((r) => r.attended && r.mark.homeworkDone).toList();
  List<HomeworkMarkRow> get pending =>
      rows.where((r) => r.attended && !r.mark.homeworkDone).toList();
  List<HomeworkMarkRow> get others => rows.where((r) => !r.attended).toList();
}

/// فيوموديل متابعة الواجبات — اختيار مجموعة ← حصصها ← علامات حصة.
/// الكتابة أونلاين فقط في V1 (تعليم التسليم الأوفلاين مرشح V1.1).
class HomeworkViewModel extends Notifier<UiState<HomeworkData>> {
  String? _groupId;
  String? _sessionId;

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
            sessions: const [],
            sessionSummaries: const {},
            selectedSessionId: null,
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
    await load();
  }

  Future<void> selectSession(String sessionId) async {
    _sessionId = sessionId;
    await load();
  }

  Future<void> _loadGroup(String teacherId, List<Group> groups) async {
    final repo = ref.read(homeworkRepositoryProvider);
    final sessions = await repo.groupSessions(teacherId, _groupId!);
    // ملخص كل حصة من علاماتها — جلب جماعي واحد (v2.2:
    // marks(sessionIds)) بدل جلب كل حصة على حدة.
    final allMarks = await repo.marks(
      teacherId,
      [for (final s in sessions) s.id],
    );
    final bySession = <String, List<HomeworkMark>>{};
    for (final m in allMarks) {
      (bySession[m.sessionId] ??= []).add(m);
    }
    final summaries = <String, HomeworkSummary>{
      for (final s in sessions)
        s.id: repo.summarize(bySession[s.id] ?? const []),
    };
    if (sessions.isEmpty) {
      state = UiState.data(
        HomeworkData(
          groups: groups,
          selectedGroupId: _groupId,
          sessions: const [],
          sessionSummaries: const {},
          selectedSessionId: null,
          rows: const [],
          summary: null,
        ),
      );
      return;
    }
    _sessionId = _sessionId != null && sessions.any((s) => s.id == _sessionId)
        ? _sessionId
        : sessions.first.id;
    final marks = bySession[_sessionId!] ?? const [];
    final students = await ref.read(studentsRepositoryProvider).list(teacherId);
    final byId = {for (final s in students) s.id: s};
    state = UiState.data(
      HomeworkData(
        groups: groups,
        selectedGroupId: _groupId,
        sessions: sessions,
        sessionSummaries: summaries,
        selectedSessionId: _sessionId,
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
  Future<AppError?> toggleMark(HomeworkMarkRow row) async {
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
