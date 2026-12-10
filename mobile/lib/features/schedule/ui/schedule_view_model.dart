import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';

/// نمط عرض الجدول — مبدّل الويب يومي/أسبوعي/شهري، الافتراضي أسبوعي.
enum ScheduleViewMode { day, week, month }

/// بيانات الجدول للنمط الحالي — حصص النطاق + إجازات + مجموعات.
class ScheduleData {
  const ScheduleData({
    required this.view,
    required this.today,
    required this.dayAnchor,
    required this.weekStart,
    required this.monthCursor,
    required this.selectedDay,
    required this.sessions,
    required this.holidays,
    required this.groups,
  });

  final ScheduleViewMode view;

  /// اليوم الحالي (من nowProvider — قابل للتثبيت في اللقطات).
  final DateTime today;

  /// يوم العرض اليومي.
  final DateTime dayAnchor;

  /// الأحد أول أسبوع العرض الأسبوعي.
  final DateTime weekStart;

  /// أول يوم في شهر العرض الشهري.
  final DateTime monthCursor;

  /// اليوم المختار في شبكة الشهر.
  final DateTime selectedDay;

  final List<Session> sessions;
  final List<Holiday> holidays;
  final List<Group> groups;

  List<Session> sessionsOn(DateTime day) {
    final target = dateOnly(day);
    final list = sessions
        .where((s) => dateOnly(s.sessionDate) == target)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return list;
  }

  Holiday? holidayOn(DateTime day) {
    final target = dateOnly(day);
    for (final h in holidays) {
      if (dateOnly(h.holidayDate) == target) return h;
    }
    return null;
  }

  Group? groupById(String groupId) {
    for (final g in groups) {
      if (g.id == groupId) return g;
    }
    return null;
  }

  String groupName(String groupId) => groupById(groupId)?.name ?? '';

  String? groupRoom(String groupId) => groupById(groupId)?.room;

  bool get isCurrentWeek => weekStart == weekStartOf(today);
  bool get isTodayAnchor => dayAnchor == today;
  bool get isCurrentMonth => monthCursor == monthStartOf(today);

  ScheduleData copyWith({DateTime? selectedDay}) => ScheduleData(
        view: view,
        today: today,
        dayAnchor: dayAnchor,
        weekStart: weekStart,
        monthCursor: monthCursor,
        selectedDay: selectedDay ?? this.selectedDay,
        sessions: sessions,
        holidays: holidays,
        groups: groups,
      );
}

/// فيوموديل الجدول — أنماط يوم/أسبوع/شهر كالويب؛ التوليد RPC خادمي
/// (0022) والعميل يعرض فقط (التوليد التلقائي عند التحميل في PR #375 —
/// نقطة الربط: `load` هنا + زر التحديث اليدوي القائم).
/// الأوامر (إلغاء/استرجاع/نقل/إجازات) على الريبو مباشرة وتعيد
/// AppError عند الفشل وnull عند النجاح، ثم إعادة تحميل كإبطال الويب.
class ScheduleViewModel extends Notifier<UiState<ScheduleData>> {
  ScheduleViewMode _view = ScheduleViewMode.week;
  DateTime? _dayAnchor;
  DateTime? _weekStart;
  DateTime? _monthCursor;
  DateTime? _selectedDay;

  DateTime get _today => dateOnly(ref.read(nowProvider)());

  @override
  UiState<ScheduleData> build() {
    final today = _today;
    _dayAnchor ??= today;
    _weekStart ??= weekStartOf(today);
    _monthCursor ??= monthStartOf(today);
    _selectedDay ??= today;
    Future.microtask(load);
    return const UiState.loading();
  }

