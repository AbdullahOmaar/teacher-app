// شاشة الفواتير — F3-T15 (§9-12): تستضيف قسم مراجعة الإثباتات
// (موضعه في الويب داخل صفحة الفواتير) وقائمة الفواتير المؤدية
// لتفاصيل الفاتورة حيث الطباعة. أسطح الكتابة المالية الأخرى
// (إصدار/تسجيل دفعة/عكس/تسوية) خارج نطاق T15 — مسماة في جسم الـPR.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/finance/ui/invoices_view_model.dart';
import 'package:mister/features/finance/ui/proof_review_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

class InvoicesView extends ConsumerWidget {
  const InvoicesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(invoicesViewModelProvider);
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
                    onRetry: () =>
                        ref.read(invoicesViewModelProvider.notifier).load(),
                  ),
                )
              : !state.isOwner
                  ? _OwnerOnlyBody()
                  : RefreshIndicator(
                      onRefresh: () =>
                          ref.read(invoicesViewModelProvider.notifier).load(),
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

class _InvoicesBody extends ConsumerWidget {
  const _InvoicesBody({required this.state});

  final InvoicesState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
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
                      onDone: () => ref
                          .read(invoicesViewModelProvider.notifier)
                          .refreshAfterReview(),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        PageToolBar(title: l10n.shell_title_invoices),
        const SizedBox(height: 8),
        if (state.invoices.isEmpty)
          EmptyState(
            icon: Icons.receipt_long_outlined,
            title: l10n.invoices_empty_none_title,
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final invoice in state.invoices)
                  _InvoiceRow(invoice: invoice),
              ],
            ),
          ),
      ],
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({required this.invoice});

  final InvoiceListItem invoice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final payState = payStateOf(invoice);
    return AppListRow(
      leading: const Icon(Icons.receipt_outlined),
      title: invoice.studentName,
      subtitle: '${invoice.groupName} · ${periodLabel(l10n, invoice.periodMonth)}'
          ' · ${l10n.invoices_row_total(formatAmount(invoice.total))}',
      trailing: switch (payState) {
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
      onTap: () => context.push('/invoices/${invoice.invoiceId}'),
    );
  }
}
