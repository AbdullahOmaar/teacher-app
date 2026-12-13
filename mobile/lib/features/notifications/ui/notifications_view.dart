import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';
import 'package:mister/features/notifications/ui/notifications_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// فتح رابط واتساب خارج التطبيق — الفشل توست مهذب، لا خطأ خام
/// (نفس نمط شاشة المتعثرين).
Future<void> _openWhatsApp(BuildContext context, String url) async {
  final launched = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!launched && context.mounted) {
    showAppToast(
      context,
      AppLocalizations.of(context).atrisk_wa_open_failed_toast,
    );
  }
}

/// زر واتساب — مرآة WaButton في الويب (حبة خضراء خفيفة).
class _WaButton extends StatelessWidget {
  const _WaButton({required this.url, required this.label});

  final String url;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: () => _openWhatsApp(context, url),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: colors.okSoft,
          border: Border.all(color: colors.okText.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline, size: 16, color: colors.okText),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.okText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شاشة الإشعارات — تنبيهات مجمّعة بالترتيب القانوني للويب
/// (att ← absence ← prepaid ← fin ← grade ← proof ← backup).
///
/// الضغط على تنبيه ينتقل لوجهته (كل وجهات الويب لها مسار في
/// التطبيق الآن: حضور/طالب/مجموعة/تقييم/فواتير/نسخ احتياطي)،
/// وزر واتساب مرآة WaButton في الويب يفتح الرابط خارجيًا —
/// الفشل توست مهذب، لا خطأ خام.
///
/// ملاحظات عقد:
/// - إجراءات المتأخرات (نسخ القائمة/التذكير العام) تستخدم
///   ‏`overdueListText` حرفيًا من الموديل.
class NotificationsView extends ConsumerWidget {
  const NotificationsView({super.key});

  static const _sectionOrder = <AlertKind>[
    AlertKind.att,
    AlertKind.absence,
    AlertKind.prepaid,
    AlertKind.fin,
    AlertKind.grade,
    AlertKind.proof,
    AlertKind.backup,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(notificationsViewModelProvider);
    final vm = ref.read(notificationsViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_notifications)),
      body: SafeArea(
        child: switch (state) {
          UiLoading<List<AlertItem>>() ||
          UiInitial<List<AlertItem>>() =>
            const LoadingState(),
          UiError<List<AlertItem>>(:final error) => Center(
              child: ErrorState(
                message: localizeAppError(l10n, error),
                onRetry: vm.load,
              ),
            ),
          UiData<List<AlertItem>>(:final value) => value.isEmpty
              ? Center(
                  child: EmptyState(
                    icon: Icons.notifications_none_outlined,
                    title: l10n.notifications_page_empty_title,
                    hint: l10n.notifications_page_empty_hint,
                  ),
                )
              : _NotificationsBody(items: value),
        },
      ),
    );
  }
}

class _NotificationsBody extends StatelessWidget {
  const _NotificationsBody({required this.items});
  final List<AlertItem> items;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final finItems = items.where((i) => i.kind == AlertKind.fin).toList();
    final grouped = <AlertKind, List<AlertItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.kind, () => []).add(item);
    }
    // D130: العنوان يعدّ غير الصامت فقط (مطابق لشارة الجرس في الويب) —
    // الصامت (backup) يظهر في قسمه ولا يرفع عدّ العنوان؛ وعند صامت
    // فقط العنوان «مفيش تنبيهات عاجلة» لا «عندك N تنبيه».
    final urgentCount = items.where((i) => !i.silent).length;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        Text(
          urgentCount > 0
              ? l10n.notifications_page_summary_title(urgentCount)
              : l10n.notifications_page_summary_quiet,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        if (finItems.isNotEmpty) _OverdueActionsCard(finItems: finItems),
        for (final kind in NotificationsView._sectionOrder)
          if (grouped.containsKey(kind))
            _AlertSection(
              kind: kind,
              items: grouped[kind]!,
            ),
      ],
    );
  }
}

class _OverdueActionsCard extends StatelessWidget {
  const _OverdueActionsCard({required this.finItems});
  final List<AlertItem> finItems;

  Future<void> _copyOverdueList(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(
      ClipboardData(text: overdueListText(finItems)),
    );
    if (context.mounted) {
      showAppToast(context, l10n.common_copied_overdue_list);
    }
  }

