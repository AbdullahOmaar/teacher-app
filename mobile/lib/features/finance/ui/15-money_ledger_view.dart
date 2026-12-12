import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/ledger_sheets.dart';
import 'package:mister/features/finance/ui/money_ledger_view_model.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/l10n/app_localizations.dart';

/// دفتر السنتر `/money/ledger` — مرآة LedgerPage في الويب: ملخص
/// شهري موحّد + تبويبات مشتريات/مبيعات/موردين بكل عملياتها.
class MoneyLedgerView extends ConsumerStatefulWidget {
  const MoneyLedgerView({super.key});

  @override
  ConsumerState<MoneyLedgerView> createState() => _MoneyLedgerViewState();
}

class _MoneyLedgerViewState extends ConsumerState<MoneyLedgerView> {
  String? _armedDelete;
  Timer? _armedTimer;

  @override
  void dispose() {
    _armedTimer?.cancel();
    super.dispose();
  }

  Future<void> _afterSheet(Future<String?> sheet) async {
    final message = await sheet;
    if (!mounted || message == null) return;
    showAppSuccessToast(context, message);
    await ref.read(moneyLedgerViewModelProvider.notifier).load();
  }

  Future<void> _twoTapDelete(String key, Future<void> Function() delete) async {
    final l10n = AppLocalizations.of(context);
    if (_armedDelete != key) {
      setState(() => _armedDelete = key);
      _armedTimer?.cancel();
      _armedTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _armedDelete = null);
      });
      return;
    }
    _armedTimer?.cancel();
    setState(() => _armedDelete = null);
    try {
      await delete();
      if (mounted) showAppSuccessToast(context, l10n.money_ledger_deleted);
    } on AppError catch (e) {
      if (mounted) showAppToast(context, localizeAppError(l10n, e));
    } catch (_) {
      if (mounted) showAppToast(context, l10n.money_ledger_delete_error);
    }
  }

  Widget _deleteButton(String key, Future<void> Function() delete) {
    final l10n = AppLocalizations.of(context);
    final armed = _armedDelete == key;
    return AppButton(
      label: armed ? l10n.money_ledger_delete_confirm : l10n.money_delete,
      variant: armed ? AppButtonVariant.danger : AppButtonVariant.soft,
      icon: Icons.delete_outline,
      onPressed: () => _twoTapDelete(key, delete),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(moneyLedgerViewModelProvider);
    final vm = ref.read(moneyLedgerViewModelProvider.notifier);
    return MoneyScaffold(
      title: l10n.money_ledger_title,
      loading: state.loading,
      isOwner: state.isOwner,
      error: state.error,
      onRetry: vm.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.money_ledger_subtitle,
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
          if (state.currentFinance != null) ...[
            const SizedBox(height: 16),
            _FinanceCard(finance: state.currentFinance!),
          ],
          const SizedBox(height: 16),
          _LedgerTabs(state: state, onSelect: vm.selectTab),
          const SizedBox(height: 12),
          AppButton(
            label: switch (state.tab) {
              MoneyLedgerTab.purchases => l10n.money_ledger_add_purchase,
              MoneyLedgerTab.sales => l10n.money_ledger_add_sale,
              MoneyLedgerTab.suppliers => l10n.money_ledger_add_supplier,
            },
            icon: Icons.add,
            full: true,
            onPressed: () => _afterSheet(
              switch (state.tab) {
                MoneyLedgerTab.purchases => showPurchaseSheet(
                    context,
                    teacherId: state.teacherId,
                    today: state.today,
                    suppliers: state.suppliers,
                  ),
                MoneyLedgerTab.sales => showSaleSheet(
                    context,
                    teacherId: state.teacherId,
                    today: state.today,
                    students: state.students,
                  ),
                MoneyLedgerTab.suppliers => showSupplierSheet(
                    context,
                    teacherId: state.teacherId,
                  ),
              },
            ),
          ),
          const SizedBox(height: 16),
          switch (state.tab) {
            MoneyLedgerTab.purchases => _PurchasesTab(
                state: state,
                deleteButton: _deleteButton,
                afterSheet: _afterSheet,
              ),
            MoneyLedgerTab.sales => _SalesTab(
                state: state,
                deleteButton: _deleteButton,
                afterSheet: _afterSheet,
              ),
            MoneyLedgerTab.suppliers => _SuppliersTab(
                state: state,
                deleteButton: _deleteButton,
                afterSheet: _afterSheet,
              ),
          },
        ],
      ),
    );
  }
}

