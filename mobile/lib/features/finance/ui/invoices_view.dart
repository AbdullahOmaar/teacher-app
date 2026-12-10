// شاشة الفواتير — مرآة InvoicesPage في الويب عند 375px: مراجعة
// إثباتات، بحث، فلاتر حالة/شهر، بطاقة متأخرات ونسخها، دفع جماعي،
// أقسام شهرية، ترقيم 25، وزر إصدار. المالية للمالك فقط.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_fab.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/invoice_list_logic.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/finance/ui/invoice_sheets.dart';
import 'package:mister/features/finance/ui/invoices_view_model.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/features/finance/ui/proof_review_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

class InvoicesView extends ConsumerWidget {
  const InvoicesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(invoicesViewModelProvider);
    final vm = ref.read(invoicesViewModelProvider.notifier);
    final showFab = state.isOwner && !state.loading && state.error == null &&
        !state.selectMode;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.shell_title_invoices),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      floatingActionButton: showFab
          ? AppFab(
              icon: Icons.receipt_long_outlined,
              tooltip: l10n.invoices_fab_issue_aria(periodLabel(l10n, '${state.currentMonth}-01')),
              onPressed: () async {
                final teacherId =
                    await ref.read(currentTeacherIdProvider.future);
                if (!context.mounted) return;
                await showIssueInvoicesSheet(
                  context,
                  teacherId: teacherId,
                  onDone: vm.load,
                );
              },
            )
          : null,
      bottomNavigationBar: state.selectMode && state.selected.isNotEmpty
          ? _BulkBar(state: state)
          : null,
      body: state.loading
          ? const LoadingState()
          : state.error != null
              ? Center(
                  child: ErrorState(
                    message: localizeAppError(l10n, state.error!),
                    onRetry: vm.load,
                  ),
                )
              : !state.isOwner
                  ? _OwnerOnlyBody()
                  : RefreshIndicator(
                      onRefresh: vm.load,
                      child: _InvoicesBody(state: state),
                    ),
    );
  }
}

