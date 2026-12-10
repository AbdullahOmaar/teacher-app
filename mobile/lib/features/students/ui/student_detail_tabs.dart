import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/ui/student_detail_tabs_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

// تبويبا الحضور والدرجات والملاحظات في ملف الطالب (المرجع §3.4) —
// مرآة StudentAttendanceTab/StudentGradesTab في الويب، والملاحظات
// حالة «قريبًا» كما هي في الويب نفسه (هيكل لوحدتها القادمة).

String _statusLabel(AppLocalizations l10n, AttendanceStatus status) =>
    switch (status) {
      AttendanceStatus.present => l10n.attendance_status_present,
      AttendanceStatus.absent => l10n.attendance_status_absent,
      AttendanceStatus.late => l10n.attendance_status_late,
      AttendanceStatus.makeup => l10n.attendance_status_makeup,
    };

AppBadgeTone _statusTone(AttendanceStatus status) => switch (status) {
      AttendanceStatus.present => AppBadgeTone.ok,
      AttendanceStatus.absent => AppBadgeTone.bad,
      AttendanceStatus.late => AppBadgeTone.warn,
      AttendanceStatus.makeup => AppBadgeTone.primary,
    };

class StudentAttendanceTab extends ConsumerWidget {
  const StudentAttendanceTab({
    required this.studentId,
    required this.enrollments,
    required this.groups,
    super.key,
  });