typedef _DeleteButtonBuilder = Widget Function(
  String key,
  Future<void> Function() delete,
);
typedef _AfterSheet = Future<void> Function(Future<String?> sheet);

class _FinanceCard extends StatelessWidget {
  const _FinanceCard({required this.finance});

  final MonthlyCentreFinance finance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.money_ledger_finance_title(periodLabel(l10n, finance.month)),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          MoneyAmountRow(
            label: l10n.money_ledger_tuition,
            amount: finance.tuitionCollected,
          ),
          MoneyAmountRow(
            label: l10n.money_ledger_sales_collected,
            amount: finance.salesCollected,
          ),
          MoneyAmountRow(
            label: l10n.money_ledger_purchases_paid,
            amount: finance.purchasesPaid,
          ),
          MoneyAmountRow(
            label: l10n.money_kpi_expenses,
            amount: finance.expenses,
          ),
          const Divider(height: 24),
          MoneyAmountRow(
            label: l10n.money_ledger_net_cash,
            amount: finance.netCash,
            bold: true,
            amountColor: finance.netCash < 0 ? colors.badText : colors.okText,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.money_ledger_finance_note(
              formatMoneyText(l10n, finance.purchasesTotal),
              formatMoneyText(l10n, finance.salesTotal),
            ),
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _LedgerTabs extends StatelessWidget {
  const _LedgerTabs({required this.state, required this.onSelect});

  final MoneyLedgerState state;
  final ValueChanged<MoneyLedgerTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    Widget tab(MoneyLedgerTab value, String label) {
      final selected = state.tab == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSelect(value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: selected ? colors.soft : colors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? colors.primary : colors.border,
                ),
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? colors.primaryDark : colors.text,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab(MoneyLedgerTab.purchases, l10n.money_ledger_tab_purchases),
        const SizedBox(width: 8),
        tab(MoneyLedgerTab.sales, l10n.money_ledger_tab_sales),
        const SizedBox(width: 8),
        tab(MoneyLedgerTab.suppliers, l10n.money_ledger_tab_suppliers),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.total, required this.paid});

  final double total;
  final double paid;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = balanceOf(total, paid).status;
    final (label, tone) = switch (status) {
      BalanceStatus.paid => (l10n.money_ledger_status_paid, AppBadgeTone.ok),
      BalanceStatus.partial => (
          l10n.money_ledger_status_partial,
          AppBadgeTone.warn,
        ),
      BalanceStatus.unpaid => (
          l10n.money_ledger_status_unpaid,
          AppBadgeTone.bad,
        ),
      BalanceStatus.overpaid => (
          l10n.money_ledger_status_overpaid,
          AppBadgeTone.primary,
        ),
    };
    return AppBadge(label: label, tone: tone);
  }
}

class _PurchasesTab extends ConsumerWidget {
  const _PurchasesTab({
    required this.state,
    required this.deleteButton,
    required this.afterSheet,
  });

