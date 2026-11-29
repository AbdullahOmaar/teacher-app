import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/homework/ui/homework_view_model.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';

/// متابعة الواجبات (F2-T2) — View نحيفة على UiState<HomeworkData>:
/// منتقي مجموعات ← حصصها بملخصات التسليم ← علامات الحصة المختارة
/// في أقسام «سلّم / لم يسلّم بعد / خارج المتابعة» كما في الويب.
class HomeworkView extends ConsumerWidget {
  const HomeworkView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeworkViewModelProvider);
    final vm = ref.read(homeworkViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).homework_page_title),
      ),
      body: switch (state) {
        UiLoading<HomeworkData>() ||
        UiInitial<HomeworkData>() =>
          const LoadingState(),
        UiError<HomeworkData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(AppLocalizations.of(context), error),
              onRetry: vm.load,
            ),
          ),
        UiData<HomeworkData>(:final value) => _body(context, ref, value),
      },
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, HomeworkData data) {
    final l10n = AppLocalizations.of(context);
    if (data.groups.isEmpty) {
      return EmptyState(
        icon: Icons.book_outlined,
        title: l10n.homework_no_groups_title,
        hint: l10n.homework_no_groups_hint,
      );
    }
    final vm = ref.read(homeworkViewModelProvider.notifier);
    return RefreshIndicator(
      onRefresh: vm.load,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
        children: [
          Text(
            l10n.homework_page_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          AppChipRow(
            children: [
              for (final g in data.groups)
                AppChip(
                  label: g.name,
                  selected: g.id == data.selectedGroupId,
                  onSelected: (_) => vm.selectGroup(g.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (data.sessions.isEmpty)
            EmptyState(
              icon: Icons.event_busy_outlined,
              title: l10n.homework_no_sessions_title,
              hint: l10n.homework_no_sessions_hint,
            )
          else ...[
            for (final s in data.sessions) ...[
              _sessionRow(context, ref, data, s),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            if (data.summary != null) _marksSection(context, ref, data),
          ],
        ],
      ),
    );
  }

  Widget _sessionRow(
    BuildContext context,
    WidgetRef ref,
    HomeworkData data,
    Session s,
  ) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final summary = data.sessionSummaries[s.id];
    final selected = s.id == data.selectedSessionId;
    final cancelled = s.status == SessionStatus.cancelled;
    final meta = l10n.homework_session_meta(
      DateFormat.yMMMMd(locale).format(s.sessionDate),
      '${s.durationMinutes}',
      formatTimeOfDay(s.startTime),
    );
    final suffix = summary == null || summary.attended == 0
        ? l10n.homework_session_no_attendees_suffix
        : l10n.homework_session_submitted_suffix(
            '${summary.attended}',
            '${summary.submitted}',
          );
    return AppCard(
      onTap: () =>
          ref.read(homeworkViewModelProvider.notifier).selectSession(s.id),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: selected ? FontWeight.w700 : null,
                      ),
                ),
                Text(
                  suffix.trim(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (cancelled)
            AppBadge(label: l10n.homework_kind_cancelled)
          else if (s.kind == SessionKind.extra)
            AppBadge(
              label: l10n.homework_kind_extra,
              tone: AppBadgeTone.primary,
            )
          else if (s.kind == SessionKind.moved)
            AppBadge(
              label: l10n.homework_kind_moved,
              tone: AppBadgeTone.primary,
            ),
          if (selected)
            Icon(
              Icons.check_circle,
              size: 20,
              color: context.appColors.primary,
            ),
        ],
      ),
    );
  }

  Widget _marksSection(BuildContext context, WidgetRef ref, HomeworkData data) {
    final l10n = AppLocalizations.of(context);
    final summary = data.summary!;
    if (data.rows.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline,
        title: l10n.homework_no_students_title,
        hint: l10n.homework_no_students_hint,
      );
    }
    if (summary.attended == 0) {
      return EmptyState(
        icon: Icons.fact_check_outlined,
        title: l10n.homework_no_attendees_title,
        hint: l10n.homework_no_attendees_hint,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${l10n.homework_attended_label}: ${summary.attended}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (summary.rate != null)
              AppBadge(
                label: l10n.homework_delivery_rate('${summary.rate}'),
                tone: AppBadgeTone.primary,
              ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionTitle(context, l10n.homework_submitted_section(data.submitted.length)),
        for (final row in data.submitted) _markRow(context, ref, row),
        const SizedBox(height: 8),
        _sectionTitle(context, l10n.homework_pending_section(data.pending.length)),
        for (final row in data.pending) _markRow(context, ref, row),
        if (data.others.isNotEmpty) ...[
          const SizedBox(height: 8),
          _sectionTitle(context, l10n.homework_others_section(data.others.length)),
          Text(
            l10n.homework_others_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          for (final row in data.others) _markRow(context, ref, row),
        ],
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 6),
      child: Text(title, style: Theme.of(context).textTheme.titleSmall),
    );
  }

  Widget _markRow(BuildContext context, WidgetRef ref, HomeworkMarkRow row) {
    final l10n = AppLocalizations.of(context);
    final done = row.mark.homeworkDone;
    return AppListRow(
      leading: AppAvatar(name: row.studentName),
      title: row.studentName,
      subtitle: row.studentCode,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!row.attended)
            AppBadge(
              label: row.mark.status == AttendanceStatus.absent
                  ? l10n.homework_absent_badge
                  : l10n.homework_no_attendance_status,
            ),
          const SizedBox(width: 8),
          AppChip(
            label: done ? l10n.homework_submitted : l10n.homework_not_submitted,
            selected: done,
            onSelected: (_) => _toggle(context, ref, row),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    HomeworkMarkRow row,
  ) async {
    final l10n = AppLocalizations.of(context);
    final error =
        await ref.read(homeworkViewModelProvider.notifier).toggleMark(row);
    if (!context.mounted) return;
    if (error != null) showAppToast(context, localizeAppError(l10n, error));
  }
}
