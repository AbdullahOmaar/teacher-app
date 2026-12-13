import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/homework/domain/homework_picker.dart';
import 'package:mister/features/homework/ui/homework_view_model.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';

/// متابعة الواجبات — View نحيفة على UiState<HomeworkData> مرآة
/// `HomeworkPage.tsx` في الويب: منتقي مجموعات ← حصص الماضي واليوم
/// (أحدث حصة فعلية أولًا) وقسم «الحصص القادمة» المطوي ← ملخص الحصة
/// المختارة وأقسام «سلّم / لم يسلّم بعد / خارج المتابعة»، والتعليم
/// مقفول للحصة القادمة (MR-D92) والملغاة.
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
    final today = homeworkToday(ref.read(nowProvider)());
    final groupName = data.groups
        .where((g) => g.id == data.selectedGroupId)
        .map((g) => g.name)
        .firstOrNull;
    return RefreshIndicator(
      onRefresh: vm.load,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
        children: [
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
          Text(
            l10n.homework_sessions_of(groupName ?? ''),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (!data.hasSessions)
            EmptyState(
              icon: Icons.event_busy_outlined,
              title: l10n.homework_no_sessions_title,
              hint: l10n.homework_no_sessions_hint,
            )
          else ...[
            if (data.shownPast.isNotEmpty)
              _sessionsCard(
                context,
                ref,
                data,
                data.shownPast,
                today,
                overflowLine: data.pastOverflows
                    ? l10n.homework_past_overflow('$homeworkPickerLimit')
                    : null,
              )
            else
              AppCard(
                child: Text(
                  l10n.homework_no_past_sessions,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (data.futureSessions.isNotEmpty) ...[
              const SizedBox(height: 8),
              _futureHeader(context, ref, data, today),
              if (data.futureShown(today))
                _sessionsCard(
                  context,
                  ref,
                  data,
                  data.shownFuture,
                  today,
                  overflowLine: data.futureOverflows
                      ? l10n.homework_future_overflow('$homeworkPickerLimit')
                      : null,
                ),
            ],
            if (data.selectedSession != null && data.summary != null) ...[
              const SizedBox(height: 16),
              _summaryCard(context, data, today, groupName),
              if (data.selectedCancelled) ...[
                const SizedBox(height: 12),
                _cancelledBanner(context),
              ],
              const SizedBox(height: 12),
              _marksSection(context, ref, data, today),
            ],
          ],
        ],
      ),
    );
  }

  /// ترويسة قسم «الحصص القادمة» المطوي: عنوان + عدّاد + شيفرون.
  Widget _futureHeader(
    BuildContext context,
    WidgetRef ref,
    HomeworkData data,
    DateTime today,
  ) {
    final l10n = AppLocalizations.of(context);
    final shown = data.futureShown(today);
    return InkWell(
      onTap: ref.read(homeworkViewModelProvider.notifier).toggleFuture,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Text(
              l10n.homework_future_title,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(width: 8),
            AppBadge(
              label: '${data.futureSessions.length}',
              tone: AppBadgeTone.primary,
            ),
            const Spacer(),
            Icon(
              shown ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: context.appColors.muted,
            ),
          ],
        ),
      ),
    );
  }

  /// كارت قسم حصص واحد: صفوف مفصولة بخطوط + سطر فيض اختياري.
  Widget _sessionsCard(
    BuildContext context,
    WidgetRef ref,
    HomeworkData data,
    List<Session> sessions,
    DateTime today, {
    required String? overflowLine,
  }) {
    final colors = context.appColors;
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: [
            for (var i = 0; i < sessions.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.border),
              _sessionRow(context, ref, data, sessions[i], today),
            ],
            if (overflowLine != null) ...[
              Divider(height: 1, color: colors.border),
              Padding(
                padding:
                    const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    overflowLine,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sessionRow(
    BuildContext context,
    WidgetRef ref,
    HomeworkData data,
    Session s,
    DateTime today,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final summary = data.sessionSummaries[s.id];
    final selected = s.id == data.selectedSessionId;
    final future = homeworkFutureLocked(s, today);
    final suffix = summary == null || summary.attended == 0
        ? l10n.homework_session_no_attendees_suffix
        : l10n.homework_session_submitted_suffix(
            '${summary.attended}',
            '${summary.submitted}',
          );
    return InkWell(
      onTap: () =>
          ref.read(homeworkViewModelProvider.notifier).selectSession(s.id),
      child: Container(
        color: selected ? colors.soft : colors.card,
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Text(
                  formatFullDate(l10n, s.sessionDate),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                if (future) ...[
                  const SizedBox(width: 8),
                  AppBadge(
                    label: l10n.homework_upcoming_badge,
                    tone: AppBadgeTone.primary,
                  ),
                ],
                if (s.kind == SessionKind.extra) ...[
                  const SizedBox(width: 8),
                  AppBadge(
                    label: l10n.homework_kind_extra,
                    tone: AppBadgeTone.primary,
                  ),
                ],
                if (s.kind == SessionKind.moved) ...[
                  const SizedBox(width: 8),
                  AppBadge(
                    label: l10n.homework_kind_moved,
                    tone: AppBadgeTone.primary,
                  ),
                ],
                if (s.status == SessionStatus.cancelled) ...[
                  const SizedBox(width: 8),
                  AppBadge(label: l10n.homework_kind_cancelled),
                ],
                const Spacer(),
                if (summary?.rate != null)
                  AppBadge(
                    label: l10n.homework_submitted_rate('${summary!.rate}'),
                    tone: summary.rate! >= 80
                        ? AppBadgeTone.ok
                        : AppBadgeTone.warn,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${l10n.homework_session_time(formatTimeOfDay(s.startTime))}$suffix',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  /// كارت ملخص الحصة المختارة: اسم المجموعة وبيانات الحصة وملحوظة
  /// القفل وبلاطات العدّادات وشريط النسبة وزر فتح الحضور.
  Widget _summaryCard(
    BuildContext context,
    HomeworkData data,
    DateTime today,
    String? groupName,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final selected = data.selectedSession!;
    final summary = data.summary!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            groupName ?? '',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.homework_session_meta(
              formatFullDate(l10n, selected.sessionDate),
              '${selected.durationMinutes}',
              formatTimeOfDay(selected.startTime),
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (data.selectedFutureLocked(today)) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: colors.warnSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.homework_future_lock_note,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: colors.warnText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              _tile(
                context,
                '${summary.submitted}',
                l10n.homework_submitted,
                colors.okSoft,
                colors.okText,
              ),
              const SizedBox(width: 8),
              _tile(
                context,
                '${summary.pending}',
                l10n.homework_not_submitted,
                colors.warnSoft,
                colors.warnText,
              ),
              const SizedBox(width: 8),
              _tile(
                context,
                '${summary.attended}',
                l10n.homework_attended_label,
                colors.soft,
                colors.muted,
              ),
            ],
          ),
          if (summary.attended > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (summary.rate ?? 0) / 100,
                      minHeight: 8,
                      backgroundColor: colors.soft,
                      color:
                          summary.rate == 100 ? colors.ok : colors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.homework_delivery_rate('${summary.rate ?? ''}'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: l10n.homework_open_attendance,
            icon: Icons.fact_check_outlined,
            variant: AppButtonVariant.soft,
            onPressed: () => context.push('/attendance/${selected.id}'),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    String value,
    String label,
    Color bg,
    Color fg,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                height: 1,
                color: fg,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cancelledBanner(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: colors.soft,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.block, size: 20, color: colors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.homework_cancelled_banner,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: colors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _marksSection(
    BuildContext context,
    WidgetRef ref,
    HomeworkData data,
    DateTime today,
  ) {
    final l10n = AppLocalizations.of(context);
    final summary = data.summary!;
    if (data.rows.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline,
        title: l10n.homework_no_students_title,
        hint: l10n.homework_no_students_hint,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.attended == 0) ...[
          EmptyState(
            icon: Icons.fact_check_outlined,
            title: l10n.homework_no_attendees_title,
            hint: l10n.homework_no_attendees_hint,
          ),
          const SizedBox(height: 8),
        ],
        if (data.submitted.isNotEmpty) ...[
          _sectionTitle(
            context,
            l10n.homework_submitted_section(data.submitted.length),
          ),
          for (final row in data.submitted)
            _markRow(context, ref, data, row, today),
          const SizedBox(height: 8),
        ],
        if (data.pending.isNotEmpty) ...[
          _sectionTitle(
            context,
            l10n.homework_pending_section(data.pending.length),
          ),
          for (final row in data.pending)
            _markRow(context, ref, data, row, today),
          const SizedBox(height: 8),
        ],
        if (data.others.isNotEmpty) ...[
          _sectionTitle(
            context,
            l10n.homework_others_section(data.others.length),
          ),
          Text(
            l10n.homework_others_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          for (final row in data.others)
            _markRow(context, ref, data, row, today),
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

  Widget _markRow(
    BuildContext context,
    WidgetRef ref,
    HomeworkData data,
    HomeworkMarkRow row,
    DateTime today,
  ) {
    final l10n = AppLocalizations.of(context);
    final done = row.mark.homeworkDone;
    // القفل كما الويب: ملغاة أو قادمة = تبديل معطّل (disabled:opacity-40).
    final locked = data.selectedCancelled || data.selectedFutureLocked(today);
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
            onSelected: locked ? null : (_) => _toggle(context, ref, row),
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
