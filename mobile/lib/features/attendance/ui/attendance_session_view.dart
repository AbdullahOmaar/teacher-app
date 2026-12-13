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
import 'package:mister/features/attendance/domain/wa_messages.dart';
import 'package:mister/features/attendance/ui/attendance_cards.dart';
import 'package:mister/features/attendance/ui/attendance_session_view_model.dart';
import 'package:mister/features/attendance/ui/qr_scanner_sheet.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// شاشة حضور حصة واحدة (F1-T7) — تُفتح بمعرّف الحصة من الرئيسية
/// والجدول والإشعارات. التعليم فوري والحفظ عبر AttendanceRepository
/// (الـSSOT: أونلاين مباشرة أو طابور أوفلاين بشارة «قيد الانتظار»).
/// أدوات الحصة (مزامنة الويب 2026-12-10) بترتيب تدفق الويب عند
/// 375px: احتفال الاكتمال، بانر الملغاة، تنبيه الفواتير، روابط
/// الملازم، القائمة، بطاقة الواجب، بطاقة واتساب وصل/غادر، وشريط
/// الملخص (عدّادات + مسح QR + الكل حاضر).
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
    // مساعد بلا صلاحية حضور (0079): بطاقة صلاحية صريحة — الحجب
    // RLS حقيقي لا فراغ (مرآة الويب).
    if (error.arbKey == 'attendance_no_permission') {
      return const AttendanceNoPermissionCard();
    }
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

  AttendanceWaTexts _waTexts(AppLocalizations l10n) => (
        arrivalMessage: ({
          required guardian,
          required name,
          required place,
          required group,
          required date,
        }) =>
            l10n.attendance_arrival_wa_message(
          date,
          group,
          guardian,
          name,
          place,
        ),
        departureMessage: ({
          required guardian,
          required name,
          required place,
          required group,
          required date,
        }) =>
            l10n.attendance_departure_wa_message(
          date,
          group,
          guardian,
          name,
          place,
        ),
        arrivalPlace: l10n.attendance_arrival_place,
        departurePlace: l10n.attendance_departure_place,
        guardianFallback: l10n.attendance_guardian_fallback,
      );

  String _sessionDateStr(Session session) =>
      DateFormat('yyyy-MM-dd').format(session.sessionDate);

  List<WaSendRowData> _waRows(
    AppLocalizations l10n,
    AttendanceSessionData data,
  ) {
    final texts = _waTexts(l10n);
    final ctx = AttendanceWaContext(
      sessionDate: _sessionDateStr(data.session),
      groupName: data.groupName,
      centreName: data.brandName,
    );
    final rows = <WaSendRowData>[];
    for (final row in data.rows) {
      final status = row.value.status;
      final attended = status == AttendanceStatus.present ||
          status == AttendanceStatus.late ||
          status == AttendanceStatus.makeup;
      if (!attended && row.leftAt == null) continue;
      final contact = data.contacts[row.student.id];
      final guardian = resolveGuardianForStudent(
        row.student,
        contact,
        guardianFallback: texts.guardianFallback,
      );
      rows.add(
        WaSendRowData(
          studentName: row.student.name,
          guardianName: guardian.name,
          arrivalUrl: attended
              ? arrivalWaUrl(row.student, contact, ctx, texts)
              : null,
          departureUrl: row.leftAt != null
              ? departureWaUrl(row.student, contact, ctx, texts)
              : null,
          arrivalText: attended
              ? arrivalMessageText(row.student, contact, ctx, texts)
              : null,
          departureText: row.leftAt != null
              ? departureMessageText(row.student, contact, ctx, texts)
              : null,
        ),
      );
    }
    return rows;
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
    final waRows = _waRows(l10n, data);

    Future<void> guard(Future<AppError?> action) async {
      final error = await action;
      if (error != null && context.mounted) {
        showAppToast(context, localizeAppError(l10n, error));
      }
    }

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 32),
      children: [
        if (data.celebrationVisible && data.showMascot) ...[
          AttendanceCelebrationBanner(onDismiss: vm.dismissCelebration),
          const SizedBox(height: 12),
        ],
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
              color: colors.soft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(Icons.block_outlined, size: 20, color: colors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.attendance_cancelled_banner,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (showInvoicesNotice(data)) ...[
          const SizedBox(height: 12),
          AttendanceInvoicesNotice(onDismiss: vm.dismissInvoicesNotice),
        ],
        if (hasSafeGroupLinks(data.groupLinks)) ...[
          const SizedBox(height: 12),
          AttendanceGroupLinksCard(links: data.groupLinks),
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
                  onPressed: () => guard(vm.syncNow()),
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
          for (final row in data.rows) ...[
            _StudentRow(
              row: row,
              readOnly: data.isCancelled,
              flash: data.flashStudentId == row.student.id,
              absenceWaUrl: row.value.status == AttendanceStatus.absent
                  ? absenceWaUrl(
                      row.student,
                      data.contacts[row.student.id],
                      guardianFallback: l10n.attendance_guardian_fallback,
                      message: ({
                        required guardian,
                        required name,
                        required date,
                      }) =>
                          l10n.attendance_absence_wa_message(
                        date,
                        guardian,
                        name,
                      ),
                      sessionDate: _sessionDateStr(session),
                    )
                  : null,
              onStatus: (status) => guard(vm.setStatus(row.student.id, status)),
              onToggleStar: () => guard(vm.toggleStar(row.student.id)),
              onToggleLeft: () async {
                final (error, wasLeft) = await vm.toggleLeft(row.student.id);
                if (!context.mounted) return;
                if (error == null) {
                  showAppToast(
                    context,
                    wasLeft
                        ? l10n.attendance_left_cleared
                        : l10n.attendance_left_marked,
                  );
                } else {
                  showAppToast(
                    context,
                    error.kind == AppErrorKind.network ||
                            error.kind == AppErrorKind.timeout
                        ? l10n.attendance_left_needs_online
                        : l10n.attendance_left_error,
                  );
                }
              },
            ),
            const SizedBox(height: 12),
          ],
          AttendanceHomeworkCard(
            data: data,
            onToggleHomework: (studentId) =>
                guard(vm.toggleHomework(studentId)),
            // الويب يمرّر group/session في الرابط — مسار فلاتر الحالي
            // بلا باراميترات (فجوة مسماة في جسم الـPR).
            onOrganized: () => context.push('/homework'),
          ),
          if (waRows.isNotEmpty) ...[
            const SizedBox(height: 12),
            AttendanceWaSendCard(rows: waRows),
          ],
          const SizedBox(height: 12),
          AttendanceSummaryBar(
            data: data,
            onScanOpen: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => QrScannerSheet(
                    sessionId: sessionId,
                    sessionLabel: l10n.attendance_scanner_session_label(
                      DateFormat.yMMMMd(locale).format(session.sessionDate),
                      data.groupName,
                      formatTimeOfDay(session.startTime),
                    ),
                    onScan: vm.handleScan,
                  ),
                ),
              );
            },
            onMarkAllPresent: () => guard(vm.markAllPresent()),
          ),
        ],
      ],
    );
  }
}

