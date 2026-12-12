import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_day_view_model.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/features/finance/ui/money_sheets.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مال اليوم `/money/day` — مرآة DayPage في الويب: بطاقة تدقيق
/// اليوم ثم الخزنة (ملخص/طرق دفع/حالة إغلاق/سجل إغلاقات).
class MoneyDayView extends ConsumerWidget {
  const MoneyDayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(moneyDayViewModelProvider);
    final vm = ref.read(moneyDayViewModelProvider.notifier);
    return MoneyScaffold(
      title: l10n.money_index_day,
      loading: state.loading || state.summary == null,
      isOwner: state.isOwner,
      error: state.error,
      onRetry: vm.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _DailyAuditCard(state: state, onRun: vm.runAudit),
          const SizedBox(height: 20),
          _CashboxSection(state: state),
        ],
      ),
    );
  }
}

class _DailyAuditCard extends StatelessWidget {
  const _DailyAuditCard({required this.state, required this.onRun});

  final MoneyDayState state;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final data = state.auditData;
    final issues =
        data == null ? const <DailyAuditIssue>[] : summarizeDailyAudit(data);
    String issueText(DailyAuditIssue issue) => switch (issue) {
          DailyAuditIssue.dayOpen => l10n.money_daily_audit_day_open,
          DailyAuditIssue.cashboxDiff => l10n.money_daily_audit_cashbox_diff,
          DailyAuditIssue.pendingProofs =>
            l10n.money_daily_audit_pending_proofs(
              '${data!.pendingProofs}',
            ),
          DailyAuditIssue.failedNotifications =>
            l10n.money_daily_audit_failed_notifications(
              '${data!.failedNotifications}',
            ),
        };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.money_daily_audit_title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.money_daily_audit_hint,
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: state.auditRunning
                ? l10n.money_daily_audit_running
                : l10n.money_daily_audit_run,
            variant: AppButtonVariant.soft,
            icon: Icons.search,
            loading: state.auditRunning,
            onPressed: state.auditRunning ? null : onRun,
          ),
          if (state.auditFailed) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.badSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.money_daily_audit_error,
                style: TextStyle(color: colors.badText, height: 1.6),
              ),
            ),
          ] else if (data != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: issues.isEmpty ? colors.okSoft : colors.warnSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                issues.isEmpty
                    ? l10n.money_daily_audit_ok
                    : '${l10n.money_daily_audit_issues_prefix}'
                        '${issues.map(issueText).join(' · ')}',
                style: TextStyle(
                  color: issues.isEmpty ? colors.okText : colors.warnText,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CashboxSection extends ConsumerWidget {
  const _CashboxSection({required this.state});

  final MoneyDayState state;

  Future<void> _openClosing(BuildContext context, WidgetRef ref) async {
    final message = await showClosingSheet(
      context,
      teacherId: state.teacherId,
      summary: state.summary!,
    );
    if (!context.mounted || message == null) return;
    showAppSuccessToast(context, message);
    await ref.read(moneyDayViewModelProvider.notifier).load();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(moneyDayViewModelProvider.notifier);
    final summary = state.summary!;
    final date = DateTime.parse(state.date);
    final isToday = state.date == state.today;
    var paymentsSub = l10n.money_cashbox_payments_sub(summary.paymentCount);
    if (summary.reversalCount > 0) {
      paymentsSub += l10n.money_cashbox_reversals_suffix(summary.reversalCount);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageToolBar(title: l10n.money_cashbox_title),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // شريط التاريخ — مرآة `CashboxSection` في الويب حرفياً:
              // حقل تاريخ بعرض كامل في الأعلى (يفتح منتقي التاريخ)،
              // تحته زرّا «اليوم السابق / اليوم التالي»، ثم سطر التاريخ
              // الطويل مع لاحقة «النهاردة». (قرار ٣:٠١ م — الشكل القديم
              // كان سهمين حول نص التاريخ.)
              _DayDateField(
                date: date,
                label: l10n.money_cashbox_day_aria,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.parse(state.today),
                    helpText: l10n.money_cashbox_day_aria,
                  );
                  if (picked != null) {
                    await vm.selectDate(dateStrOf(picked));
                  }
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          vm.selectDate(addDaysStr(state.date, -1)),
                      child: Text(l10n.money_cashbox_prev_day),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isToday
                          ? null
                          : () => vm.selectDate(addDaysStr(state.date, 1)),
                      child: Text(l10n.money_cashbox_next_day),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${formatFullDate(l10n, date)}'
                '${isToday ? l10n.money_cashbox_today_suffix : ''}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _SummaryCell(
                      label: l10n.money_cashbox_expected_cash,
                      amount: summary.cash,
                      color: colors.okText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryCell(
                      label: l10n.money_cashbox_expected_electronic,
                      amount: summary.electronic,
                      color: colors.okText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _SummaryCell(
                      label: l10n.money_cashbox_day_total,
                      amount: summary.total,
                      sub: paymentsSub,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryCell(
                      label: l10n.money_cashbox_day_expenses,
                      amount: summary.expenses,
                      color: summary.expenses > 0 ? colors.badText : null,
                      sub: summary.expensesCount > 0
                          ? l10n.money_cashbox_expenses_sub(
                              summary.expensesCount,
                            )
                          : l10n.money_cashbox_no_expenses,
                    ),
                  ),
                ],
              ),
              const Divider(height: 28),
              MoneyAmountRow(
                label: l10n.money_cashbox_day_net,
                amount: summary.net,
                bold: true,
                amountColor: summary.net < 0 ? colors.badText : colors.okText,
              ),
              const SizedBox(height: 12),
              for (final method in PaymentMethod.values)
                MoneyAmountRow(
                  label: paymentMethodLabel(l10n, method),
                  amount: summary.byMethod[paymentMethodToDb(method)] ?? 0,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (summary.closing != null)
          _ClosedCard(
            summary: summary,
            closing: summary.closing!,
            onEdit: () => _openClosing(context, ref),
          )
        else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.warning_amber_outlined, color: colors.warnText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.money_cashbox_not_closed_title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    AppBadge(
                      label: l10n.money_cashbox_not_closed_title,
                      tone: AppBadgeTone.warn,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.money_cashbox_not_closed_hint,
                  style: TextStyle(color: colors.muted, height: 1.6),
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: l10n.money_cashbox_close_day,
                  icon: Icons.lock_outline,
                  full: true,
                  onPressed: () => _openClosing(context, ref),
                ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        PageToolBar(title: l10n.money_cashbox_history_title),
        const SizedBox(height: 8),
        if (state.closings.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.history_outlined,
              title: l10n.money_cashbox_history_empty_title,
              hint: l10n.money_cashbox_history_empty_hint,
            ),
          )
        else
          for (final closing in state.closings) ...[
            _HistoryRow(
              closing: closing,
              selected: closing.closingDate == state.date,
              onTap: () => vm.selectDate(closing.closingDate),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 4),
        Text(
          l10n.money_cashbox_history_note,
          style: TextStyle(color: colors.muted, height: 1.6),
        ),
      ],
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.label,
    required this.amount,
    this.sub,
    this.color,
  });

  final String label;
  final double amount;
  final String? sub;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: colors.muted, height: 1.5)),
          const SizedBox(height: 6),
          Text(
            formatMoneyText(l10n, amount),
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
            softWrap: true,
          ),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub!, style: TextStyle(color: colors.muted, fontSize: 13)),
          ],
        ],
      ),
    );
  }
}