  final String studentId;
  final List<Enrollment> enrollments;
  final List<Group> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final provider = studentAttendanceTabProvider(studentId);
    final state = ref.watch(provider);
    return switch (state) {
      UiLoading<StudentAttendanceData>() ||
      UiInitial<StudentAttendanceData>() =>
        const LoadingState(),
      UiError<StudentAttendanceData>(:final error) => ErrorState(
          message: localizeAppError(l10n, error),
          onRetry: ref.read(provider.notifier).load,
        ),
      UiData<StudentAttendanceData>(:final value) => _body(
          context,
          l10n,
          colors,
          value,
        ),
    };
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    StudentAttendanceData data,
  ) {
    final stats = data.stats;
    final rate = stats.rate;
    final packages = prepaidPackages(
      enrollments: enrollments,
      groups: groups,
      records: data.records,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.attendance_commitment_rate,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    rate == null ? '—' : '${rate.round()}%',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: rate == null
                          ? colors.text
                          : rate >= 80
                              ? colors.okText
                              : colors.warnText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                stats.marked > 0
                    ? l10n.attendance_attended_of_marked(
                        '${stats.attended}',
                        '${stats.marked}',
                      )
                    : l10n.attendance_no_sessions_yet,
                style: TextStyle(fontSize: 13.5, color: colors.muted),
              ),
              if (stats.marked > 0) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (rate ?? 0) / 100,
                    minHeight: 8,
                    backgroundColor: colors.soft,
                    valueColor: AlwaysStoppedAnimation(
                      (rate ?? 0) >= 80 ? colors.ok : colors.warn,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        for (final pkg in packages) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.attendance_package_title(pkg.groupName),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      l10n.attendance_package_left('${pkg.left}'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: pkg.left <= 1 ? colors.badText : colors.okText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.attendance_package_used(
                    '${pkg.total}',
                    '${pkg.used}',
                  ),
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          l10n.attendance_history_title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (data.records.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.event_available_outlined,
              title: l10n.attendance_no_history_title,
              hint: l10n.attendance_no_history_hint,
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < data.records.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: colors.border),
                  _recordRow(context, l10n, colors, data.records[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _recordRow(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    StudentAttendanceRecord record,
  ) {
    final date = DateTime.tryParse(record.sessionDate);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.groupName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${date == null ? record.sessionDate : formatFullDate(l10n, date)} · ${formatTimeOfDay(record.startTime)}',
                      style: TextStyle(fontSize: 13.5, color: colors.muted),
                    ),
                  ],
                ),
              ),
              if (record.starred) ...[
                Icon(Icons.star, size: 20, color: colors.accent),
                const SizedBox(width: 6),
              ],
              if (record.status != null)
                AppBadge(
                  label: _statusLabel(l10n, record.status!),
                  tone: _statusTone(record.status!),
                )
              else
                AppBadge(label: l10n.attendance_no_status),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.attendance_homework_label,
                style: TextStyle(fontSize: 13.5, color: colors.muted),
              ),
              if (record.homeworkDone) ...[
                Icon(Icons.check, size: 16, color: colors.okText),
                Text(
                  l10n.attendance_homework_done,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colors.okText,
                  ),
                ),
              ] else
                Text(
                  l10n.attendance_not_submitted,
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
                ),
              if (record.starred)
                Text(
                  l10n.attendance_starred_in_session,
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class StudentGradesTab extends ConsumerWidget {
  const StudentGradesTab({required this.studentId, super.key});

  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final provider = studentGradesTabProvider(studentId);
    final state = ref.watch(provider);
    return switch (state) {
      UiLoading<List<StudentScoreItem>>() ||
      UiInitial<List<StudentScoreItem>>() =>
        const LoadingState(),
      UiError<List<StudentScoreItem>>(:final error) => ErrorState(
          message: localizeAppError(l10n, error),
          onRetry: ref.read(provider.notifier).load,
        ),
      UiData<List<StudentScoreItem>>(:final value) => value.isEmpty
          ? AppCard(
              child: EmptyState(
                icon: Icons.note_alt_outlined,
                title: l10n.grades_tab_empty_title,
                hint: l10n.grades_tab_empty_hint,
              ),
            )
          : _body(context, l10n, colors, value),
    };
  }

  AppBadgeTone _tone(StudentScoreItem row) {
    final passPct = row.maxScore > 0 ? row.passScore / row.maxScore * 100 : 0.0;
    if (row.pct >= passPct) return AppBadgeTone.ok;
    if (row.pct < 50) return AppBadgeTone.bad;
    return AppBadgeTone.warn;
  }

  Color _barColor(AppColors colors, StudentScoreItem row) =>
      switch (_tone(row)) {
        AppBadgeTone.ok => colors.ok,
        AppBadgeTone.bad => colors.bad,
        _ => colors.warn,
      };

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    List<StudentScoreItem> rows,
  ) {
    final average = studentScoresAverage(rows);
    final chronological = studentScoresChronological(rows);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.grades_tab_average_title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    average == null ? '—' : '$average%',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: average == null
                          ? colors.text
                          : average >= 50
                              ? colors.okText
                              : colors.badText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l10n.grades_tab_average_line(rows.length),
                style: TextStyle(fontSize: 13.5, color: colors.muted),
              ),
            ],
          ),
        ),
        if (rows.length >= 2) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.grades_tab_progress_title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < chronological.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          chronological[i].title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: (chronological[i].pct.clamp(0, 100)) / 100,
                            minHeight: 10,
                            backgroundColor: colors.soft,
                            valueColor: AlwaysStoppedAnimation(
                              _barColor(colors, chronological[i]),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${chronological[i].pct}%',
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          l10n.grades_tab_grades_heading,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) Divider(height: 1, color: colors.border),
                _scoreRow(context, l10n, colors, rows[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _scoreRow(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    StudentScoreItem row,
  ) {
    final date = DateTime.tryParse(row.assessDate);
    final typeLabel = row.type == AssessmentType.homework
        ? l10n.grades_type_homework
        : l10n.grades_type_exam;
    return InkWell(
      onTap: () => context.push('/grades/${row.assessmentId}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$typeLabel · ${row.groupName} · '
                    '${date == null ? row.assessDate : formatFullDate(l10n, date)}'
                    '${row.source == ScoreSource.onlineExam ? ' · ${l10n.grades_tab_online_badge}' : ''}',
                    style: TextStyle(fontSize: 13.5, color: colors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              l10n.grades_tab_score_of(
                fmtScore(row.maxScore),
                fmtScore(row.score),
              ),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            AppBadge(label: '${row.pct}%', tone: _tone(row)),
          ],
        ),
      ),
    );
  }
}

/// تبويب الملاحظات — «قريبًا» مصممة كما في الويب نفسه
/// (`detailComingSoonTitle` + `detailUpcomingNotes`).
class StudentNotesTab extends StatelessWidget {
  const StudentNotesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return EmptyState(
      icon: Icons.construction_outlined,
      title: l10n.students_detail_coming_soon_title,
      hint: l10n.students_detail_upcoming_notes,
    );
  }
}
