import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// عروض الجدول الثلاثة (يومي/أسبوعي/شهري) — مرآة `SchedulePage.tsx`
/// في الويب: نفس الترويسات والشارات ونصوص الفراغ وإجراءات البطاقة.
/// الإجراءات تُمرَّر من الشاشة (توستات/تنقل) فتبقى العروض عرضية.

typedef SessionTap = void Function(Session session);
typedef SessionToggle = void Function(Session session);

/// ترويسة تنقّل: سابق/عنوان/تالي + زر رجوع اختياري أسفلها.
class ScheduleNavHeader extends StatelessWidget {
  const ScheduleNavHeader({
    required this.title,
    required this.prevTooltip,
    required this.nextTooltip,
    required this.onPrev,
    required this.onNext,
    this.backLabel,
    this.onBack,
    super.key,
  });

  final String title;
  final String prevTooltip;
  final String nextTooltip;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final String? backLabel;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: prevTooltip,
              onPressed: onPrev,
            ),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: nextTooltip,
              onPressed: onNext,
            ),
          ],
        ),
        if (backLabel != null && onBack != null)
          TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.today_outlined, size: 18),
            label: Text(backLabel!),
          ),
      ],
    );
  }
}

/// بطاقة حصة في الجدول — مرآة بطاقة الويب: اسم المجموعة + شارات
/// النوع/الحالة، نطاق الوقت + شارة المدة، القاعة/الملحوظة، وأزرار
/// الحضور والإلغاء/الاسترجاع السريع في اليومي/الشهري.
class ScheduleSessionCard extends StatelessWidget {
  const ScheduleSessionCard({
    required this.session,
    required this.groupName,
    required this.room,
    required this.onTap,
    this.showStatusBadge = false,
    this.onAttendance,
    this.onToggle,
    this.busy = false,
    super.key,
  });

  final Session session;
  final String groupName;
  final String? room;
  final VoidCallback onTap;

