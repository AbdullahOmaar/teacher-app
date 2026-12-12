import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/ui/money_month_view_model.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/features/finance/ui/money_sheets.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مال الشهر `/money/month` — مرآة MonthPage في الويب: رقائق شهور،
/// تبويبا الأرباح/المصروفات، مؤشرات ونسبة سنتر وأعمدة آخر 6 شهور،
/// ومصروفات مجمعة بالأيام + قوالب ثابتة بكل عملياتها.
class MoneyMonthView extends ConsumerWidget {
  const MoneyMonthView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(moneyMonthViewModelProvider);
    final vm = ref.read(moneyMonthViewModelProvider.notifier);
    return MoneyScaffold(
      title: l10n.money_index_month,
      loading: state.loading,
      isOwner: state.isOwner,
      error: state.error,
      onRetry: vm.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _MonthChips(state: state, onSelect: vm.selectMonth),
          if (state.selectedMonth != state.currentMonth) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.money_back_to_current(
                  periodLabel(l10n, state.currentMonth),
                ),
                variant: AppButtonVariant.soft,
                icon: Icons.today_outlined,
                onPressed: () => vm.selectMonth(state.currentMonth),
              ),
            ),
          ],
          const SizedBox(height: 16),
          _MonthTabs(state: state, onSelect: vm.selectTab),
          const SizedBox(height: 16),
          if (state.tab == MoneyMonthTab.profits)
            _ProfitsTab(state: state, onSelectMonth: vm.selectMonth)
          else
            _ExpensesTab(state: state),
        ],
      ),
    );
  }
}

class _MonthChips extends StatelessWidget {
  const _MonthChips({required this.state, required this.onSelect});

  final MoneyMonthState state;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final months = [for (final row in state.lastSix.reversed) row.month];
    if (!months.contains(state.selectedMonth)) {
      months.insert(0, state.selectedMonth);
    }
    return AppChipRow(
      children: [
        for (final month in months)
          AppChip(
            label: periodLabel(l10n, month),
            selected: month == state.selectedMonth,
            onSelected: (_) => onSelect(month),
          ),
      ],
    );
  }
}

class _MonthTabs extends StatelessWidget {
  const _MonthTabs({required this.state, required this.onSelect});

  final MoneyMonthState state;
  final ValueChanged<MoneyMonthTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    Widget tab(MoneyMonthTab value, String label) {
      final selected = state.tab == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: '${l10n.money_tabs_label}: $label',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSelect(value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? colors.soft : colors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? colors.primary : colors.border,
                ),
              ),
              child: Text(
                label,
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
        tab(MoneyMonthTab.profits, l10n.money_tab_profits),
        const SizedBox(width: 8),
        tab(MoneyMonthTab.expenses, l10n.money_tab_expenses),
      ],
    );
  }
}

class _ProfitsTab extends StatelessWidget {
  const _ProfitsTab({required this.state, required this.onSelectMonth});

  final MoneyMonthState state;
  final ValueChanged<String> onSelectMonth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final summary = state.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _KpiCard(
                label: l10n.money_kpi_collected,
                amount: summary.collected,
                color: colors.okText,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                label: l10n.money_kpi_expenses,
                amount: summary.expenses,
                color: colors.badText,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                label: l10n.money_kpi_net,
                amount: summary.netProfit,
                color: summary.netProfit < 0 ? colors.badText : colors.okText,
              ),
            ),
          ],
        ),
        if (state.centerSharePercent > 0) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.money_centre_share_title(
                    formatAmount(state.centerSharePercent),
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.money_centre_share_line(
                    periodLabel(l10n, state.selectedMonth),
                  ),
                  style: TextStyle(color: colors.muted, height: 1.6),
                ),
                const SizedBox(height: 8),
                Text(
                  formatMoneyText(l10n, summary.centerShareAmount),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: colors.badText,
                  ),
                  softWrap: true,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        PageToolBar(title: l10n.money_last_six_months),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _LegendDot(color: colors.ok, label: l10n.money_bar_collected),
                  const SizedBox(width: 16),
                  _LegendDot(color: colors.bad, label: l10n.money_bar_expenses),
                ],
              ),
              const SizedBox(height: 12),
              for (final row in state.lastSix)
                _MonthBarsRow(
                  row: row,
                  selected: row.month == state.selectedMonth,
                  maxValue: state.lastSix.fold<double>(
                    0,
                    (max, item) =>
                        math.max(max, math.max(item.collected, item.expenses)),
                  ),
                  onTap: () => onSelectMonth(row.month),
                ),
              const SizedBox(height: 8),
              Text(
                l10n.money_bars_note,
                style: TextStyle(color: colors.muted, height: 1.6),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            softWrap: true,
          ),
          const SizedBox(height: 6),
          Text(
            formatMoneyText(l10n, amount),
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
            softWrap: true,
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}

class _MonthBarsRow extends StatelessWidget {
  const _MonthBarsRow({
    required this.row,
    required this.selected,
    required this.maxValue,
    required this.onTap,
  });

