import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_fab.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';
import 'package:mister/features/schedule/ui/extra_session_sheet.dart';
import 'package:mister/features/schedule/ui/holiday_sheet.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';
import 'package:mister/features/schedule/ui/schedule_views.dart';
import 'package:mister/features/schedule/ui/session_detail_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

/// الجدول والحصص — مبدّل يومي/أسبوعي/شهري (الافتراضي أسبوعي) + نقل/
/// إلغاء/استرجاع الحصص + إدارة الإجازات + حصة إضافية، مرآة
/// `SchedulePage.tsx` في الويب. القراءة والأوامر من الريبو فقط عبر
/// الفيوموديل (التوليد التلقائي عند التحميل في PR #375).
class ScheduleView extends ConsumerStatefulWidget {
  const ScheduleView({super.key});

  @override
  ConsumerState<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends ConsumerState<ScheduleView> {
  String? _busySessionId;
  bool _holidayBusy = false;
  bool _refreshing = false;

  ScheduleViewModel get _vm => ref.read(scheduleViewModelProvider.notifier);

  void _toastError(AppError error) {
    if (!mounted) return;
    showAppToast(
      context,
      localizeAppError(AppLocalizations.of(context), error),
    );
  }

  Future<void> _openDetail(ScheduleData data, Session session) async {
    final l10n = AppLocalizations.of(context);
    String? originLabel;
    if (session.kind == SessionKind.moved &&
        session.originSessionId != null) {
      try {
        final teacherId = await ref.read(currentTeacherIdProvider.future);
        final origin = await ref
            .read(scheduleRepositoryProvider)
            .sessionById(teacherId, session.originSessionId!);
        if (origin != null) {
          originLabel = '${formatFullDate(l10n, origin.sessionDate)} · '
              '${formatTimeOfDay(origin.startTime)}';
        }
      } catch (_) {
        // بلا أصل معروف تعرض الورقة الاحتياطي النصي كالويب.
      }
    }
    if (!mounted) return;
    final toast = await showSessionDetailSheet(
      context,
      session: session,
      groupName: data.groupName(session.groupId),
      room: data.groupRoom(session.groupId),
      originLabel: originLabel,
      isHoliday: data.holidayOn(session.sessionDate) != null,
      onOpenAttendance: () => context.push('/attendance/${session.id}'),
    );
    if (toast != null && mounted) showAppSuccessToast(context, toast);
  }

  Future<void> _toggleSession(Session session) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busySessionId = session.id);
    final cancelled = session.status == SessionStatus.cancelled;
    final error = await _vm.setSessionStatus(
      session.id,
      cancelled ? SessionStatus.scheduled : SessionStatus.cancelled,
    );
    if (!mounted) return;
    setState(() => _busySessionId = null);
    if (error != null) {
      _toastError(error);
    } else {
      showAppSuccessToast(
        context,
        cancelled
            ? l10n.schedule_session_restored_toast
            : l10n.schedule_session_cancelled_toast,
      );
    }
  }

  Future<void> _addExtra(ScheduleData data, {DateTime? initialDate}) async {
    final l10n = AppLocalizations.of(context);
    final onHoliday = await showExtraSessionSheet(
      context,
      holidayDates: {
        for (final h in data.holidays) dateOnly(h.holidayDate),
      },
      initialDate: initialDate,
    );
    if (onHoliday == null || !mounted) return;
    showAppSuccessToast(
      context,
      onHoliday
          ? l10n.schedule_extra_added_holiday
          : l10n.schedule_extra_added,
    );
  }

  Future<void> _addHoliday() async {
    final l10n = AppLocalizations.of(context);
    final count = await showHolidaySheet(context);
    if (count == null || !mounted) return;
    showAppSuccessToast(context, l10n.schedule_holiday_saved(count));
  }

  Future<void> _deleteHoliday(Holiday holiday) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _holidayBusy = true);
    final error = await _vm.deleteHoliday(holiday);
    if (!mounted) return;
    setState(() => _holidayBusy = false);
    if (error != null) {
      _toastError(error);
    } else {
      showAppSuccessToast(context, l10n.schedule_holiday_deleted_toast);
    }
  }

  Future<void> _toggleMonthHoliday(ScheduleData data) async {
    final l10n = AppLocalizations.of(context);
    final holiday = data.holidayOn(data.selectedDay);
    setState(() => _holidayBusy = true);
    final error = holiday != null
        ? await _vm.deleteHoliday(holiday)
        : await _vm.addHolidayDates([data.selectedDay], null);
    if (!mounted) return;
    setState(() => _holidayBusy = false);
    if (error != null) {
      _toastError(error);
    } else {
      showAppSuccessToast(
        context,
        holiday != null
            ? l10n.schedule_holiday_cancelled_toast
            : l10n.schedule_holiday_saved(1),
      );
    }
  }

  Future<void> _refresh() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _refreshing = true);
    showAppToast(context, l10n.schedule_refreshing_toast);
    final error = await _vm.refreshFromGroups();
    if (!mounted) return;
    setState(() => _refreshing = false);
    if (error != null) {
      _toastError(error);
    } else {
      showAppSuccessToast(context, l10n.schedule_refreshed_toast);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(scheduleViewModelProvider);
    return Scaffold(
      body: switch (state) {
        UiLoading<ScheduleData>() ||
        UiInitial<ScheduleData>() =>
          const LoadingState(),
        UiError<ScheduleData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: _vm.load,
            ),
          ),
        UiData<ScheduleData>(:final value) => _body(value),
      },
      floatingActionButton: switch (state) {
        UiData<ScheduleData>(:final value) => AppFab(
            label: l10n.schedule_fab_extra_label,
            icon: Icons.add,
            tooltip: l10n.schedule_fab_extra_aria,
            onPressed: () => _addExtra(value),
          ),
        _ => null,
      },
    );
  }

  Widget _segmented(ScheduleData data) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final labels = {
      ScheduleViewMode.day: l10n.schedule_view_day,
      ScheduleViewMode.week: l10n.schedule_view_week,
      ScheduleViewMode.month: l10n.schedule_view_month,
    };
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final mode in ScheduleViewMode.values)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _vm.setView(mode),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: data.view == mode ? colors.card : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    labels[mode]!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: data.view == mode
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: data.view == mode
                          ? colors.primaryDark
                          : colors.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body(ScheduleData data) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final upcoming = upcomingHolidays(data.holidays, data.today);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 88),
      children: [
        _segmented(data),
        const SizedBox(height: 12),
        if (data.groups.isEmpty)
          EmptyState(
            icon: Icons.groups_outlined,
            title: l10n.schedule_empty_title,
            hint: l10n.schedule_empty_hint,
            actionLabel: l10n.schedule_create_group,
            onAction: () => context.go('/groups'),
          )
        else ...[
          switch (data.view) {
            ScheduleViewMode.day => ScheduleDayView(
                data: data,
                now: ref.read(nowProvider)(),
                onPrev: _vm.prev,
                onNext: _vm.next,
                onBack: _vm.goToday,
                onSelectDay: _vm.selectDayAnchor,
                onSessionTap: (s) => _openDetail(data, s),
                onAttendance: (s) => context.push('/attendance/${s.id}'),
                onToggle: _toggleSession,
                onAddExtra: () => _addExtra(data, initialDate: data.dayAnchor),
                busySessionId: _busySessionId,
              ),
            ScheduleViewMode.week => ScheduleWeekView(
                data: data,
                onPrev: _vm.prev,
                onNext: _vm.next,
                onBack: _vm.goToday,
                onSessionTap: (s) => _openDetail(data, s),
              ),
            ScheduleViewMode.month => ScheduleMonthView(
                data: data,
                onPrev: _vm.prev,
                onNext: _vm.next,
                onBack: _vm.goToday,
                onSelectDay: _vm.selectMonthDay,
                onToggleHoliday: () => _toggleMonthHoliday(data),
                onSessionTap: (s) => _openDetail(data, s),
                onAttendance: (s) => context.push('/attendance/${s.id}'),
                onToggle: _toggleSession,
                busySessionId: _busySessionId,
                holidayBusy: _holidayBusy,
              ),
          },
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: _refreshing ? null : _refresh,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(l10n.schedule_refresh_btn),
            ),
          ),
          const Divider(),
          const SizedBox(height: 8),
          PageToolBar(title: l10n.schedule_holidays_title),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.schedule_add_holiday_btn,
            variant: AppButtonVariant.soft,
            full: true,
            icon: Icons.add,
            onPressed: _addHoliday,
          ),
          const SizedBox(height: 12),
          if (upcoming.isEmpty)
            AppCard(
              child: Text(
                l10n.schedule_no_holidays,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.muted),
              ),
            )
          else
            for (final holiday in upcoming) ...[
              AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatFullDate(l10n, holiday.holidayDate),
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.schedule_holiday_line(
                              holiday.name != null &&
                                      holiday.name!.isNotEmpty
                                  ? holiday.name!
                                  : l10n.schedule_holiday_default_name,
                            ),
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline, color: colors.bad),
                      tooltip: l10n.schedule_delete_btn,
                      onPressed:
                          _holidayBusy ? null : () => _deleteHoliday(holiday),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ],
    );
  }
}
