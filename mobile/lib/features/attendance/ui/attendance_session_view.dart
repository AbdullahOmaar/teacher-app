import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/attendance/ui/attendance_session_view_model.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة حضور حصة واحدة (F1-T7) — تُفتح بمعرّف الحصة من الرئيسية
/// والجدول والإشعارات. التعليم فوري والحفظ عبر AttendanceRepository
/// (الـSSOT: أونلاين مباشرة أو طابور أوفلاين بشارة «قيد الانتظار»).
class AttendanceSessionView extends ConsumerWidget {
  const AttendanceSessionView({required this.sessionId, super.key});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = attendanceSessionViewModelProvider(sessionId);
    final state = ref.watch(provider);
    final vm = ref.read(provider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.attendance_title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/schedule');
            }
          },
        ),
      ),
      body: switch (state) {
        UiLoading<AttendanceSessionData>() ||
        UiInitial<AttendanceSessionData>() =>
          const LoadingState(),
        UiError<AttendanceSessionData>(:final error) =>
          _errorBody(context, error, vm),
        UiData<AttendanceSessionData>(:final value) =>
          _body(context, ref, value),
      },
    );
  }

  Widget _errorBody(
    BuildContext context,
    AppError error,
    AttendanceSessionViewModel vm,
  ) {
    final l10n = AppLocalizations.of(context);
    // حصة غير موجودة (رابط عميق قديم/خاطئ): حالة مصممة بلا إعادة
    // محاولة — ليست خطأ تحميل.
    if (error.arbKey == 'attendance_param_session_missing') {
      return Center(
        child: EmptyState(
          icon: Icons.event_busy_outlined,
          title: l10n.attendance_session_not_found_title,
          hint: l10n.attendance_param_session_missing,
        ),
      );
    }
    return Center(
      child: ErrorState(
        message: localizeAppError(l10n, error),
        onRetry: vm.load,
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AttendanceSessionData data,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(
      attendanceSessionViewModelProvider(sessionId).notifier,
    );
    final locale = Localizations.localeOf(context).toString();
    final session = data.session;

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 32),
      children: [
        Text(
          data.groupName,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          '${DateFormat.yMMMMEEEEd(locale).format(session.sessionDate)} · '
          '${l10n.attendance_session_meta('${session.durationMinutes}', formatTimeOfDay(session.startTime))}',
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: colors.muted),
        ),
        if (session.kind == SessionKind.extra)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 4),
            child: Text(
              l10n.attendance_kind_extra,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colors.muted),
            ),
          ),
        if (data.isCancelled) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: colors.badSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              l10n.attendance_cancelled_banner,
              style: TextStyle(color: colors.badText),
            ),
          ),
        ],
        if (data.pendingCount > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.attendance_sync_pending(data.pendingCount),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final error = await vm.syncNow();
                    if (error != null && context.mounted) {
                      showAppToast(
                        context,
                        localizeAppError(l10n, error),
                      );
                    }
                  },
                  child: Text(l10n.attendance_sync_now),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (data.rows.isEmpty)
          EmptyState(
            icon: Icons.group_outlined,
            title: l10n.attendance_no_students_title,
            hint: l10n.attendance_no_students_hint,
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  data.unmarkedCount == 0
                      ? l10n.attendance_all_marked
                      : l10n.attendance_remaining_no_status(
                          data.unmarkedCount,
                        ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              if (!data.isCancelled && data.unmarkedCount > 0)
                AppButton(
                  label: l10n.attendance_mark_all_present,
                  variant: AppButtonVariant.soft,
                  onPressed: () async {
                    final error = await vm.markAllPresent();
                    if (error != null && context.mounted) {
                      showAppToast(
                        context,
                        localizeAppError(l10n, error),
                      );
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final row in data.rows) ...[
            _StudentRow(
              row: row,
              readOnly: data.isCancelled,
              onStatus: (status) async {
                final error = await vm.setStatus(row.student.id, status);
                if (error != null && context.mounted) {
                  showAppToast(context, localizeAppError(l10n, error));
                }
              },
              onToggleHomework: () async {
                final error = await vm.toggleHomework(row.student.id);
                if (error != null && context.mounted) {
                  showAppToast(context, localizeAppError(l10n, error));
                }
              },
              onToggleStar: () async {
                final error = await vm.toggleStar(row.student.id);
                if (error != null && context.mounted) {
                  showAppToast(context, localizeAppError(l10n, error));
                }
              },
              onMarkLeft: () async {
                final error = await vm.markLeft(row.student.id);
                if (error == null || !context.mounted) return;
                showAppToast(
                  context,
                  error.kind == AppErrorKind.network ||
                          error.kind == AppErrorKind.timeout
                      ? l10n.attendance_left_needs_online
                      : l10n.attendance_left_error,
                );
              },
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

/// صف طالب واحد: الاسم + رقائق الحالة الأربع + الواجب والتمييز
/// والانصراف. التعليم يعطّل في الحصة الملغاة (قراءة فقط).
class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.row,
    required this.readOnly,
    required this.onStatus,
    required this.onToggleHomework,
    required this.onToggleStar,
    required this.onMarkLeft,
  });

  final AttendanceStudentRow row;
  final bool readOnly;
  final ValueChanged<AttendanceStatus> onStatus;
  final VoidCallback onToggleHomework;
  final VoidCallback onToggleStar;
  final VoidCallback onMarkLeft;

  String _statusLabel(AppLocalizations l10n, AttendanceStatus status) {
    return switch (status) {
      AttendanceStatus.present => l10n.attendance_status_present,
      AttendanceStatus.absent => l10n.attendance_status_absent,
      AttendanceStatus.late => l10n.attendance_status_late,
      AttendanceStatus.makeup => l10n.attendance_status_makeup,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final value = row.value;
    final attended = value.status == AttendanceStatus.present ||
        value.status == AttendanceStatus.late ||
        value.status == AttendanceStatus.makeup;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.student.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (row.pending)
                Text(
                  l10n.attendance_row_pending,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: colors.muted),
                ),
              if (row.failed)
                Text(
                  l10n.attendance_row_failed,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: colors.badText),
                ),
              IconButton(
                icon: Icon(
                  value.starred ? Icons.star : Icons.star_border,
                  color: value.starred ? colors.accent : colors.muted,
                ),
                tooltip: l10n.attendance_star_mark,
                onPressed: readOnly ? null : onToggleStar,
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppChipRow(
            children: [
              for (final status in AttendanceStatus.values)
                AppChip(
                  label: _statusLabel(l10n, status),
                  selected: value.status == status,
                  onSelected: readOnly
                      ? (_) {}
                      : (_) => onStatus(status),
                ),
              AppChip(
                label: l10n.attendance_homework_done,
                selected: value.homeworkDone,
                onSelected: readOnly ? (_) {} : (_) => onToggleHomework(),
              ),
            ],
          ),
          if (row.leftAt != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.attendance_left_at(
                formatTimeOfDay(
                  '${row.leftAt!.hour.toString().padLeft(2, '0')}:'
                  '${row.leftAt!.minute.toString().padLeft(2, '0')}:00',
                ),
              ),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colors.muted),
            ),
          ] else if (attended && !readOnly) ...[
            const SizedBox(height: 4),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onMarkLeft,
                child: Text(l10n.attendance_mark_left),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