  final MonthlyProfit row;
  final bool selected;
  final double maxValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    double fraction(double value) =>
        maxValue <= 0 ? 0 : (value / maxValue).clamp(0, 1).toDouble();
    Widget bar(double value, Color color) => LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              width: math.max(
                value > 0 ? 4 : 0,
                constraints.maxWidth * fraction(value),
              ),
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        );
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? colors.soft : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 88,
              child: Text(
                periodLabel(l10n, row.month),
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                ),
                softWrap: true,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                children: [
                  bar(row.collected, colors.ok),
                  const SizedBox(height: 4),
                  bar(row.expenses, colors.bad),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  formatMoneyText(l10n, row.netProfit),
                  textAlign: TextAlign.end,
                  softWrap: true,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: row.netProfit < 0 ? colors.badText : colors.okText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpensesTab extends ConsumerWidget {
  const _ExpensesTab({required this.state});

  final MoneyMonthState state;

  Future<void> _afterSheet(
    BuildContext context,
    WidgetRef ref,
    Future<String?> sheet,
  ) async {
    final message = await sheet;
    if (!context.mounted || message == null) return;
    showAppSuccessToast(context, message);
    await ref.read(moneyMonthViewModelProvider.notifier).load();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(moneyMonthViewModelProvider.notifier);
    final groups = <String, List<Expense>>{};
    for (final expense in state.expenses) {
      groups.putIfAbsent(expense.expenseDate, () => []).add(expense);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppButton(
              label: l10n.money_add_expense,
              icon: Icons.add,
              onPressed: () => _afterSheet(
                context,
                ref,
                showExpenseSheet(
                  context,
                  teacherId: state.teacherId,
                  selectedMonth: state.selectedMonth,
                  today: state.today,
                ),
              ),
            ),
            if (state.recurring.isNotEmpty)
              AppButton(
                label: state.applying
                    ? l10n.money_applying_recurring
                    : l10n.money_apply_recurring(state.recurring.length),
                variant: AppButtonVariant.soft,
                icon: Icons.repeat,
                loading: state.applying,
                onPressed: state.applying
                    ? null
                    : () async {
                        try {
                          final result = await vm.applyRecurring();
                          if (!context.mounted) return;
                          if (result.created > 0) {
                            var message = l10n.money_applied_toast(
                              '${result.created}',
                              periodLabel(l10n, state.selectedMonth),
                            );
                            if (result.skipped > 0) {
                              message += l10n.money_applied_skipped_suffix(
                                '${result.skipped}',
                              );
                            }
                            showAppSuccessToast(context, message);
                          } else {
                            showAppToast(
                              context,
                              l10n.money_already_applied_toast,
                            );
                          }
                        } catch (_) {
                          if (context.mounted) {
                            showAppToast(context, l10n.money_apply_error_toast);
                          }
                        }
                      },
              ),
          ],
        ),
        const SizedBox(height: 16),
        PageToolBar(
          title: l10n.money_expenses_of_month(
            periodLabel(l10n, state.selectedMonth),
          ),
        ),
        const SizedBox(height: 8),
        if (state.expenses.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: l10n.money_empty_expenses_title,
              hint: l10n.money_empty_expenses_hint,
            ),
          )
        else
          for (final entry in groups.entries) ...[
            StickyGroupHeader(
              title: l10n.money_day_header(
                entry.value.length,
                formatFullDate(l10n, DateTime.parse(entry.key)),
                formatMoneyText(
                  l10n,
                  entry.value.fold(0, (sum, e) => sum + e.amount),
                ),
              ),
            ),
            for (final expense in entry.value) ...[
              AppCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            expenseCategoryLabel(l10n, expense.category),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (expense.note != null &&
                              expense.note!.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              expense.note!,
                              style: TextStyle(color: colors.muted),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            formatMoneyText(l10n, expense.amount),
                            style: TextStyle(
                              color: colors.badText,
                              fontWeight: FontWeight.w700,
                            ),
                            softWrap: true,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.money_edit,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _afterSheet(
                        context,
                        ref,
                        showExpenseSheet(
                          context,
                          teacherId: state.teacherId,
                          selectedMonth: state.selectedMonth,
                          today: state.today,
                          expense: expense,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.money_delete,
                      icon: Icon(Icons.delete_outline, color: colors.badText),
                      onPressed: () async {
                        try {
                          await vm.deleteExpense(expense.id);
                          if (context.mounted) {
                            showAppSuccessToast(
                              context,
                              l10n.money_expense_deleted_toast,
                            );
                          }
                        } catch (_) {
                          if (context.mounted) {
                            showAppToast(
                              context,
                              l10n.money_delete_error_toast,
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        const SizedBox(height: 20),
        PageToolBar(
          title: l10n.money_recurring_title,
          actions: [
            AppButton(
              label: l10n.money_add_template,
              variant: AppButtonVariant.soft,
              onPressed: () => _afterSheet(
                context,
                ref,
                showRecurringSheet(context, teacherId: state.teacherId),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (state.recurring.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.repeat_outlined,
              title: l10n.money_empty_templates_title,
              hint: l10n.money_empty_templates_hint,
            ),
          )
        else
          for (final template in state.recurring) ...[
            AppCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expenseCategoryLabel(l10n, template.category),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          template.note == null || template.note!.trim().isEmpty
                              ? l10n.money_monthly
                              : '${l10n.money_monthly} · ${template.note}',
                          style: TextStyle(color: colors.muted),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          formatMoneyText(l10n, template.amount),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.money_edit,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _afterSheet(
                      context,
                      ref,
                      showRecurringSheet(
                        context,
                        teacherId: state.teacherId,
                        template: template,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.money_delete_template,
                    icon: Icon(Icons.delete_outline, color: colors.badText),
                    onPressed: () async {
                      try {
                        await vm.deleteRecurring(template.id);
                        if (context.mounted) {
                          showAppSuccessToast(
                            context,
                            l10n.money_template_deleted_toast,
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          showAppToast(context, l10n.money_delete_error_toast);
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 4),
        Text(
          l10n.money_recurring_note,
          style: TextStyle(color: colors.muted, height: 1.6),
        ),
      ],
    );
  }
}
