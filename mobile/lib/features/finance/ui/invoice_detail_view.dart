// تفاصيل الفاتورة — F3-T15: مرآة بنية `InvoiceDetailPage` في
// الويب (الترويسة + البنود + الإجمالي/المدفوع/المتبقي + سجل
// الدفعات) مع إجراءات الاستضافة: ملف الطالب + طباعة الفاتورة +
// إيصال لكل دفعة (شيت الإيصال وطباعته). شيتات الكتابة (دفعة/
// عكس/تسوية) خارج نطاق T15 — مسماة في جسم الـPR.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/finance/printing/invoice_document.dart';
import 'package:mister/features/finance/printing/print_preview_sheet.dart';
import 'package:mister/features/finance/printing/receipt_document.dart';
import 'package:mister/features/finance/ui/invoice_detail_view_model.dart';
import 'package:mister/features/finance/ui/invoice_sheets.dart';
import 'package:mister/features/finance/ui/line_description.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/l10n/app_localizations.dart';

class InvoiceDetailView extends ConsumerWidget {
  const InvoiceDetailView({required this.invoiceId, super.key});

  final String invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = invoiceDetailViewModelProvider(invoiceId);
    final state = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.shell_title_invoices),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: state.loading
          ? const LoadingState()
          : state.error != null
              ? Center(
                  child: ErrorState(
                    message: localizeAppError(l10n, state.error!),
                    onRetry: () => ref.read(provider.notifier).load(),
                  ),
                )
              : !state.isOwner
                  ? Center(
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
                                style:
                                    Theme.of(context).textTheme.titleMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                l10n.invoices_detail_owner_only_body,
                                style: Theme.of(context).textTheme.bodySmall,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : state.invoice == null
                      ? EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: l10n.invoices_detail_not_found_title,
                          hint: l10n.invoices_detail_not_found_hint,
                        )
                      : _DetailBody(state: state),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.state});

  final InvoiceDetailState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final invoice = state.invoice!;
    final payState = payStateOf(invoice);
    final overpaid = overpaidOf(invoice);
    final latestPayment = state.payments
        .where((p) => p.amount > 0 && p.reversesPaymentId == null)
        .firstOrNull;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.studentName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${invoice.groupName} · '
                          '${periodLabel(l10n, invoice.periodMonth)} · '
                          '${l10n.invoices_detail_code_label} '
                          '${invoice.studentCode}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  switch (payState) {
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
                        label: l10n.invoices_detail_badge_partial,
                        tone: AppBadgeTone.primary,
                      ),
                    InvoicePayState.due => AppBadge(
                        label: l10n.invoices_detail_badge_due,
                        tone: AppBadgeTone.warn,
                      ),
                  },
                ],
              ),
              const Divider(height: 24),
              if (state.lines.isEmpty)
                Text(
                  l10n.invoices_detail_no_lines,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final line in state.lines) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    lineDescriptionLabel(l10n, line, periodMonth: invoice.periodMonth),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (line.lineType == 'discount') ...[
                                  const SizedBox(width: 8),
                                  AppBadge(
                                    label: l10n.invoices_detail_line_discount,
                                    tone: AppBadgeTone.ok,
                                  ),
                                ],
                                if (line.lineType == 'adjustment') ...[
                                  const SizedBox(width: 8),
                                  AppBadge(
                                    label: l10n.invoices_detail_line_adjustment,
                                    tone: AppBadgeTone.primary,
                                  ),
                                ],
                              ],
                            ),
                            if (line.reason != null)
                              Text(
                                line.reason!,
                                style:
                                    Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          formatAmount(line.amount),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: line.amount < 0 ? colors.badText : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              const Divider(height: 16),
              _TotalRow(
                label: l10n.invoices_detail_total,
                value: formatAmount(invoice.total),
              ),
              _TotalRow(
                label: l10n.invoices_detail_paid,
                value: formatAmount(invoice.paid),
                color: colors.ok,
              ),
              _TotalRow(
                label: l10n.invoices_remaining,
                value: invoice.isVoided
                    ? formatAmount(invoice.balance)
                    : overpaid > 0
                        ? l10n.invoices_overpaid_by(
                            formatMoneyText(l10n, overpaid),)
                        : invoice.balance > 0
                            ? formatAmount(invoice.balance)
                            : l10n.invoices_paid_in_full,
                bold: true,
                color: invoice.isVoided
                    ? null
                    : invoice.balance > 0
                        ? colors.warnText
                        : colors.ok,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: l10n.invoices_detail_student_file,
                      icon: Icons.person_outline,
                      variant: AppButtonVariant.soft,
                      onPressed: () =>
                          context.push('/students/${invoice.studentId}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppButton(
                      label: l10n.invoices_sheet_invoice_print,
                      icon: Icons.print_outlined,
                      variant: AppButtonVariant.ghost,
                      onPressed: () => showPrintPreviewSheet(
                        context,
                        title: l10n.invoices_sheet_invoice_print,
                        printLabel: l10n.invoices_sheet_invoice_print,
                        documentName:
                            'invoice-${invoice.periodMonth.substring(0, 7)}',
                        document: InvoiceDocument(
                          brandTitle: state.brandTitle,
                          logoUrl: state.logoUrl,
                          accentHex: state.accentHex,
                          printFontKey: state.printFontKey,
                          invoice: invoice,
                          lines: state.lines,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (!invoice.isVoided && invoice.balance > 0) ...[
                const SizedBox(height: 8),
                AppButton(
                  label: l10n.invoices_record_payment,
                  icon: Icons.payments_outlined,
                  full: true,
                  onPressed: () => showPaySheet(
                    context,
                    teacherId: state.teacherId,
                    invoice: invoice,
                    onPaid: (payment) {
                      ref
                          .read(invoiceDetailViewModelProvider(invoice.invoiceId)
                              .notifier,)
                          .load();
                      // إيصال فوري بعد الدفع بأرصدة محدثة (الويب).
                      final updated = InvoiceListItem(
                        invoiceId: invoice.invoiceId,
                        teacherId: invoice.teacherId,
                        studentId: invoice.studentId,
                        groupId: invoice.groupId,
                        periodMonth: invoice.periodMonth,
                        total: invoice.total,
                        paid: invoice.paid + payment.amount,
                        balance: invoice.balance - payment.amount,
                        isPaid: invoice.balance - payment.amount <= 0,
                        status: invoice.status,
                        voidedAt: invoice.voidedAt,
                        voidReason: invoice.voidReason,
                        createdAt: invoice.createdAt,
                        studentName: invoice.studentName,
                        studentCode: invoice.studentCode,
                        groupName: invoice.groupName,
                      );
                      showReceiptWhatsAppSheet(
                        context,
                        teacherId: state.teacherId,
                        invoice: updated,
                        payment: payment,
                        onPrint: () =>
                            _openReceipt(context, state, payment),
                      );
                    },
                  ),
                ),
              ],
              if (!invoice.isVoided) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (state.isAttendedBilling) ...[
                      Expanded(
                        child: AppButton(
                          label: l10n.invoices_sheet_adjust_title,
                          icon: Icons.fact_check_outlined,
                          variant: AppButtonVariant.soft,
                          onPressed: () => showAdjustSheet(
                            context,
                            teacherId: state.teacherId,
                            invoice: invoice,
                            onDone: () => ref
                                .read(invoiceDetailViewModelProvider(
                                        invoice.invoiceId,)
                                    .notifier,)
                                .load(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: AppButton(
                        label: l10n.invoices_discount_sheet_title,
                        icon: Icons.percent_outlined,
                        variant: AppButtonVariant.soft,
                        onPressed: () => showDiscountSheet(
                          context,
                          teacherId: state.teacherId,
                          invoice: invoice,
                          onDone: () => ref
                              .read(invoiceDetailViewModelProvider(
                                      invoice.invoiceId,)
                                  .notifier,)
                              .load(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (latestPayment != null) ...[
                const SizedBox(height: 8),
                AppButton(
                  label: l10n.invoices_receipt_word,
                  icon: Icons.receipt_outlined,
                  variant: AppButtonVariant.ghost,
                  full: true,
                  onPressed: () => showReceiptWhatsAppSheet(
                    context,
                    teacherId: state.teacherId,
                    invoice: invoice,
                    payment: latestPayment,
                    onPrint: () =>
                        _openReceipt(context, state, latestPayment),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          l10n.invoices_detail_payments_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (state.payments.isEmpty)
          EmptyState(
            icon: Icons.payments_outlined,
            title: l10n.invoices_detail_no_payments_title,
            hint: l10n.invoices_detail_no_payments_hint,
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final payment in state.payments)
                  _PaymentRow(
                    payment: payment,
                    onReceipt: () => showReceiptWhatsAppSheet(
                      context,
                      teacherId: state.teacherId,
                      invoice: invoice,
                      payment: payment,
                      onPrint: () => _openReceipt(context, state, payment),
                    ),
                    onVoid: (payment.amount > 0 &&
                            !payment.voided &&
                            payment.reversesPaymentId == null)
                        ? () => _confirmVoidPayment(context, ref, payment)
                        : null,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        if (invoice.isVoided)
          AppCard(
            child: Text(
              '${l10n.invoices_detail_void_invoice_note}'
              '${invoice.voidReason != null ? ' — ${invoice.voidReason}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppButton(
                  label: l10n.invoices_detail_void_invoice_btn,
                  icon: Icons.block_outlined,
                  variant: AppButtonVariant.danger,
                  full: true,
                  onPressed: invoice.paid > 0
                      ? null
                      : () => showVoidInvoiceSheet(
                            context,
                            teacherId: state.teacherId,
                            invoice: invoice,
                            onDone: () => ref
                                .read(invoiceDetailViewModelProvider(
                                        invoice.invoiceId,)
                                    .notifier,)
                                .load(),
                          ),
                ),
                if (invoice.paid > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.invoices_detail_void_invoice_blocked_payments,
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _confirmVoidPayment(
    BuildContext context,
    WidgetRef ref,
    Payment payment,
  ) async {
    final l10n = AppLocalizations.of(context);
    final invoice = state.invoice!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.invoices_detail_void),
        content: Text(
          l10n.invoices_detail_void_confirm(
            formatMoneyText(l10n, payment.amount),
            payment.receiptNo ?? '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.invoices_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.invoices_detail_void),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(invoicesRepositoryProvider)
          .voidPayment(state.teacherId, payment);
      if (!context.mounted) return;
      showAppSuccessToast(context, l10n.invoices_detail_void_success_toast);
      await ref
          .read(invoiceDetailViewModelProvider(invoice.invoiceId).notifier)
          .load();
    } catch (e) {
      if (!context.mounted) return;
      showAppToast(context, sheetErrorText(l10n, e));
    }
  }

  void _openReceipt(
    BuildContext context,
    InvoiceDetailState state,
    Payment payment,
  ) {
    final l10n = AppLocalizations.of(context);
    final invoice = state.invoice!;
    showPrintPreviewSheet(
      context,
      title: payment.receiptNo != null
          ? l10n.invoices_api_receipt_label(payment.receiptNo!)
          : l10n.invoices_sheet_receipt_fallback_title,
      printLabel: l10n.invoices_sheet_receipt_print,
      documentName: 'receipt-${payment.receiptNo ?? payment.id}',
      document: ReceiptDocument(
        brandTitle: state.brandTitle,
        logoUrl: state.logoUrl,
        accentHex: state.accentHex,
        printFontKey: state.printFontKey,
        invoice: invoice,
        lines: state.lines,
        payment: payment,
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(value, style: style),
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.payment,
    required this.onReceipt,
    this.onVoid,
  });

  final Payment payment;
  final VoidCallback onReceipt;
  final VoidCallback? onVoid;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final isReversal = payment.reversesPaymentId != null || payment.amount < 0;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    formatAmount(payment.amount),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: payment.amount < 0 ? colors.badText : colors.ok,
                    ),
                  ),
                ),
                Text(
                  '${payment.paidOn} · ${paymentMethodLabel(l10n, payment.method)}'
                  '${payment.receiptNo == null ? '' : ' · ${l10n.invoices_receipt_word} ${payment.receiptNo}'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (isReversal)
            AppBadge(
              label: l10n.invoices_detail_reversal_badge,
              tone: AppBadgeTone.bad,
            ),
          if (payment.voided) ...[
            const SizedBox(width: 6),
            AppBadge(
              label: l10n.invoices_detail_voided_badge,
              tone: AppBadgeTone.neutral,
            ),
          ],
          TextButton.icon(
            onPressed: onReceipt,
            icon: const Icon(Icons.receipt_outlined, size: 18),
            label: Text(l10n.invoices_detail_receipt_btn),
          ),
          if (onVoid != null)
            TextButton.icon(
              onPressed: onVoid,
              icon: const Icon(Icons.undo_outlined, size: 18),
              label: Text(l10n.invoices_detail_void),
            ),
        ],
      ),
    );
  }
}
