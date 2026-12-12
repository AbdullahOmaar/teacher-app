import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/features/finance/domain/ledger_calc.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/ui/ledger_audit_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة دفتر السنتر والخزنة — مرآة أقسام الويب (LedgerSection +
/// CashboxSection سجل الإغلاقات + DailyAuditCard) عند 375px.
/// نقطة ربط: شاشات المال الأربع في PR #383 تستوعب هذه الأقسام عند
/// الريباز؛ العقد/الريبو هنا هو الأساس المشترك.
class LedgerAuditView extends ConsumerWidget {
  const LedgerAuditView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(ledgerAuditViewModelProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.money_ledger_title)),
      body: _body(context, ref, l10n, state),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    LedgerAuditState state,
  ) {
    if (state.loading) {
      return Center(child: Text(l10n.money_ledger_loading));
    }
    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.money_ledger_load_error, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.money_daily_audit_run,
                onPressed: () =>
                    ref.read(ledgerAuditViewModelProvider.notifier).load(),
              ),
            ],
          ),
        ),
      );
    }
    if (!state.isOwner) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.money_owner_only_title,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(l10n.money_owner_only_body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.money_ledger_subtitle),
        const SizedBox(height: 16),
        if (state.finance != null) _financeCard(context, l10n, state.finance!),
        const SizedBox(height: 16),
        _payablesCard(context, l10n, state),
        const SizedBox(height: 16),
        _auditCard(context, ref, l10n, state),
        const SizedBox(height: 16),
        _closingsCard(context, l10n, state),
      ],
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
          ),
        ],
      ),
    );
  }

  Widget _financeCard(
    BuildContext context,
    AppLocalizations l10n,
    MonthlyCentreFinance f,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.money_ledger_finance_title(periodLabel(l10n, f.month)),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _row(l10n.money_ledger_tuition, formatAmount(f.tuitionCollected)),
          _row(
              l10n.money_ledger_sales_collected, formatAmount(f.salesCollected),),
          _row(l10n.money_ledger_purchases_paid, formatAmount(f.purchasesPaid)),
          _row(l10n.money_ledger_net_cash, formatAmount(f.netCash), bold: true),
          const SizedBox(height: 8),
          Text(
            // معاملات gen-l10n أبجدية: (purchases, sales).
            l10n.money_ledger_finance_note(
              formatAmount(f.purchasesTotal),
              formatAmount(f.salesTotal),
            ),
          ),
        ],
      ),
    );
  }

  Widget _payablesCard(
    BuildContext context,
    AppLocalizations l10n,
    LedgerAuditState state,
  ) {
    String agingLabel(AgingBucket b) => switch (b) {
          AgingBucket.d0_30 => l10n.money_ledger_aging_d0_30,
          AgingBucket.d31_60 => l10n.money_ledger_aging_d31_60,
          AgingBucket.d61_90 => l10n.money_ledger_aging_d61_90,
          AgingBucket.over90 => l10n.money_ledger_aging_over90,
        };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.money_ledger_payables_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _row(
            l10n.money_ledger_remaining,
            formatAmount(state.payablesRemaining),
            bold: true,
          ),
          for (final bucket in AgingBucket.values)
            _row(
              agingLabel(bucket),
              formatAmount(state.aging[bucket] ?? 0),
            ),
          if (state.purchases.isEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.money_ledger_empty_purchases_title),
            Text(l10n.money_ledger_empty_purchases_hint),
          ],
          if (state.sales.isEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.money_ledger_empty_sales_title),
            Text(l10n.money_ledger_empty_sales_hint),
          ],
          if (state.suppliers.isEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.money_ledger_empty_suppliers_title),
            Text(l10n.money_ledger_empty_suppliers_hint),
          ],
        ],
      ),
    );
  }

  Widget _auditCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    LedgerAuditState state,
  ) {
    final audit = state.audit;
    String issueLabel(DailyAuditIssue issue) => switch (issue) {
          DailyAuditIssue.dayOpen => l10n.money_daily_audit_day_open,
          DailyAuditIssue.cashboxDiff => l10n.money_daily_audit_cashbox_diff,
          DailyAuditIssue.pendingProofs =>
            l10n.money_daily_audit_pending_proofs(audit!.pendingProofs),
          DailyAuditIssue.failedNotifications =>
            l10n.money_daily_audit_failed_notifications(
                audit!.failedNotifications,),
        };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.money_daily_audit_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(l10n.money_daily_audit_hint),
          const SizedBox(height: 12),
          AppButton(
            label: state.auditRunning
                ? l10n.money_daily_audit_running
                : l10n.money_daily_audit_run,
            loading: state.auditRunning,
            onPressed: state.auditRunning
                ? null
                : () =>
                    ref.read(ledgerAuditViewModelProvider.notifier).runAudit(),
          ),
          if (state.auditFailed) ...[
            const SizedBox(height: 8),
            Text(l10n.money_daily_audit_error),
          ],
          if (audit != null) ...[
            const SizedBox(height: 8),
            Text(
              audit.issues.isEmpty
                  ? l10n.money_daily_audit_ok
                  : l10n.money_daily_audit_issues_prefix +
                      audit.issues.map(issueLabel).join('، '),
            ),
          ],
        ],
      ),
    );
  }

  Widget _closingsCard(
    BuildContext context,
    AppLocalizations l10n,
    LedgerAuditState state,
  ) {
    final colors = context.appColors;
    String diffLabel(DiffState s) => switch (s) {
          DiffState.match => l10n.money_diff_match,
          DiffState.surplus => l10n.money_diff_surplus,
          DiffState.shortage => l10n.money_diff_shortage,
        };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.money_cashbox_history_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (state.closings.isEmpty) ...[
            Text(l10n.money_cashbox_history_empty_title),
            Text(l10n.money_cashbox_history_empty_hint),
          ] else ...[
            Text(l10n.money_cashbox_history_note),
            const SizedBox(height: 8),
            for (final closing in state.closings)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatFullDate(
                              l10n,
                              DateTime.parse(closing.closingDate),
                            ),
                          ),
                          if (closing.note != null && closing.note!.isNotEmpty)
                            Text(
                              closing.note!,
                              style: TextStyle(color: colors.muted),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      '${diffLabel(diffState(diffOf(closing).total))} '
                      '${formatAmount(diffOf(closing).total)}',
                      textDirection: TextDirection.ltr,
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