/// بطاقة «للمالك فقط» — مرآة `OwnerOnlyCard` في الويب.
class _OwnerOnlyBody extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 36),
              const SizedBox(height: 12),
              Text(
                l10n.invoices_owner_only_title,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.invoices_owner_only_body,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvoicesBody extends ConsumerStatefulWidget {
  const _InvoicesBody({required this.state});

  final InvoicesState state;

  @override
  ConsumerState<_InvoicesBody> createState() => _InvoicesBodyState();
}

class _InvoicesBodyState extends ConsumerState<_InvoicesBody> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = widget.state;
    final vm = ref.read(invoicesViewModelProvider.notifier);
    final filtered = state.filteredWith((p) => periodLabel(l10n, p));
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 96),
      children: [
        if (state.pendingProofs.isNotEmpty) ...[
          PageToolBar(title: l10n.payment_proofs_review_title),
          const SizedBox(height: 4),
          Text(
            l10n.payment_proofs_review_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final proof in state.pendingProofs)
                  AppListRow(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: proof.studentName,
                    subtitle:
                        '${proof.amount == null ? '—' : formatAmount(proof.amount!)}'
                        ' · ${proof.studentCode}',
                    trailing: AppBadge(
                      label: l10n.payment_proofs_review_action,
                      tone: AppBadgeTone.primary,
                    ),
                    onTap: () => showProofReviewSheet(
                      context,
                      proof: proof,
                      onDone: vm.refreshAfterReview,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        AppTextField(
          label: l10n.invoices_search_placeholder,
          controller: _search,
          onChanged: vm.setQuery,
        ),
        const SizedBox(height: 10),
        AppChipRow(
          children: [
            for (final (filter, label) in [
              (InvoiceStatusFilter.all, l10n.invoices_filter_all),
              (InvoiceStatusFilter.due, l10n.invoices_filter_due),
              (InvoiceStatusFilter.partial, l10n.invoices_filter_partial),
              (InvoiceStatusFilter.paid, l10n.invoices_filter_paid),
              (InvoiceStatusFilter.voided, l10n.invoices_filter_voided),
            ])
              AppChip(
                label: label,
                selected: state.statusFilter == filter,
                onSelected: (_) => vm.setStatusFilter(filter),
              ),
            AppChip(
              label: state.selectMode
                  ? l10n.invoices_bulk_cancel_select
                  : l10n.invoices_bulk_select,
              selected: state.selectMode,
              onSelected: (_) => vm.toggleSelectMode(),
            ),
            if (state.selectMode) ...[
              AppChip(
                label: l10n.invoices_bulk_select_all,
                selected: false,
                onSelected: (_) => vm.selectAllVisible(),
              ),
              AppChip(
                label: l10n.invoices_bulk_cancel_select,
                selected: false,
                onSelected: (_) => vm.clearSelection(),
              ),
            ],
          ],
        ),
        if (state.showMonthFilter) ...[
          const SizedBox(height: 10),
          AppChipRow(
            children: [
              AppChip(
                label: state.resolvedMonth == 'all'
                    ? l10n.invoices_month_filter_all
                    : periodLabel(l10n, state.resolvedMonth),
                selected: state.resolvedMonth != 'all',
                onSelected: (_) => _showMonthSheet(context, state),
              ),
            ],
          ),
        ],
        if (state.bulkSummary != null) ...[
          const SizedBox(height: 12),
          _BulkSummaryCard(state: state),
        ],
        const SizedBox(height: 12),
        _UnpaidCard(state: state),
        const SizedBox(height: 16),
        if (state.invoices.isEmpty)
          EmptyState(
            icon: Icons.receipt_long_outlined,
            title: l10n.invoices_empty_none_title,
            hint: l10n.invoices_empty_none_hint,
            actionLabel: l10n.invoices_issue_action,
            onAction: () async {
              final teacherId =
                  await ref.read(currentTeacherIdProvider.future);
              if (!context.mounted) return;
              await showIssueInvoicesSheet(
                context,
                teacherId: teacherId,
                onDone: vm.load,
              );
            },
          )
        else if (filtered.isEmpty)
          EmptyState(
            icon: Icons.search_off_outlined,
            title: l10n.invoices_empty_no_match_title,
            hint: l10n.invoices_empty_no_match_hint,
          )
        else ...[
          Text(
            l10n.invoices_count_total(
              filtered.length,
              formatMoneyText(
                l10n,
                filtered.fold(0.0, (sum, i) => sum + i.total),
              ),
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final section in state.sections) ...[
            StickyGroupHeader(
              title: '${section.period} · '
                  '${l10n.invoices_section_count(section.rows.length.toString())}',
            ),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final invoice in section.rows)
                    _InvoiceRow(
                      invoice: invoice,
                      selectMode: state.selectMode,
                      selected: state.selected.contains(invoice.invoiceId),
                      onToggle: () => vm.toggleSelected(invoice),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (state.totalPages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppButton(
                  label: l10n.invoices_page_prev,
                  variant: AppButtonVariant.soft,
                  onPressed: state.safePage > 1
                      ? () => vm.setPage(state.safePage - 1)
                      : null,
                ),
                Text(l10n.invoices_page_of(
                    state.safePage.toString(), state.totalPages.toString(),),),
                AppButton(
                  label: l10n.invoices_page_next,
                  variant: AppButtonVariant.soft,
                  onPressed: state.safePage < state.totalPages
                      ? () => vm.setPage(state.safePage + 1)
                      : null,
                ),
              ],
            ),
        ],
      ],
    );
  }

  Future<void> _showMonthSheet(
      BuildContext context, InvoicesState state,) async {
    final l10n = AppLocalizations.of(context);
    final vm = ref.read(invoicesViewModelProvider.notifier);
    await showAppSheet<void>(
      context,
      child: AppSheetScaffold(
        title: l10n.invoices_month_filter_title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppListRow(
              title: l10n.invoices_month_filter_all,
              trailing: state.resolvedMonth == invoiceMonthAll
                  ? const Icon(Icons.check)
                  : null,
              onTap: () {
                vm.setMonthFilter(invoiceMonthAll);
                Navigator.of(context).pop();
              },
            ),
            for (final month in state.months)
              AppListRow(
                title: periodLabel(l10n, month),
                trailing: state.resolvedMonth == month
                    ? const Icon(Icons.check)
                    : null,
                onTap: () {
                  vm.setMonthFilter(month);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة المتأخرات/المستحق الجاري — مرآة الويب.
class _UnpaidCard extends ConsumerWidget {
  const _UnpaidCard({required this.state});

  final InvoicesState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final vm = ref.read(invoicesViewModelProvider.notifier);
    final unpaid = state.unpaid;
    if (unpaid.overdue.total <= 0) {
      return AppCard(
        child: Row(
          children: [
            const Icon(Icons.check_circle_outline),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                unpaid.currentDue.total > 0
                    ? '${l10n.invoices_current_due_title(periodLabel(l10n, '${state.currentMonth}-01'))} — '
                        '${l10n.invoices_current_due_line(unpaid.currentDue.count, formatMoneyText(l10n, unpaid.currentDue.total))}'
                    : l10n.invoices_current_due_line(0, formatMoneyText(l10n, 0)),
              ),
            ),
          ],
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${l10n.invoices_overdue_title} — '
                  '${formatMoneyText(l10n, unpaid.overdue.total)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                icon: Icon(state.overdueExpanded
                    ? Icons.expand_less
                    : Icons.expand_more,),
                tooltip: state.overdueExpanded
                    ? l10n.invoices_hide_list
                    : l10n.invoices_show_list,
                onPressed: vm.toggleOverdue,
              ),
            ],
          ),
          if (state.overdueExpanded) ...[
            for (final row in unpaid.overdue.rows)
              AppListRow(
                title: row.name,
                trailing: Text(formatMoneyText(l10n, row.total)),
                onTap: () => context.push('/students/${row.studentId}'),
              ),
            if (unpaid.currentDue.total > 0)
              Text(
                l10n.invoices_plus_current_due(
                  unpaid.currentDue.count,
                  periodLabel(l10n, '${state.currentMonth}-01'),
                  formatMoneyText(l10n, unpaid.currentDue.total),
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            AppButton(
              label: l10n.invoices_copy_overdue,
              icon: Icons.copy_outlined,
              variant: AppButtonVariant.soft,
              full: true,
              onPressed: () async {
                final text = unpaid.overdue.rows
                    .map((r) => '${r.name}: ${formatMoneyText(l10n, r.total)}')
                    .join('\n');
                try {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) {
                    showAppSuccessToast(
                        context, l10n.invoices_copied_overdue_list,);
                  }
                } catch (_) {
                  if (context.mounted) {
                    showAppToast(context, l10n.common_copy_unavailable);
                  }
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _BulkSummaryCard extends ConsumerWidget {
  const _BulkSummaryCard({required this.state});

  final InvoicesState state;

  String _nameOf(String invoiceId) {
    for (final i in state.invoices) {
      if (i.invoiceId == invoiceId) return i.studentName;
    }
    return invoiceId;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final summary = state.bulkSummary!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l10n.invoices_bulk_summary_title,
                    style: Theme.of(context).textTheme.titleSmall,),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: l10n.common_close,
                onPressed: () => ref
                    .read(invoicesViewModelProvider.notifier)
                    .dismissBulkSummary(),
              ),
            ],
          ),
          if (summary.paidCount > 0)
            Text(l10n.invoices_bulk_summary_paid(
              summary.paidCount.toString(),
              formatMoneyText(l10n, summary.paidTotal),
            ),),
          for (final row in summary.results
              .where((r) => r.status == BulkPayItemStatus.paid))
            Text(
              '• ${_nameOf(row.invoiceId)} — ${formatMoneyText(l10n, row.amount)}'
              '${row.receiptNo != null ? ' — ${row.receiptNo}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (summary.skippedCount > 0)
            Text(
              l10n.invoices_bulk_summary_skipped(
                  summary.skippedCount.toString(),),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final row in summary.results
              .where((r) => r.status == BulkPayItemStatus.failed))
            Text(
              '• ${_nameOf(row.invoiceId)}: '
              '${sheetErrorText(l10n, AppError(kind: AppErrorKind.validation, arbKey: row.reason ?? 'common_unexpected_error'))}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// شريط الدفع الجماعي السفلي + ورقة التأكيد بالطريقة.
class _BulkBar extends ConsumerStatefulWidget {
  const _BulkBar({required this.state});

  final InvoicesState state;

  @override
  ConsumerState<_BulkBar> createState() => _BulkBarState();
}

class _BulkBarState extends ConsumerState<_BulkBar> {
  bool _running = false;

  Future<void> _confirm() async {
    final l10n = AppLocalizations.of(context);
    final state = widget.state;
    var method = PaymentMethod.cash;
    final confirmed = await showAppSheet<bool>(
      context,
      child: StatefulBuilder(
        builder: (sheetContext, setSheetState) => AppSheetScaffold(
          title: l10n.invoices_bulk_confirm_title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.invoices_bulk_confirm_line(
                state.selected.length.toString(),
                formatMoneyText(l10n, state.selectedTotal),
              ),),
              const SizedBox(height: 12),
              Text(l10n.invoices_sheet_method_label,
                  style: Theme.of(sheetContext).textTheme.bodySmall,),
              const SizedBox(height: 6),
              AppChipRow(
                children: [
                  for (final m in PaymentMethod.values)
                    AppChip(
                      label: paymentMethodLabel(l10n, m),
                      selected: method == m,
                      onSelected: (_) => setSheetState(() => method = m),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              AppButton(
                label: l10n.invoices_bulk_pay_action,
                full: true,
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: 8),
              AppButton(
                label: l10n.invoices_cancel,
                full: true,
                variant: AppButtonVariant.ghost,
                onPressed: () => Navigator.of(sheetContext).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _running = true);
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    await ref.read(invoicesViewModelProvider.notifier).runBulk(
          method: method,
          paidOn: today,
        );
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = widget.state;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${l10n.invoices_bulk_bar_count(state.selected.length.toString())} · '
                '${formatMoneyText(l10n, state.selectedTotal)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            AppButton(
              label: _running
                  ? l10n.invoices_bulk_running
                  : l10n.invoices_bulk_pay_action,
              loading: _running,
              onPressed: _running ? null : _confirm,
            ),
          ],
        ),
      ),
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({
    required this.invoice,
    required this.selectMode,
    required this.selected,
    required this.onToggle,
  });

  final InvoiceListItem invoice;
  final bool selectMode;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final payState = payStateOf(invoice);
    final overpaid = overpaidOf(invoice);
    return AppListRow(
      leading: selectMode
          ? Checkbox(
              value: selected,
              onChanged: invoice.balance > 0 ? (_) => onToggle() : null,
            )
          : const Icon(Icons.receipt_outlined),
      title: invoice.studentName,
      subtitle: '${invoice.groupName} · ${periodLabel(l10n, invoice.periodMonth)}'
          ' · ${l10n.invoices_row_total(formatAmount(invoice.total))}',
      trailing: switch (payState) {
        InvoicePayState.voided => AppBadge(
            label: l10n.invoices_detail_invoice_voided_badge,
            tone: AppBadgeTone.neutral,
          ),
        InvoicePayState.paid when overpaid > 0 => AppBadge(
            label: l10n.invoices_overpaid_by(
                formatMoneyText(l10n, overpaid),),
            tone: AppBadgeTone.ok,
          ),
        InvoicePayState.paid => AppBadge(
            label: l10n.invoices_badge_paid,
            tone: AppBadgeTone.ok,
          ),
        InvoicePayState.partial => AppBadge(
            label: l10n.invoices_badge_partial(formatAmount(invoice.balance)),
            tone: AppBadgeTone.warn,
          ),
        InvoicePayState.due => AppBadge(
            label: l10n.invoices_badge_due(formatAmount(invoice.balance)),
            tone: AppBadgeTone.warn,
          ),
      },
      onTap: selectMode
          ? (invoice.balance > 0 ? onToggle : null)
          : () => context.push('/invoices/${invoice.invoiceId}'),
    );
  }
}
