// أوراق مال الشهر واليوم — مرآة sheets.tsx وClosingFormSheet.tsx
// في الويب: نفس الحقول والتحقق والتوستات، وكل خطأ مصمم بمفتاح ARB.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/l10n/app_localizations.dart';

Future<String?> showExpenseSheet(
  BuildContext context, {
  required String teacherId,
  required String selectedMonth,
  required String today,
  Expense? expense,
}) => showAppSheet<String>(
  context,
  child: _ExpenseSheet(
    teacherId: teacherId,
    selectedMonth: selectedMonth,
    today: today,
    expense: expense,
  ),
);

Future<String?> showRecurringSheet(
  BuildContext context, {
  required String teacherId,
  RecurringExpense? template,
}) => showAppSheet<String>(
  context,
  child: _RecurringSheet(teacherId: teacherId, template: template),
);

Future<String?> showClosingSheet(
  BuildContext context, {
  required String teacherId,
  required DaySummary summary,
}) => showAppSheet<String>(
  context,
  child: _ClosingSheet(teacherId: teacherId, summary: summary),
);

String? _blankToNull(String value) =>
    value.trim().isEmpty ? null : value.trim();

class _ExpenseSheet extends ConsumerStatefulWidget {
  const _ExpenseSheet({
    required this.teacherId,
    required this.selectedMonth,
    required this.today,
    this.expense,
  });