class _ClosedCard extends StatelessWidget {
  const _ClosedCard({
    required this.summary,
    required this.closing,
    required this.onEdit,
  });

  final DaySummary summary;
  final DailyClosing closing;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final countedCash = closing.countedCash ?? 0;
    final countedElectronic = closing.countedElectronic ?? 0;
    final liveDiff = diffOf(
      countedCash: countedCash,
      countedElectronic: countedElectronic,
      expectedCash: summary.cash,
      expectedElectronic: summary.electronic,
    ).total;
    final closingDiff = diffOf(
      countedCash: countedCash,
      countedElectronic: countedElectronic,
      expectedCash: closing.expectedCash,
      expectedElectronic: closing.expectedElectronic,
    ).total;
    final stale = (liveDiff - closingDiff).abs() >= 0.005;
    var savedText = l10n.money_cashbox_last_saved(
      formatMoneyDateTime(l10n, closing.updatedAt),
    );
    if (closing.createdAt != closing.updatedAt) {
      savedText += l10n.money_cashbox_first_closing_suffix(
        formatMoneyDateTime(l10n, closing.createdAt),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check_circle_outline, color: colors.okText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.money_cashbox_closed_title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              DiffBadge(diff: liveDiff),
            ],
          ),
          const SizedBox(height: 12),
          MoneyAmountRow(
            label: l10n.money_cashbox_counted_cash,
            amount: countedCash,
          ),
          MoneyAmountRow(
            label: l10n.money_cashbox_counted_electronic,
            amount: countedElectronic,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Text(l10n.money_cashbox_diff_at_closing)),
              DiffBadge(diff: closingDiff),
            ],
          ),
          if (stale) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.warnSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.money_cashbox_stale_prefix,
                    style: TextStyle(color: colors.warnText, height: 1.6),
                  ),
                  DiffBadge(diff: liveDiff),
                  Text(
                    l10n.money_cashbox_stale_middle,
                    style: TextStyle(color: colors.warnText),
                  ),
                  DiffBadge(diff: closingDiff),
                  Text(
                    l10n.money_cashbox_stale_suffix,
                    style: TextStyle(color: colors.warnText, height: 1.6),
                  ),
                ],
              ),
            ),
          ],
          if (closing.note != null && closing.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('${l10n.money_cashbox_note_prefix} ${closing.note}'),
          ],
          const SizedBox(height: 8),
          Text(savedText, style: TextStyle(color: colors.muted, height: 1.6)),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.money_cashbox_edit_closing,
            variant: AppButtonVariant.soft,
            icon: Icons.edit_outlined,
            full: true,
            onPressed: onEdit,
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.closing,
    required this.selected,
    required this.onTap,
  });

  final DailyClosing closing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final countedCash = closing.countedCash ?? 0;
    final countedElectronic = closing.countedElectronic ?? 0;
    final diff = diffOf(
      countedCash: countedCash,
      countedElectronic: countedElectronic,
      expectedCash: closing.expectedCash,
      expectedElectronic: closing.expectedElectronic,
    );
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  formatFullDate(l10n, DateTime.parse(closing.closingDate)),
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              DiffBadge(diff: diff.total),
            ],
          ),
          const SizedBox(height: 8),
          MoneyAmountRow(
            label: l10n.money_cashbox_expected,
            amount: closing.expectedCash + closing.expectedElectronic,
          ),
          MoneyAmountRow(
            label: l10n.money_cashbox_counted,
            amount: countedCash + countedElectronic,
          ),
          Row(
            children: [
              Expanded(child: Text(l10n.money_cashbox_cash)),
              DiffBadge(diff: diff.cash),
            ],
          ),
          if (closing.note != null && closing.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              closing.note!,
              style: TextStyle(color: colors.muted, height: 1.6),
            ),
          ],
        ],
      ),
    );
  }
}

/// حقل التاريخ في شاشة اليوم — نظير `<input type="date">` في الويب:
/// إطار كامل العرض، نص `dd/MM/yyyy`، وأيقونة تقويم في الطرف، والنقر
/// كله يفتح منتقي التاريخ.
class _DayDateField extends StatelessWidget {
  const _DayDateField({
    required this.date,
    required this.label,
    required this.onTap,
  });

  final DateTime date;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    return Semantics(
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$dd/$mm/${date.year}',
                  style: TextStyle(fontSize: 14, color: colors.text),
                ),
              ),
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: colors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