  ({DateTime from, DateTime to}) get _range => switch (_view) {
        ScheduleViewMode.day => (from: _dayAnchor!, to: _dayAnchor!),
        ScheduleViewMode.week => (
            from: _weekStart!,
            to: _weekStart!.add(const Duration(days: 6)),
          ),
        ScheduleViewMode.month => monthGridRange(_monthCursor!),
      };

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final range = _range;
      final scheduleRepo = ref.read(scheduleRepositoryProvider);
      // قراءات متوازية كالويب (حصص/إجازات/مجموعات).
      final results = await Future.wait<Object>([
        scheduleRepo.sessionsInRange(teacherId, range.from, range.to),
        scheduleRepo.holidays(teacherId),
        ref.read(groupsRepositoryProvider).list(teacherId),
      ]);
      state = UiState.data(
        ScheduleData(
          view: _view,
          today: _today,
          dayAnchor: _dayAnchor!,
          weekStart: _weekStart!,
          monthCursor: _monthCursor!,
          selectedDay: _selectedDay!,
          sessions: results[0] as List<Session>,
          holidays: results[1] as List<Holiday>,
          groups: results[2] as List<Group>,
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  Future<void> setView(ScheduleViewMode view) async {
    if (_view == view) return;
    _view = view;
    await load();
  }

  /// السابق/التالي بحسب النمط (يوم/أسبوع/شهر).
  Future<void> prev() async {
    switch (_view) {
      case ScheduleViewMode.day:
        _dayAnchor = _dayAnchor!.subtract(const Duration(days: 1));
      case ScheduleViewMode.week:
        _weekStart = _weekStart!.subtract(const Duration(days: 7));
      case ScheduleViewMode.month:
        _monthCursor = addMonths(_monthCursor!, -1);
    }
    await load();
  }

  Future<void> next() async {
    switch (_view) {
      case ScheduleViewMode.day:
        _dayAnchor = _dayAnchor!.add(const Duration(days: 1));
      case ScheduleViewMode.week:
        _weekStart = _weekStart!.add(const Duration(days: 7));
      case ScheduleViewMode.month:
        _monthCursor = addMonths(_monthCursor!, 1);
    }
    await load();
  }

  /// رجوع لليوم/أسبوع اليوم/شهر اليوم بحسب النمط.
  Future<void> goToday() async {
    final today = _today;
    switch (_view) {
      case ScheduleViewMode.day:
        _dayAnchor = today;
      case ScheduleViewMode.week:
        _weekStart = weekStartOf(today);
      case ScheduleViewMode.month:
        _monthCursor = monthStartOf(today);
        _selectedDay = today;
    }
    await load();
  }

  /// اختيار يوم من شريط الأسبوع في العرض اليومي — ينقل المرساة.
  Future<void> selectDayAnchor(DateTime day) async {
    _dayAnchor = dateOnly(day);
    await load();
  }

  /// اختيار يوم في شبكة الشهر — بلا إعادة تحميل (حصص الشبكة محمّلة).
  void selectMonthDay(DateTime day) {
    _selectedDay = dateOnly(day);
    final current = state;
    if (current is UiData<ScheduleData>) {
      state = UiState.data(current.value.copyWith(selectedDay: _selectedDay));
    }
  }

  Future<AppError?> _command(
    Future<void> Function(String teacherId) action,
  ) async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await action(teacherId);
      await load();
      return null;
    } on AppError catch (e) {
      return e;
    } catch (_) {
      return AppError.unknown();
    }
  }

  /// تحديث الحصص من جداول المجموعات (RPC التوليد الخادمي) ثم إعادة تحميل.
  Future<AppError?> refreshFromGroups() => _command(
        (teacherId) => ref
            .read(scheduleRepositoryProvider)
            .generateTeacherSessions(teacherId),
      );

  /// إلغاء/استرجاع حصة.
  Future<AppError?> setSessionStatus(String sessionId, SessionStatus status) =>
      _command(
        (teacherId) => ref
            .read(scheduleRepositoryProvider)
            .setSessionStatus(teacherId, sessionId, status),
      );

  /// نقل حصة لموعد جديد («HH:MM»).
  Future<AppError?> moveSession(
    Session session,
    DateTime newDate,
    String newTime,
  ) =>
      _command(
        (teacherId) => ref
            .read(scheduleRepositoryProvider)
            .moveSession(teacherId, session, newDate, newTime),
      );

  /// إضافة إجازة يوم/نطاق.
  Future<AppError?> addHolidayDates(List<DateTime> dates, String? name) =>
      _command(
        (teacherId) => ref
            .read(scheduleRepositoryProvider)
            .addHolidayDates(teacherId, dates, name),
      );

  /// حذف إجازة يوم (يستعيد حصصه).
  Future<AppError?> deleteHoliday(Holiday holiday) => _command(
        (teacherId) =>
            ref.read(scheduleRepositoryProvider).deleteHoliday(teacherId, holiday),
      );
}

final scheduleViewModelProvider =
    NotifierProvider<ScheduleViewModel, UiState<ScheduleData>>(
  ScheduleViewModel.new,
);
