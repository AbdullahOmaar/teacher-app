import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/mascot_image.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/attendance/domain/wa_messages.dart';
import 'package:mister/features/attendance/ui/attendance_session_view_model.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// بطاقات أدوات الحضور داخل الحصة — مرآة أقسام الويب
/// (`sections/HomeworkCard.tsx` + `WaSendCard.tsx` + `SummaryBar.tsx`
/// + بطاقة روابط الملازم وتنبيه الفواتير وشريط الاحتفال وبطاقة
/// الصلاحية في `AttendancePage.tsx`) عند 375px وبنفس ترتيب التدفق.

BoxDecoration _cardDecoration(BuildContext context) {
  final colors = context.appColors;
  return BoxDecoration(
    color: colors.card,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: colors.border),
  );
}

/// شريط احتفال إكمال الحضور (P-7): دُفّي بوضعية الحضور + سطر
/// «الحضور اتاخد كله…» + إغلاق. مفتاح إظهار دُفّي يحكمه في الفيوموديل.
class AttendanceCelebrationBanner extends StatelessWidget {
  const AttendanceCelebrationBanner({required this.onDismiss, super.key});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: colors.okSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.ok.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const MascotImage(pose: MascotPose.attendance, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.mascot_attendance_done,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.okText,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            color: colors.okText,
            tooltip: l10n.common_close,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// تنبيه «تم إصدار فواتير هذا الشهر» — شريط تحذير قابل للإغلاق،
/// لفوترة الحضور فقط (بوابة الويب حرفيًا في العرض).
class AttendanceInvoicesNotice extends StatelessWidget {
  const AttendanceInvoicesNotice({required this.onDismiss, super.key});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.warn.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_outlined, size: 16, color: colors.warnText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.attendance_invoices_notice,
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            color: colors.warnText,
            tooltip: l10n.attendance_invoices_notice_close_aria,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// بطاقة روابط الملازم والواجبات — الآمنة فقط (http/https) كما الويب.
class AttendanceGroupLinksCard extends StatelessWidget {
  const AttendanceGroupLinksCard({required this.links, super.key});

  final List<String> links;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final safe = [
      for (final l in links)
        if (safeExternalUrl(l) != null) (raw: l, href: safeExternalUrl(l)!),
    ];
    if (safe.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.attendance_group_links_title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final link in safe)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 6),
              child: InkWell(
                onTap: () => launchUrl(
                  Uri.parse(link.href),
                  mode: LaunchMode.externalApplication,
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    link.raw,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: context.appColors.accent,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// بطاقة تسليم الواجب — رقائق بأسماء الطلاب + رابط المتابعة المنظمة
/// (مرآة HomeworkCard في الويب).
class AttendanceHomeworkCard extends StatelessWidget {
  const AttendanceHomeworkCard({
    required this.data,
    required this.onToggleHomework,
    required this.onOrganized,
    super.key,
  });

  final AttendanceSessionData data;
  final ValueChanged<String> onToggleHomework;
  final VoidCallback onOrganized;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.attendance_homework_section_title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onOrganized,
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: Text(l10n.attendance_homework_organized),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final row in data.rows)
                AppChip(
                  label: row.student.name,
                  selected: row.value.homeworkDone,
                  onSelected: data.isCancelled
                      ? (_) {}
                      : (_) => onToggleHomework(row.student.id),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.attendance_homework_hint,
            style: TextStyle(fontSize: 13.5, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

/// صف إرسال واتساب واحد — يُبنى في العرض من القائمة وجهات الاتصال
/// (مرآة WaSendRow في الويب).
class WaSendRowData {
  const WaSendRowData({
    required this.studentName,
    required this.guardianName,
    this.arrivalUrl,
    this.departureUrl,
    this.arrivalText,
    this.departureText,
  });

  final String studentName;
  final String guardianName;
  final String? arrivalUrl;
  final String? departureUrl;
  final String? arrivalText;
  final String? departureText;
}

/// قائمة إرسال واتساب وصل/غادر — روابط wa.me فردية بنص موحّد،
/// إرسال يدوي بالكامل + «نسخ كل الرسائل» (مرآة WaSendCard).
class AttendanceWaSendCard extends StatelessWidget {
  const AttendanceWaSendCard({required this.rows, super.key});

  final List<WaSendRowData> rows;

  Future<void> _copyAll(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final lines = <String>[];
    for (final r in rows) {
      if (r.arrivalText != null) {
        lines.add('${r.guardianName} (${r.studentName}): ${r.arrivalText}');
      }
      if (r.departureText != null) {
        lines.add('${r.guardianName} (${r.studentName}): ${r.departureText}');
      }
    }
    if (lines.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: lines.join('\n')));
      if (context.mounted) {
        showAppToast(context, l10n.attendance_copied_messages(lines.length));
      }
    } catch (_) {
      if (context.mounted) {
        showAppToast(context, l10n.attendance_copy_failed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 20,
                    color: colors.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.attendance_wa_title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => _copyAll(context),
                icon: const Icon(Icons.copy_outlined, size: 16),
                label: Text(l10n.attendance_copy_all_messages),
              ),
            ],
          ),
          Text(
            l10n.attendance_wa_hint,
            style: TextStyle(fontSize: 13.5, color: colors.muted),
          ),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(color: colors.border, height: 1),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(0, 10, 0, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i].studentName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          l10n.attendance_guardian_label(rows[i].guardianName),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: colors.muted),
                        ),
                        if (rows[i].arrivalUrl == null &&
                            rows[i].arrivalText != null)
                          Text(
                            l10n.attendance_no_phone_arrived,
                            style: TextStyle(fontSize: 12, color: colors.muted),
                          ),
                        if (rows[i].departureUrl == null &&
                            rows[i].departureText != null)
                          Text(
                            l10n.attendance_no_phone_left,
                            style: TextStyle(fontSize: 12, color: colors.muted),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (rows[i].arrivalUrl != null)
                    AppButton(
                      label: l10n.attendance_send_arrived,
                      variant: AppButtonVariant.soft,
                      icon: Icons.login_outlined,
                      onPressed: () => launchUrl(
                        Uri.parse(rows[i].arrivalUrl!),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  if (rows[i].arrivalUrl != null &&
                      rows[i].departureUrl != null)
                    const SizedBox(width: 6),
                  if (rows[i].departureUrl != null)
                    AppButton(
                      label: l10n.attendance_send_left,
                      variant: AppButtonVariant.soft,
                      icon: Icons.logout_outlined,
                      onPressed: () => launchUrl(
                        Uri.parse(rows[i].departureUrl!),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// شريط الملخص: عدّادات حية لكل حالة + مسح QR + «الكل حاضر»
/// (مرآة SummaryBar في الويب — بلا لصوق سفلي في التطبيق الأصلي،
/// آخر بطاقة في التدفق نفسه).
class AttendanceSummaryBar extends StatelessWidget {
  const AttendanceSummaryBar({
    required this.data,
    required this.onScanOpen,
    required this.onMarkAllPresent,
    super.key,
  });

  final AttendanceSessionData data;
  final VoidCallback onScanOpen;
  final VoidCallback onMarkAllPresent;

  String _label(AppLocalizations l10n, AttendanceStatus status) {
    return switch (status) {
      AttendanceStatus.present => l10n.attendance_status_present,
      AttendanceStatus.absent => l10n.attendance_status_absent,
      AttendanceStatus.late => l10n.attendance_status_late,
      AttendanceStatus.makeup => l10n.attendance_status_makeup,
    };
  }

  Color _dot(BuildContext context, AttendanceStatus status) {
    final colors = context.appColors;
    return switch (status) {
      AttendanceStatus.present => colors.ok,
      AttendanceStatus.absent => colors.bad,
      AttendanceStatus.late => colors.warn,
      AttendanceStatus.makeup => colors.accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final status in AttendanceStatus.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _dot(context, status),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_label(l10n, status)} ${data.countOf(status)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              Text(
                data.unmarkedCount > 0
                    ? l10n.attendance_remaining_no_status(data.unmarkedCount)
                    : l10n.attendance_all_marked,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: colors.muted,
                ),
              ),
            ],
          ),
          if (!data.isCancelled) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.attendance_scan_qr,
                    variant: AppButtonVariant.soft,
                    icon: Icons.qr_code_scanner,
                    onPressed: onScanOpen,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.attendance_mark_all_present,
                    variant: AppButtonVariant.soft,
                    icon: Icons.done_all_outlined,
                    // بعد التطبيق يبقى ظاهرًا معطّلًا بدل أن يختفي
                    // (الويب 3A-384).
                    onPressed: data.anyNotPresent ? onMarkAllPresent : null,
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

/// بطاقة «لا صلاحية لتسجيل الحضور» — مساعد بلا صلاحية حضور
/// (مرآة PermissionDeniedCard في الويب، 0079).
class AttendanceNoPermissionCard extends StatelessWidget {
  const AttendanceNoPermissionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 0),
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 24, 20, 24),
          decoration: _cardDecoration(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 40, color: colors.muted),
              const SizedBox(height: 12),
              Text(
                l10n.attendance_no_permission_title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.attendance_no_permission_body,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// هل تظهر بطاقة روابط الملازم؟ (بوابة الويب: رابط آمن واحد على الأقل)
bool hasSafeGroupLinks(List<String> links) =>
    links.any((l) => safeExternalUrl(l) != null);

/// هل يظهر تنبيه الفواتير؟ (بوابة الويب حرفيًا)
bool showInvoicesNotice(AttendanceSessionData data) =>
    data.monthHasInvoices &&
    data.billingType == BillingType.perSessionAttended &&
    !data.invoicesNoticeDismissed;