  final MoneyLedgerState state;
  final _DeleteButtonBuilder deleteButton;
  final _AfterSheet afterSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(moneyLedgerViewModelProvider.notifier);
    final totalPayables = state.payables
        .where((p) => p.remaining > 0)
        .fold(0.0, (sum, p) => sum + p.remaining);
    final aging = summarizePayables(
      [
        for (final purchase in state.purchases)
          (purchaseDate: purchase.purchaseDate, remaining: purchase.remaining),
      ],
      state.today,
    );
    String agingLabel(AgingBucket bucket) => switch (bucket) {
          AgingBucket.d0_30 => l10n.money_ledger_aging_d0_30,
          AgingBucket.d31_60 => l10n.money_ledger_aging_d31_60,
          AgingBucket.d61_90 => l10n.money_ledger_aging_d61_90,
          AgingBucket.over90 => l10n.money_ledger_aging_over90,
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MoneyAmountRow(
                label: l10n.money_ledger_payables_title,
                amount: totalPayables,
                bold: true,
                amountColor: totalPayables > 0 ? colors.badText : null,
              ),
              const Divider(height: 24),
              for (final bucket in AgingBucket.values)
                MoneyAmountRow(
                  label: agingLabel(bucket),
                  amount: aging[bucket] ?? 0,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (state.purchases.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.shopping_cart_outlined,
              title: l10n.money_ledger_empty_purchases_title,
              hint: l10n.money_ledger_empty_purchases_hint,
            ),
          )
        else
          for (final purchase in state.purchases) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () => vm.togglePurchase(purchase.id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                purchase.supplierName ??
                                    l10n.money_ledger_no_supplier,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            _StatusBadge(
                              total: purchase.total,
                              paid: purchase.paid,
                            ),
                            Icon(
                              state.expandedPurchases.contains(purchase.id)
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          formatFullDate(
                            l10n,
                            DateTime.parse(purchase.purchaseDate),
                          ),
                          style: TextStyle(color: colors.muted),
                        ),
                        const SizedBox(height: 8),
                        MoneyAmountRow(
                          label: l10n.money_ledger_total,
                          amount: purchase.total,
                        ),
                        MoneyAmountRow(
                          label: l10n.money_ledger_remaining,
                          amount: purchase.remaining,
                          bold: purchase.remaining > 0,
                          amountColor:
                              purchase.remaining > 0 ? colors.badText : null,
                        ),
                      ],
                    ),
                  ),
                  if (state.expandedPurchases.contains(purchase.id)) ...[
                    const Divider(height: 28),
                    if (state.detailLoading.contains(purchase.id))
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (state.detailFailed.contains(purchase.id))
                      ErrorState(
                        message: l10n.money_ledger_detail_error,
                        onRetry: () => vm.retryPurchaseDetail(purchase.id),
                      )
                    else if (state.purchaseDetails[purchase.id] != null)
                      _PurchaseDetailBody(
                        detail: state.purchaseDetails[purchase.id]!,
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppButton(
                          label: l10n.money_ledger_record_payment,
                          icon: Icons.payments_outlined,
                          onPressed: () => afterSheet(
                            showPurchasePaymentSheet(
                              context,
                              teacherId: state.teacherId,
                              today: state.today,
                              purchase: purchase,
                            ),
                          ),
                        ),
                        deleteButton(
                          'purchase-${purchase.id}',
                          () => vm.deletePurchase(purchase.id),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _PurchaseDetailBody extends StatelessWidget {
  const _PurchaseDetailBody({required this.detail});

  final PurchaseDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in detail.lines)
          MoneyAmountRow(
            label: '${line.description} × ${formatAmount(line.quantity)}',
            amount: round2(line.quantity * line.unitPrice),
          ),
        if (detail.payments.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            l10n.money_ledger_payments_history,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          for (final payment in detail.payments)
            MoneyAmountRow(
              label: '${formatFullDate(l10n, DateTime.parse(payment.paidOn))}'
                  ' · ${paymentMethodOrNull(payment.method) == null ? payment.method : paymentMethodLabel(l10n, paymentMethodOrNull(payment.method)!)}',
              amount: payment.amount,
            ),
        ],
        if (detail.purchase.note != null &&
            detail.purchase.note!.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            detail.purchase.note!,
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
        ],
      ],
    );
  }
}

class _SalesTab extends ConsumerWidget {
  const _SalesTab({
    required this.state,
    required this.deleteButton,
    required this.afterSheet,
  });