/// صف طالب واحد: الاسم + شارات (واجب/انصراف/فشل) + عنقود
/// الانصراف/النجمة + رقائق الحالة الأربع + إبلاغ غياب واتساب.
/// التعليم يعطّل في الحصة الملغاة (قراءة فقط). التراجع عن الانصراف
/// بتأكيد خطوتين (3A-911 — مرآة الويب).
class _StudentRow extends StatefulWidget {
  const _StudentRow({
    required this.row,
    required this.readOnly,
    required this.flash,
    required this.absenceWaUrl,
    required this.onStatus,
    required this.onToggleStar,
    required this.onToggleLeft,
  });

  final AttendanceStudentRow row;
  final bool readOnly;

  /// آخر مسح ناجح — الصف مميّز بصريًا (flashId في الويب).
  final bool flash;

  /// رابط إبلاغ الغياب — null عند غياب رقم ولي الأمر.
  final String? absenceWaUrl;
  final ValueChanged<AttendanceStatus> onStatus;
  final VoidCallback onToggleStar;
  final VoidCallback onToggleLeft;

  @override
  State<_StudentRow> createState() => _StudentRowState();
}

class _StudentRowState extends State<_StudentRow> {
  /// تسليح تأكيد مسح الانصراف مربوط بقيمة الانصراف نفسها: أي تغيّر
  /// فيها يُبطل التسليح اشتقاقًا وقت الرسم (مرآة الويب).
  DateTime? _armedLeftAt;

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
    final row = widget.row;
    final value = row.value;
    final attended = value.status == AttendanceStatus.present ||
        value.status == AttendanceStatus.late ||
        value.status == AttendanceStatus.makeup;
    final confirmClear = row.leftAt != null && _armedLeftAt == row.leftAt;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: widget.flash ? colors.okSoft : colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.flash ? colors.ok : colors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.student.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (value.homeworkDone ||
                        row.failed ||
                        row.pending ||
                        row.leftAt != null)
                      Wrap(
                        spacing: 10,
                        children: [
                          if (value.homeworkDone)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check,
                                  size: 14,
                                  color: colors.okText,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  l10n.attendance_homework_done,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.okText,
                                  ),
                                ),
                              ],
                            ),
                          if (row.leftAt != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.logout_outlined,
                                  size: 14,
                                  color: colors.accent,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  l10n.attendance_left_at(
                                    formatTimeOfDay(
                                      '${row.leftAt!.hour.toString().padLeft(2, '0')}:'
                                      '${row.leftAt!.minute.toString().padLeft(2, '0')}:00',
                                    ),
                                  ),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.accent,
                                  ),
                                ),
                              ],
                            ),
                          if (row.pending)
                            Text(
                              l10n.attendance_row_pending,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: colors.muted,
                              ),
                            ),
                          if (row.failed)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.warning_amber_outlined,
                                  size: 14,
                                  color: colors.badText,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  l10n.attendance_row_failed,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.badText,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              // عنقود الحافة: الانصراف/التراجع ثم النجمة (مرآة الويب).
              if (attended && row.leftAt != null)
                confirmClear
                    ? TextButton(
                        onPressed: widget.readOnly
                            ? null
                            : () {
                                setState(() => _armedLeftAt = null);
                                widget.onToggleLeft();
                              },
                        child: Text(
                          l10n.attendance_undo_confirm,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: colors.badText,
                          ),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.undo_outlined, size: 20),
                        color: colors.accent,
                        tooltip: l10n.attendance_undo,
                        onPressed: widget.readOnly
                            ? null
                            : () => setState(() => _armedLeftAt = row.leftAt),
                      )
              else if (attended)
                IconButton(
                  icon: const Icon(Icons.logout_outlined, size: 20),
                  color: colors.muted,
                  tooltip: l10n.attendance_mark_left,
                  onPressed: widget.readOnly ? null : widget.onToggleLeft,
                ),
              IconButton(
                icon: Icon(
                  value.starred ? Icons.star : Icons.star_border,
                  color: value.starred ? colors.accent : colors.muted,
                ),
                tooltip: value.starred
                    ? l10n.attendance_star_unmark_title
                    : l10n.attendance_star_mark,
                onPressed: widget.readOnly ? null : widget.onToggleStar,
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
                  onSelected: widget.readOnly
                      ? (_) {}
                      : (_) => widget.onStatus(status),
                ),
            ],
          ),
          if (value.status == AttendanceStatus.absent) ...[
            const SizedBox(height: 8),
            if (widget.absenceWaUrl != null)
              AppButton(
                label: l10n.attendance_notify_absence,
                variant: AppButtonVariant.soft,
                icon: Icons.chat_bubble_outline,
                onPressed: () => launchUrl(
                  Uri.parse(widget.absenceWaUrl!),
                  mode: LaunchMode.externalApplication,
                ),
              )
            else
              Text(
                l10n.attendance_no_guardian_phone,
                style: TextStyle(fontSize: 13.5, color: colors.muted),
              ),
          ],
        ],
      ),
    );
  }
}