  /// اليومي/الشهري: شارة حالة (مجدولة/ملغاة) بدل شارة النوع وحدها.
  final bool showStatusBadge;
  final VoidCallback? onAttendance;
  final VoidCallback? onToggle;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final cancelled = session.status == SessionStatus.cancelled;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  groupName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cancelled ? colors.muted : null,
                    decoration:
                        cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Wrap(
                spacing: 6,
                children: [
                  if (session.kind == SessionKind.extra)
                    AppBadge(
                      label: l10n.schedule_kind_extra,
                      tone: AppBadgeTone.primary,
                    ),
                  if (session.kind == SessionKind.moved)
                    AppBadge(
                      label: l10n.schedule_kind_moved,
                      tone: AppBadgeTone.warn,
                    ),
                  if (cancelled)
                    AppBadge(
                      label: l10n.schedule_badge_cancelled,
                      tone: AppBadgeTone.bad,
                    )
                  else if (showStatusBadge)
                    AppBadge(
                      label: l10n.schedule_status_scheduled,
                      tone: AppBadgeTone.ok,
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.schedule_outlined, size: 16, color: colors.muted),
              const SizedBox(width: 6),
              Text(
                l10n.schedule_time_range(
                  formatTimeOfDay(session.startTime),
                  formatTimeOfDay(
                    endTimeOf(session.startTime, session.durationMinutes),
                  ),
                ),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: l10n
                    .schedule_duration_badge('${session.durationMinutes}'),
                tone: AppBadgeTone.neutral,
              ),
            ],
          ),
          if (room != null && room!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.meeting_room_outlined,
                    size: 16, color: colors.muted,),
                const SizedBox(width: 6),
                Text(room!, style: theme.textTheme.bodyMedium),
              ],
            ),
          ],
          if (session.note != null && session.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              session.note!,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: colors.muted),
            ),
          ],
          if (onAttendance != null || onToggle != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (onAttendance != null && !cancelled)
                  Expanded(
                    child: AppButton(
                      label: l10n.schedule_attendance_btn,
                      variant: AppButtonVariant.soft,
                      onPressed: busy ? null : onAttendance,
                    ),
                  ),
                if (onAttendance != null && !cancelled && onToggle != null)
                  const SizedBox(width: 8),
                if (onToggle != null)
                  Expanded(
                    child: AppButton(
                      label: cancelled
                          ? l10n.schedule_restore_btn
                          : l10n.schedule_cancel,
                      variant: cancelled
                          ? AppButtonVariant.soft
                          : AppButtonVariant.ghost,
                      loading: busy,
                      onPressed: busy ? null : onToggle,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Widget _holidayBadge(AppLocalizations l10n, Holiday holiday) {
  return AppBadge(
    label: holiday.name != null && holiday.name!.isNotEmpty
        ? l10n.schedule_holiday_badge_named(holiday.name!)
        : l10n.schedule_holiday_badge,
    tone: AppBadgeTone.warn,
  );
}

/// العرض الأسبوعي — 7 أقسام أيام (مرآة `WeekView`).
class ScheduleWeekView extends StatelessWidget {
  const ScheduleWeekView({
    required this.data,
    required this.onPrev,
    required this.onNext,
    required this.onBack,
    required this.onSessionTap,
    super.key,
  });

  final ScheduleData data;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final SessionTap onSessionTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final weekEnd = data.weekStart.add(const Duration(days: 6));
    final title =
        '${data.weekStart.day} ${monthName(l10n, data.weekStart.month)} – '
        '${weekEnd.day} ${monthName(l10n, weekEnd.month)} ${weekEnd.year}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScheduleNavHeader(
          title: title,
          prevTooltip: l10n.schedule_prev_week,
          nextTooltip: l10n.schedule_next_week,
          onPrev: onPrev,
          onNext: onNext,
          backLabel: data.isCurrentWeek ? null : l10n.schedule_back_to_this_week,
          onBack: data.isCurrentWeek ? null : onBack,
        ),
        const SizedBox(height: 8),
        for (final day in weekDatesOf(data.weekStart)) ...[
          Row(
            children: [
              Text(
                '${weekdayFullName(l10n, day.weekday % 7)} ${day.day} '
                '${monthName(l10n, day.month)}',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (day == data.today) ...[
                const SizedBox(width: 8),
                AppBadge(
                  label: l10n.schedule_today_badge,
                  tone: AppBadgeTone.primary,
                ),
              ],
              if (data.holidayOn(day) != null) ...[
                const SizedBox(width: 8),
                _holidayBadge(l10n, data.holidayOn(day)!),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (data.sessionsOn(day).isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                data.holidayOn(day) != null
                    ? l10n.schedule_day_holiday_empty
                    : l10n.schedule_day_free,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.muted),
              ),
            )
          else
            for (final session in data.sessionsOn(day)) ...[
              ScheduleSessionCard(
                session: session,
                groupName: data.groupName(session.groupId),
                room: data.groupRoom(session.groupId),
                onTap: () => onSessionTap(session),
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// العرض اليومي — شريط أسبوع + فاصل «الآن» + حالة فراغ مصممة
/// (مرآة `DayView`).
class ScheduleDayView extends StatelessWidget {
  const ScheduleDayView({
    required this.data,
    required this.now,
    required this.onPrev,
    required this.onNext,
    required this.onBack,
    required this.onSelectDay,
    required this.onSessionTap,
    required this.onAttendance,
    required this.onToggle,
    required this.onAddExtra,
    required this.busySessionId,
    super.key,
  });

  final ScheduleData data;
  final DateTime now;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final ValueChanged<DateTime> onSelectDay;
  final SessionTap onSessionTap;
  final SessionTap onAttendance;
  final SessionToggle onToggle;
  final VoidCallback onAddExtra;
  final String? busySessionId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final day = data.dayAnchor;
    final holiday = data.holidayOn(day);
    final sessions = data.sessionsOn(day);
    final isToday = day == data.today;
    final divider = isToday
        ? nowDividerIndex(sessions, now.hour * 60 + now.minute)
        : -2;

    Widget nowDivider() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.bad,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                l10n.schedule_now_label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.badText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: Divider(color: colors.bad, height: 1)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScheduleNavHeader(
          title: formatFullDate(l10n, day),
          prevTooltip: l10n.schedule_prev_day,
          nextTooltip: l10n.schedule_next_day,
          onPrev: onPrev,
          onNext: onNext,
          backLabel: isToday ? null : l10n.schedule_today_badge,
          onBack: isToday ? null : onBack,
        ),
        const SizedBox(height: 8),
        // شريط أيام الأسبوع.
        Row(
          children: [
            for (final stripDay in weekDatesOf(weekStartOf(day)))
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onSelectDay(stripDay),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: stripDay == day ? colors.primary : null,
                      borderRadius: BorderRadius.circular(12),
                      border: stripDay == data.today && stripDay != day
                          ? Border.all(color: colors.primary)
                          : null,
                    ),
                    child: Column(
                      children: [
                        Text(
                          weekdayName(l10n, stripDay.weekday % 7),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: stripDay == day
                                ? colors.onPrimary
                                : colors.muted,
                          ),
                        ),
                        Text(
                          '${stripDay.day}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color:
                                stripDay == day ? colors.onPrimary : null,
                          ),
                        ),
                        SizedBox(
                          height: 6,
                          child: data.holidayOn(stripDay) != null
                              ? Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: stripDay == day
                                        ? colors.onPrimary
                                        : colors.warn,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (holiday != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.warnSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.celebration_outlined,
                    size: 18, color: colors.warnText,),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    holiday.name != null && holiday.name!.isNotEmpty
                        ? l10n.schedule_holiday_line(holiday.name!)
                        : l10n.schedule_selected_holiday_note,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.warnText),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (sessions.isEmpty)
          EmptyState(
            icon: Icons.event_available_outlined,
            title: holiday != null
                ? l10n.schedule_day_holiday_empty
                : l10n.schedule_day_empty_title,
            hint: l10n.schedule_day_empty_hint,
            actionLabel: l10n.schedule_fab_extra_label,
            onAction: onAddExtra,
          )
        else ...[
          for (var i = 0; i < sessions.length; i++) ...[
            if (divider == i) nowDivider(),
            ScheduleSessionCard(
              session: sessions[i],
              groupName: data.groupName(sessions[i].groupId),
              room: data.groupRoom(sessions[i].groupId),
              showStatusBadge: true,
              busy: busySessionId == sessions[i].id,
              onTap: () => onSessionTap(sessions[i]),
              onAttendance: () => onAttendance(sessions[i]),
              onToggle: () => onToggle(sessions[i]),
            ),
            const SizedBox(height: 8),
          ],
          if (divider == -1) nowDivider(),
        ],
      ],
    );
  }
}

/// العرض الشهري — شبكة تقويم + يوم مختار + تبديل إجازة اليوم
/// (مرآة `MonthView`).
class ScheduleMonthView extends StatelessWidget {
  const ScheduleMonthView({
    required this.data,
    required this.onPrev,
    required this.onNext,
    required this.onBack,
    required this.onSelectDay,
    required this.onToggleHoliday,
    required this.onSessionTap,
    required this.onAttendance,
    required this.onToggle,
    required this.busySessionId,
    required this.holidayBusy,
    super.key,
  });

  final ScheduleData data;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final ValueChanged<DateTime> onSelectDay;

  /// إلغاء إجازة اليوم المختار أو إضافتها (يوم واحد).
  final VoidCallback onToggleHoliday;
  final SessionTap onSessionTap;
  final SessionTap onAttendance;
  final SessionToggle onToggle;
  final String? busySessionId;
  final bool holidayBusy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final grid = monthGridRange(data.monthCursor);
    final gridDays = datesBetween(grid.from, grid.to);
    final selected = data.selectedDay;
    final selectedHoliday = data.holidayOn(selected);
    final selectedSessions = data.sessionsOn(selected);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScheduleNavHeader(
          title:
              '${monthName(l10n, data.monthCursor.month)} ${data.monthCursor.year}',
          prevTooltip: l10n.schedule_prev_month,
          nextTooltip: l10n.schedule_next_month,
          onPrev: onPrev,
          onNext: onNext,
          backLabel: data.isCurrentMonth ? null : l10n.schedule_today_badge,
          onBack: data.isCurrentMonth ? null : onBack,
        ),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Row(
                children: [
                  for (var jsDay = 0; jsDay < 7; jsDay++)
                    Expanded(
                      child: Text(
                        weekdayName(l10n, jsDay),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: colors.muted),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (var row = 0; row < gridDays.length ~/ 7; row++)
                Row(
                  children: [
                    for (var col = 0; col < 7; col++)
                      Expanded(
                        child: _monthCell(
                          context,
                          gridDays[row * 7 + col],
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                formatFullDate(l10n, selected),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: holidayBusy ? null : onToggleHoliday,
              child: Text(
                selectedHoliday != null
                    ? l10n.schedule_cancel_holiday_btn
                    : l10n.schedule_add_holiday_btn,
              ),
            ),
          ],
        ),
        if (selectedHoliday != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.warnSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              selectedHoliday.name != null &&
                      selectedHoliday.name!.isNotEmpty
                  ? l10n.schedule_holiday_line(selectedHoliday.name!)
                  : l10n.schedule_selected_holiday_note,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: colors.warnText),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (selectedSessions.isEmpty)
          AppCard(
            child: Text(
              selectedHoliday != null
                  ? l10n.schedule_selected_holiday_empty
                  : l10n.schedule_selected_no_sessions,
              style:
                  theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
          )
        else
          for (final session in selectedSessions) ...[
            ScheduleSessionCard(
              session: session,
              groupName: data.groupName(session.groupId),
              room: data.groupRoom(session.groupId),
              showStatusBadge: true,
              busy: busySessionId == session.id,
              onTap: () => onSessionTap(session),
              onAttendance: () => onAttendance(session),
              onToggle: () => onToggle(session),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _monthCell(BuildContext context, DateTime day) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final inMonth = day.month == data.monthCursor.month;
    final holiday = data.holidayOn(day);
    final sessions = data.sessionsOn(day);
    final active =
        sessions.where((s) => s.status == SessionStatus.scheduled).length;
    final isSelected = day == data.selectedDay;
    final isToday = day == data.today;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onSelectDay(day),
      child: Container(
        height: 52,
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: isSelected ? colors.primary : null,
          borderRadius: BorderRadius.circular(10),
          border: isToday && !isSelected
              ? Border.all(color: colors.primary)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${day.day}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? colors.onPrimary
                    : inMonth
                        ? null
                        : colors.muted.withValues(alpha: 0.5),
              ),
            ),
            SizedBox(
              height: 14,
              child: holiday != null
                  ? Text(
                      l10n.schedule_holiday_badge,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color:
                            isSelected ? colors.onPrimary : colors.warnText,
                      ),
                    )
                  : sessions.isEmpty
                      ? null
                      : active == 0
                          ? Text(
                              l10n.schedule_badge_cancelled,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 10,
                                color: isSelected
                                    ? colors.onPrimary
                                    : colors.badText,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0;
                                    i < (active > 3 ? 3 : active);
                                    i++)
                                  Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colors.onPrimary
                                          : colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