  final MoneyLedgerState state;
  final _DeleteButtonBuilder deleteButton;
  final _AfterSheet afterSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(moneyLedgerViewModelProvider.notifier);
    if (state.sales.isEmpty) {
      return AppCard(
        child: EmptyState(
          icon: Icons.storefront_outlined,
          title: l10n.money_ledger_empty_sales_title,
          hint: l10n.money_ledger_empty_sales_hint,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final sale in state.sales) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: () => vm.toggleSale(sale.id),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              sale.studentName ??
                                  sale.buyerName ??
                                  l10n.money_ledger_buyer_free,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _StatusBadge(total: sale.total, paid: sale.paid),
                          Icon(
                            state.expandedSales.contains(sale.id)
                                ? Icons.expand_less
                                : Icons.expand_more,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatFullDate(l10n, DateTime.parse(sale.saleDate)),
                        style: TextStyle(color: colors.muted),
                      ),
                      const SizedBox(height: 8),
                      MoneyAmountRow(
                        label: l10n.money_ledger_total,
                        amount: sale.total,
                      ),
                      MoneyAmountRow(
                        label: l10n.money_ledger_remaining,
                        amount: sale.remaining,
                        bold: sale.remaining > 0,
                        amountColor: sale.remaining > 0 ? colors.badText : null,
                      ),
                    ],
                  ),
                ),
                if (state.expandedSales.contains(sale.id)) ...[
                  const Divider(height: 28),
                  if (state.detailLoading.contains(sale.id))
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.detailFailed.contains(sale.id))
                    ErrorState(
                      message: l10n.money_ledger_detail_error,
                      onRetry: () => vm.retrySaleLines(sale.id),
                    )
                  else if (state.saleLines[sale.id] != null)
                    for (final line in state.saleLines[sale.id]!)
                      MoneyAmountRow(
                        label:
                            '${line.description} × ${formatAmount(line.quantity)}',
                        amount: round2(line.quantity * line.unitPrice),
                      ),
                  if (sale.note != null && sale.note!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      sale.note!,
                      style: TextStyle(color: colors.muted, height: 1.6),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (sale.remaining > 0)
                        AppButton(
                          label: l10n.money_ledger_collect,
                          icon: Icons.payments_outlined,
                          onPressed: () => afterSheet(
                            showSaleCollectSheet(context, sale: sale),
                          ),
                        ),
                      deleteButton(
                        'sale-${sale.id}',
                        () => vm.deleteSale(sale.id),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SuppliersTab extends ConsumerWidget {
  const _SuppliersTab({
    required this.state,
    required this.deleteButton,
    required this.afterSheet,
  });

  final MoneyLedgerState state;
  final _DeleteButtonBuilder deleteButton;
  final _AfterSheet afterSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(moneyLedgerViewModelProvider.notifier);
    if (state.suppliers.isEmpty) {
      return AppCard(
        child: EmptyState(
          icon: Icons.local_shipping_outlined,
          title: l10n.money_ledger_empty_suppliers_title,
          hint: l10n.money_ledger_empty_suppliers_hint,
        ),
      );
    }
    final remainingBySupplier = <String, double>{
      for (final payable in state.payables)
        if (payable.supplierId != null) payable.supplierId!: payable.remaining,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final supplier in state.suppliers) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            supplier.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (supplier.phone != null &&
                              supplier.phone!.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                supplier.phone!,
                                style: TextStyle(color: colors.muted),
                              ),
                            ),
                          ],
                          if ((remainingBySupplier[supplier.id] ?? 0) > 0) ...[
                            const SizedBox(height: 8),
                            MoneyAmountRow(
                              label: l10n.money_ledger_remaining,
                              amount: remainingBySupplier[supplier.id]!,
                              bold: true,
                              amountColor: colors.badText,
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.money_edit,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => afterSheet(
                        showSupplierSheet(
                          context,
                          teacherId: state.teacherId,
                          supplier: supplier,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: deleteButton(
                    'supplier-${supplier.id}',
                    () => vm.deleteSupplier(supplier.id),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