  final String teacherId;
  final String selectedMonth;
  final String today;
  final Expense? expense;

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  late String _date;
  late String _category;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  bool _makeRecurring = false;
  bool _busy = false;
  bool _submitted = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    _date =
        expense?.expenseDate ??
        (monthStartOf(widget.today) == widget.selectedMonth
            ? widget.today
            : widget.selectedMonth);
    _category = expense != null && expenseCategories.contains(expense.category)
        ? expense.category
        : expenseCategories.last;
    _amount = TextEditingController(
      text: expense == null ? '' : formatAmount(expense.amount),
    );
    _note = TextEditingController(text: expense?.note ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _submitted = true;
      _formError = null;
    });
    if (amountError(_amount.text) != null) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(moneyRepositoryProvider);
      final input = ExpenseInput(
        expenseDate: _date,
        category: _category,
        amount: parseAmount(_amount.text)!,
        note: _blankToNull(_note.text),
      );
      final editing = widget.expense;
      if (editing != null) {
        await repo.updateExpense(widget.teacherId, editing.id, input);
      } else {
        await repo.createExpense(widget.teacherId, input);
        if (_makeRecurring) {
          await repo.createRecurring(widget.teacherId, input);
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        editing != null
            ? l10n.money_expense_saved_edit
            : _makeRecurring
            ? l10n.money_expense_saved_recurring
            : l10n.money_expense_saved,
      );
    } on AppError catch (e) {
      if (mounted) setState(() => _formError = localizeAppError(l10n, e));
    } catch (_) {
      if (mounted) {
        setState(() => _formError = localizeAppError(l10n, AppError.unknown()));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = amountError(_amount.text);
    final showError = _submitted || _amount.text.trim().isNotEmpty;
    return AppSheetScaffold(
      title: widget.expense == null
          ? l10n.money_expense_new_title
          : l10n.money_expense_edit_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MoneyDateField(
            label: l10n.money_expense_date_label,
            value: _date,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 14),
          AppSelectField<String>(
            label: l10n.money_expense_category_label,
            value: _category,
            items: [
              for (final category in expenseCategories)
                DropdownMenuItem(
                  value: category,
                  child: Text(expenseCategoryLabel(l10n, category)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _category = value);
            },
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_expense_amount_label,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error: showError && error != null
                ? amountErrorText(l10n, error)
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_note_optional,
            controller: _note,
            hint: l10n.money_expense_note_placeholder,
          ),
          if (widget.expense == null) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _makeRecurring,
              onChanged: (value) =>
                  setState(() => _makeRecurring = value ?? false),
              title: Text(l10n.money_expense_make_recurring),
            ),
          ],
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.money_cancel,
                  variant: AppButtonVariant.soft,
                  full: true,
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: _busy
                      ? l10n.money_expense_saving
                      : widget.expense == null
                      ? l10n.money_expense_submit
                      : l10n.money_expense_save_edit,
                  full: true,
                  loading: _busy,
                  onPressed: _busy ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecurringSheet extends ConsumerStatefulWidget {
  const _RecurringSheet({required this.teacherId, this.template});

  final String teacherId;
  final RecurringExpense? template;

  @override
  ConsumerState<_RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<_RecurringSheet> {
  late String _category;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  bool _busy = false;
  bool _submitted = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _category =
        template != null && expenseCategories.contains(template.category)
        ? template.category
        : expenseCategories.first;
    _amount = TextEditingController(
      text: template == null ? '' : formatAmount(template.amount),
    );
    _note = TextEditingController(text: template?.note ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _submitted = true;
      _formError = null;
    });
    if (amountError(_amount.text) != null) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(moneyRepositoryProvider);
      final input = ExpenseInput(
        expenseDate: '',
        category: _category,
        amount: parseAmount(_amount.text)!,
        note: _blankToNull(_note.text),
      );
      final editing = widget.template;
      if (editing != null) {
        await repo.updateRecurring(widget.teacherId, editing.id, input);
      } else {
        await repo.createRecurring(widget.teacherId, input);
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        editing != null
            ? l10n.money_recurring_saved_edit
            : l10n.money_recurring_saved_new,
      );
    } on AppError catch (e) {
      if (mounted) setState(() => _formError = localizeAppError(l10n, e));
    } catch (_) {
      if (mounted) {
        setState(() => _formError = localizeAppError(l10n, AppError.unknown()));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final error = amountError(_amount.text);
    final showError = _submitted || _amount.text.trim().isNotEmpty;
    return AppSheetScaffold(
      title: widget.template == null
          ? l10n.money_recurring_new_title
          : l10n.money_recurring_edit_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField<String>(
            label: l10n.money_expense_category_label,
            value: _category,
            items: [
              for (final category in expenseCategories)
                DropdownMenuItem(
                  value: category,
                  child: Text(expenseCategoryLabel(l10n, category)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _category = value);
            },
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_recurring_amount_label,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error: showError && error != null
                ? amountErrorText(l10n, error)
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_note_optional,
            controller: _note,
            hint: l10n.money_recurring_note_placeholder,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.money_recurring_note_body,
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.money_cancel,
                  variant: AppButtonVariant.soft,
                  full: true,
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: _busy
                      ? l10n.money_expense_saving
                      : widget.template == null
                      ? l10n.money_recurring_submit
                      : l10n.money_expense_save_edit,
                  full: true,
                  loading: _busy,
                  onPressed: _busy ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClosingSheet extends ConsumerStatefulWidget {
  const _ClosingSheet({required this.teacherId, required this.summary});

  final String teacherId;
  final DaySummary summary;

  @override
  ConsumerState<_ClosingSheet> createState() => _ClosingSheetState();
}

class _ClosingSheetState extends ConsumerState<_ClosingSheet> {
  late final TextEditingController _countedCash;
  late final TextEditingController _countedElectronic;
  late final TextEditingController _note;
  bool _busy = false;
  bool _submitted = false;
  String? _formError;

  DailyClosing? get _existing => widget.summary.closing;

  @override
  void initState() {
    super.initState();
    final existing = _existing;
    _countedCash = TextEditingController(
      text: existing?.countedCash == null
          ? ''
          : formatAmount(existing!.countedCash!),
    );
    _countedElectronic = TextEditingController(
      text: existing?.countedElectronic == null
          ? formatAmount(widget.summary.electronic)
          : formatAmount(existing!.countedElectronic!),
    );
    _note = TextEditingController(text: existing?.note ?? '');
  }

  @override
  void dispose() {
    _countedCash.dispose();
    _countedElectronic.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _submitted = true;
      _formError = null;
    });
    if (amountError(_countedCash.text, allowZero: true) != null ||
        amountError(_countedElectronic.text, allowZero: true) != null) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(moneyRepositoryProvider)
          .saveClosing(
            widget.teacherId,
            DailyClosingInput(
              closingDate: widget.summary.date,
              countedCash: parseAmount(_countedCash.text)!,
              countedElectronic: parseAmount(_countedElectronic.text)!,
              note: _blankToNull(_note.text),
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop(
        _existing == null
            ? l10n.money_closing_saved_new
            : l10n.money_closing_saved_edit,
      );
    } on AppError catch (e) {
      if (mounted) setState(() => _formError = localizeAppError(l10n, e));
    } catch (_) {
      if (mounted) {
        setState(() => _formError = localizeAppError(l10n, AppError.unknown()));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _diffRow(
    BuildContext context, {
    required String label,
    required double expected,
    required String rawCounted,
  }) {
    final l10n = AppLocalizations.of(context);
    final counted = parseAmount(rawCounted);
    final valid = amountError(rawCounted, allowZero: true) == null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              '$label · ${l10n.money_cashbox_expected} '
              '${formatMoneyText(l10n, expected)}',
            ),
          ),
          const SizedBox(width: 8),
          if (valid && counted != null)
            DiffBadge(diff: counted - expected)
          else
            Flexible(
              child: Text(
                l10n.money_closing_diff_pending,
                textAlign: TextAlign.end,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final cashError = amountError(_countedCash.text, allowZero: true);
    final electronicError = amountError(
      _countedElectronic.text,
      allowZero: true,
    );
    final countedCash = parseAmount(_countedCash.text);
    final countedElectronic = parseAmount(_countedElectronic.text);
    final totalDiff =
        cashError == null &&
            electronicError == null &&
            countedCash != null &&
            countedElectronic != null
        ? diffOf(
            countedCash: countedCash,
            countedElectronic: countedElectronic,
            expectedCash: widget.summary.cash,
            expectedElectronic: widget.summary.electronic,
          ).total
        : null;
    return AppSheetScaffold(
      title: _existing == null
          ? l10n.money_cashbox_close_day
          : l10n.money_closing_edit_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _diffRow(
            context,
            label: l10n.money_cashbox_cash,
            expected: widget.summary.cash,
            rawCounted: _countedCash.text,
          ),
          _diffRow(
            context,
            label: l10n.money_closing_electronic,
            expected: widget.summary.electronic,
            rawCounted: _countedElectronic.text,
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(child: Text(l10n.money_closing_total_diff_label)),
              if (totalDiff != null)
                DiffBadge(diff: totalDiff)
              else
                Flexible(
                  child: Text(
                    l10n.money_closing_diff_pending,
                    textAlign: TextAlign.end,
                  ),
                ),
            ],
          ),
          if (widget.summary.expenses > 0) ...[
            const SizedBox(height: 10),
            Text(
              '${l10n.money_cashbox_day_expenses} '
              '${formatMoneyText(l10n, widget.summary.expenses)} — '
              '${l10n.money_closing_expenses_note_suffix}',
              style: TextStyle(color: colors.muted, height: 1.6),
            ),
          ],
          const SizedBox(height: 16),
          AppTextField(
            label: l10n.money_closing_counted_cash_label,
            controller: _countedCash,
            hint: formatAmount(widget.summary.cash),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error:
                (_submitted || _countedCash.text.trim().isNotEmpty) &&
                    cashError != null
                ? amountErrorText(l10n, cashError)
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_closing_counted_electronic_label,
            controller: _countedElectronic,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error:
                (_submitted || _countedElectronic.text.trim().isNotEmpty) &&
                    electronicError != null
                ? amountErrorText(l10n, electronicError)
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextArea(
            label: l10n.money_note_optional,
            controller: _note,
            hint: l10n.money_closing_note_placeholder,
          ),
          if (_existing != null) ...[
            const SizedBox(height: 12),
            Text(
              l10n.money_closing_edit_note,
              style: TextStyle(color: colors.muted, height: 1.6),
            ),
          ],
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.money_cancel,
                  variant: AppButtonVariant.soft,
                  full: true,
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: _busy
                      ? l10n.money_closing_saving
                      : _existing == null
                      ? l10n.money_closing_save
                      : l10n.money_closing_save_edit,
                  full: true,
                  loading: _busy,
                  onPressed: _busy ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