  Future<void> _copyGenericReminder(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(
      ClipboardData(text: l10n.notifications_alert_generic_reminder),
    );
    if (context.mounted) {
      showAppToast(
        context,
        l10n.notifications_page_copied_generic_reminder,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.notifications_page_overdue_actions_title,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.notifications_page_overdue_actions_body(finItems.length),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.notifications_page_copy_overdue_list,
                  onPressed: () => _copyOverdueList(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: l10n.notifications_page_copy_generic_reminder,
                  variant: AppButtonVariant.soft,
                  onPressed: () => _copyGenericReminder(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlertSection extends StatelessWidget {
  const _AlertSection({required this.kind, required this.items});
  final AlertKind kind;
  final List<AlertItem> items;

  String _sectionTitle(AppLocalizations l10n) {
    return switch (kind) {
      AlertKind.att => l10n.notifications_section_att,
      AlertKind.absence => l10n.notifications_section_absence,
      AlertKind.prepaid => l10n.notifications_section_prepaid,
      AlertKind.fin => l10n.notifications_section_fin,
      AlertKind.grade => l10n.notifications_section_grade,
      AlertKind.proof => l10n.notifications_section_proof,
      AlertKind.backup => l10n.notifications_section_backup,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageToolBar(title: _sectionTitle(l10n)),
          const SizedBox(height: 8),
          ...items.map((item) => _AlertRow(item: item)),
        ],
      ),
    );
  }
}

class _AlertRow extends StatefulWidget {
  const _AlertRow({required this.item});
  final AlertItem item;

  @override
  State<_AlertRow> createState() => _AlertRowState();
}

class _AlertRowState extends State<_AlertRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final item = widget.item;
    final expandable = item.invoices.isNotEmpty ||
        item.lowStudents.isNotEmpty ||
        item.prepaidMembers.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
        onTap: () => _openAlert(context, item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(item.text, style: theme.textTheme.bodyMedium),
                ),
                if (item.waUrl != null) ...[
                  const SizedBox(width: 8),
                  _WaButton(
                    url: item.waUrl!,
                    label: l10n.notifications_page_wa_reminder,
                  ),
                ],
              ],
            ),
            if (item.detail != null && item.detail!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(item.detail!, style: theme.textTheme.bodySmall),
            ],
            if (expandable) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => setState(() => _open = !_open),
                  child: Text(
                    _open
                        ? l10n.notifications_page_show_less
                        : _expandLabel(l10n, item),
                  ),
                ),
              ),
              if (_open) ..._expandedChildren(l10n, item),
            ],
          ],
        ),
      ),
    );
  }

  String _expandLabel(AppLocalizations l10n, AlertItem item) {
    if (item.invoices.isNotEmpty) {
      return l10n.notifications_page_show_invoices(item.invoices.length);
    }
    if (item.lowStudents.isNotEmpty) {
      return l10n.notifications_page_show_students(item.lowStudents.length);
    }
    return l10n.notifications_page_show_all(item.prepaidMembers.length);
  }

  List<Widget> _expandedChildren(AppLocalizations l10n, AlertItem item) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final children = <Widget>[];

    // صف عضو موسّع مرآة الويب: الاسم سطرًا + المعلومة سطرًا أسفله
    // (الضغط يفتح ملف الطالب) وزر واتساب — أو «لا رقم ولي أمر».
    Widget memberRow({
      required String studentId,
      required String name,
      required String info,
      required String? waUrl,
      required String waLabel,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                onTap: () => context.push('/students/$studentId'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      info,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                        fontSize: 12.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (waUrl != null)
              _WaButton(url: waUrl, label: waLabel)
            else
              Text(
                l10n.notifications_page_no_guardian_phone,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      );
    }

    for (final invoice in item.invoices) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            onTap: () => context.push('/invoices/${invoice.invoiceId}'),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${invoice.groupName} · ${periodLabel(l10n, invoice.periodMonth)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: colors.warnSoft,
                    border: Border.all(
                      color: colors.warnText.withValues(alpha: 0.4),
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    l10n.notifications_page_invoice_balance(
                      formatAmount(invoice.balance),
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.warnText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    for (final student in item.lowStudents) {
      children.add(memberRow(
        studentId: student.studentId,
        name: student.studentName,
        info: l10n.notifications_page_grade_member_score(
          formatAmount(student.maxScore),
          '${student.pct}',
          formatAmount(student.score),
        ),
        waUrl: student.waUrl,
        waLabel: l10n.notifications_page_send_grade,
      ),);
    }
    for (final member in item.prepaidMembers) {
      children.add(memberRow(
        studentId: member.studentId,
        name: member.studentName,
        info: l10n.notifications_page_prepaid_member_left(
          '${member.left}',
          '${member.prepaid}',
        ),
        waUrl: member.waUrl,
        waLabel: l10n.notifications_page_wa_reminder,
      ),);
    }
    return children;
  }

  void _openAlert(BuildContext context, AlertItem item) {
    final l10n = AppLocalizations.of(context);
    final to = item.to;
    if (to.isEmpty) {
      _comingSoon(context, l10n);
      return;
    }
    if (to.startsWith('/attendance?session=')) {
      final id = to.substring('/attendance?session='.length);
      context.push('/attendance/$id');
      return;
    }
    if (to.startsWith('/students/')) {
      context.push(to);
      return;
    }
    if (to.startsWith('/students?group=')) {
      context.push('/students');
      return;
    }
    if (to.startsWith('/assessments/')) {
      final id = to.substring('/assessments/'.length);
      context.push('/grades/$id');
      return;
    }
    if (to == '/invoices' || to.startsWith('/invoices/')) {
      context.push(to);
      return;
    }
    if (to == '/backup') {
      context.push(to);
      return;
    }
    // وجهة لا يعرفها التطبيق (انحراف نسخ) — رسالة مهذبة لا خطأ خام.
    _comingSoon(context, l10n);
  }

  void _comingSoon(BuildContext context, AppLocalizations l10n) {
    showAppToast(context, l10n.students_detail_coming_soon_title);
  }
}
