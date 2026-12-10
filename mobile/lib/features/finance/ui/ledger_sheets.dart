// أوراق دفتر السنتر — مرآة ledgerSheets.tsx في الويب: محرر بنود
// مشترك + شراء/بيع/دفعة مورد/تحصيل/مورد بنفس التحقق والتوستات.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/phone/egyptian_phone.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

Future<String?> showPurchaseSheet(
  BuildContext context, {
  required String teacherId,
  required String today,
  required List<Supplier> suppliers,
}) => showAppSheet<String>(
  context,
  child: _PurchaseSheet(
    teacherId: teacherId,
    today: today,
    suppliers: suppliers,
  ),
);

Future<String?> showSaleSheet(
  BuildContext context, {
  required String teacherId,
  required String today,
  required List<Student> students,
}) => showAppSheet<String>(
  context,
  child: _SaleSheet(teacherId: teacherId, today: today, students: students),
);

Future<String?> showPurchasePaymentSheet(
  BuildContext context, {
  required String teacherId,
  required String today,
  required PurchaseListItem purchase,
}) => showAppSheet<String>(
  context,
  child: _PurchasePaymentSheet(
    teacherId: teacherId,
    today: today,
    purchase: purchase,
  ),
);

Future<String?> showSaleCollectSheet(
  BuildContext context, {
  required SaleListItem sale,
}) => showAppSheet<String>(context, child: _SaleCollectSheet(sale: sale));

Future<String?> showSupplierSheet(
  BuildContext context, {
  required String teacherId,
  Supplier? supplier,
}) => showAppSheet<String>(
  context,
  child: _SupplierSheet(teacherId: teacherId, supplier: supplier),
);

String? _blankToNull(String value) =>
    value.trim().isEmpty ? null : value.trim();

String _linesErrorText(AppLocalizations l10n, LinesErrorKind kind) =>
    switch (kind) {
      LinesErrorKind.empty => l10n.money_ledger_lines_empty,
      LinesErrorKind.description => l10n.money_ledger_lines_desc,
      LinesErrorKind.quantity => l10n.money_ledger_lines_qty,
      LinesErrorKind.price => l10n.money_ledger_lines_price,
      LinesErrorKind.priceRequired => l10n.money_ledger_lines_price_required,
    };

class _LineControllers {
  _LineControllers()
    : description = TextEditingController(),
      quantity = TextEditingController(text: '1'),
      unitPrice = TextEditingController();

  final TextEditingController description;
  final TextEditingController quantity;
  final TextEditingController unitPrice;

  LedgerLine get line => LedgerLine(
    description: description.text,
    quantity: parseAmount(quantity.text) ?? 0,
    unitPrice: parseAmount(unitPrice.text) ?? 0,
  );

  void dispose() {
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
  }
}

class _LinesEditor extends StatefulWidget {
  const _LinesEditor({required this.onChanged});

  final ValueChanged<List<LedgerLine>> onChanged;

  @override
  State<_LinesEditor> createState() => _LinesEditorState();
}

class _LinesEditorState extends State<_LinesEditor> {
  final List<_LineControllers> _rows = [_LineControllers()];

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _notify() => widget.onChanged([for (final row in _rows) row.line]);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lines = [for (final row in _rows) row.line];
    final error = linesError(lines);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.money_ledger_lines,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < _rows.length; i++) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: AppTextField(
                  label: l10n.money_ledger_line_desc,
                  controller: _rows[i].description,
                  onChanged: (_) {
                    setState(() {});
                    _notify();
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: l10n.money_ledger_remove_line,
                icon: const Icon(Icons.delete_outline),
                onPressed: _rows.length == 1
                    ? null
                    : () {
                        setState(() => _rows.removeAt(i).dispose());
                        _notify();
                      },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: l10n.money_ledger_line_qty,
                  controller: _rows[i].quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _notify();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppTextField(
                  label: l10n.money_ledger_line_price,
                  controller: _rows[i].unitPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _notify();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.money_ledger_add_line,
            variant: AppButtonVariant.soft,
            icon: Icons.add,
            onPressed: () {
              setState(() => _rows.add(_LineControllers()));
              _notify();
            },
          ),
        ),
        if (error != null) FieldError(message: _linesErrorText(l10n, error)),
        const SizedBox(height: 10),
        MoneyAmountRow(
          label: l10n.money_ledger_total,
          amount: linesTotal(lines),
          bold: true,
        ),
      ],
    );
  }
}

class _SheetActions extends StatelessWidget {
  const _SheetActions({
    required this.submitLabel,
    required this.busy,
    required this.onSubmit,
  });

  final String submitLabel;
  final bool busy;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: AppButton(
            label: l10n.money_cancel,
            variant: AppButtonVariant.soft,
            full: true,
            onPressed: busy ? null : () => Navigator.of(context).pop(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: AppButton(
            label: busy ? l10n.money_ledger_saving : submitLabel,
            full: true,
            loading: busy,
            onPressed: busy ? null : onSubmit,
          ),
        ),
      ],
    );
  }
}

class _PurchaseSheet extends ConsumerStatefulWidget {
  const _PurchaseSheet({
    required this.teacherId,
    required this.today,
    required this.suppliers,
  });

  final String teacherId;
  final String today;
  final List<Supplier> suppliers;

  @override
  ConsumerState<_PurchaseSheet> createState() => _PurchaseSheetState();
}

class _PurchaseSheetState extends ConsumerState<_PurchaseSheet> {
  String _supplierId = '';
  late String _date;
  List<LedgerLine> _lines = const [
    LedgerLine(description: '', quantity: 1, unitPrice: 0),
  ];
  final TextEditingController _note = TextEditingController();
  bool _busy = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _date = widget.today;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      await ref
          .read(moneyRepositoryProvider)
          .createPurchase(
            widget.teacherId,
            PurchaseInput(
              supplierId: _supplierId.isEmpty ? null : _supplierId,
              purchaseDate: _date,
              note: _blankToNull(_note.text),
              lines: _lines,
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop(l10n.money_ledger_saved_purchase);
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
    final valid = linesError(_lines) == null && _date.isNotEmpty;
    return AppSheetScaffold(
      title: l10n.money_ledger_new_purchase_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField<String>(
            label: l10n.money_ledger_supplier,
            value: _supplierId,
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(l10n.money_ledger_no_supplier),
              ),
              for (final supplier in widget.suppliers)
                DropdownMenuItem(
                  value: supplier.id,
                  child: Text(supplier.name),
                ),
            ],
            onChanged: (value) => setState(() => _supplierId = value ?? ''),
          ),
          const SizedBox(height: 14),
          MoneyDateField(
            label: l10n.money_ledger_date,
            value: _date,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 16),
          _LinesEditor(onChanged: (lines) => setState(() => _lines = lines)),
          const SizedBox(height: 14),
          AppTextArea(label: l10n.money_note_optional, controller: _note),
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          _SheetActions(
            submitLabel: l10n.money_ledger_submit_purchase,
            busy: _busy,
            onSubmit: valid ? _save : null,
          ),
        ],
      ),
    );
  }
}

class _SaleSheet extends ConsumerStatefulWidget {
  const _SaleSheet({
    required this.teacherId,
    required this.today,
    required this.students,
  });

  final String teacherId;
  final String today;
  final List<Student> students;

  @override
  ConsumerState<_SaleSheet> createState() => _SaleSheetState();
}

class _SaleSheetState extends ConsumerState<_SaleSheet> {
  String _studentId = '';
  late String _date;
  List<LedgerLine> _lines = const [
    LedgerLine(description: '', quantity: 1, unitPrice: 0),
  ];
  final TextEditingController _buyerName = TextEditingController();
  final TextEditingController _amountPaid = TextEditingController(text: '0');
  final TextEditingController _note = TextEditingController();
  bool _busy = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _date = widget.today;
  }

  @override
  void dispose() {
    _buyerName.dispose();
    _amountPaid.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      await ref
          .read(moneyRepositoryProvider)
          .createSale(
            widget.teacherId,
            SaleInput(
              studentId: _studentId.isEmpty ? null : _studentId,
              buyerName: _studentId.isEmpty
                  ? _blankToNull(_buyerName.text)
                  : null,
              saleDate: _date,
              amountPaid: parseAmount(_amountPaid.text) ?? 0,
              note: _blankToNull(_note.text),
              lines: _lines,
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop(l10n.money_ledger_saved_sale);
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
    final total = linesTotal(_lines);
    final paidRaw = _amountPaid.text.trim();
    final paid = paidRaw.isEmpty ? 0.0 : parseAmount(paidRaw);
    final paidError = paid == null
        ? l10n.money_amount_invalid
        : switch (salePaymentError(total, paid)) {
            SalePaymentErrorKind.negative => l10n.money_ledger_paid_negative,
            SalePaymentErrorKind.exceeds => l10n.money_ledger_paid_exceeds,
            null => null,
          };
    final valid = linesError(_lines) == null && paidError == null;
    return AppSheetScaffold(
      title: l10n.money_ledger_new_sale_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField<String>(
            label: l10n.money_ledger_buyer_student,
            value: _studentId,
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(l10n.money_ledger_buyer_free),
              ),
              for (final student in widget.students)
                DropdownMenuItem(value: student.id, child: Text(student.name)),
            ],
            onChanged: (value) => setState(() => _studentId = value ?? ''),
          ),
          if (_studentId.isEmpty) ...[
            const SizedBox(height: 14),
            AppTextField(
              label: l10n.money_ledger_buyer_name,
              controller: _buyerName,
            ),
          ],
          const SizedBox(height: 14),
          MoneyDateField(
            label: l10n.money_ledger_date,
            value: _date,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 16),
          _LinesEditor(onChanged: (lines) => setState(() => _lines = lines)),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_ledger_amount_paid_now,
            controller: _amountPaid,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error: paidError,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextArea(label: l10n.money_note_optional, controller: _note),
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          _SheetActions(
            submitLabel: l10n.money_ledger_submit_sale,
            busy: _busy,
            onSubmit: valid ? _save : null,
          ),
        ],
      ),
    );
  }
}

class _PurchasePaymentSheet extends ConsumerStatefulWidget {
  const _PurchasePaymentSheet({
    required this.teacherId,
    required this.today,
    required this.purchase,
  });

  final String teacherId;
  final String today;
  final PurchaseListItem purchase;

  @override
  ConsumerState<_PurchasePaymentSheet> createState() =>
      _PurchasePaymentSheetState();
}

class _PurchasePaymentSheetState extends ConsumerState<_PurchasePaymentSheet> {
  late final TextEditingController _amount;
  PaymentMethod _method = PaymentMethod.cash;
  late String _date;
  final TextEditingController _note = TextEditingController();
  bool _busy = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: widget.purchase.remaining > 0
          ? formatAmount(widget.purchase.remaining)
          : '',
    );
    _date = widget.today;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _amountError(AppLocalizations l10n) {
    final raw = _amount.text.trim();
    if (raw.isEmpty) return l10n.money_amount_required;
    final value = parseAmount(raw);
    if (value == null) return l10n.money_amount_invalid;
    if (value.abs() > maxMoneyAmount) return l10n.money_amount_too_large;
    return null;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      await ref
          .read(moneyRepositoryProvider)
          .recordPurchasePayment(
            widget.teacherId,
            widget.purchase.id,
            amount: parseAmount(_amount.text)!,
            method: paymentMethodToDb(_method),
            paidOn: _date,
            note: _blankToNull(_note.text),
          );
      if (!mounted) return;
      Navigator.of(context).pop(l10n.money_ledger_payment_saved);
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
    final amount = parseAmount(_amount.text);
    final valid =
        _amountError(l10n) == null &&
        amount != null &&
        amount != 0 &&
        _date.isNotEmpty;
    return AppSheetScaffold(
      title: l10n.money_ledger_payment_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.money_ledger_payment_summary(
              formatMoneyText(l10n, widget.purchase.paid),
              formatMoneyText(l10n, widget.purchase.remaining),
              formatMoneyText(l10n, widget.purchase.total),
            ),
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_ledger_payment_amount,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            error: _amount.text.trim().isEmpty ? null : _amountError(l10n),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.money_ledger_payment_reversal_hint,
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
          const SizedBox(height: 14),
          AppSelectField<PaymentMethod>(
            label: l10n.money_ledger_payment_method,
            value: _method,
            items: [
              for (final method in PaymentMethod.values)
                DropdownMenuItem(
                  value: method,
                  child: Text(paymentMethodLabel(l10n, method)),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _method = value);
            },
          ),
          const SizedBox(height: 14),
          MoneyDateField(
            label: l10n.money_ledger_date,
            value: _date,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 14),
          AppTextArea(label: l10n.money_note_optional, controller: _note),
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          _SheetActions(
            submitLabel: l10n.money_ledger_submit_payment,
            busy: _busy,
            onSubmit: valid ? _save : null,
          ),
        ],
      ),
    );
  }
}

class _SaleCollectSheet extends ConsumerStatefulWidget {
  const _SaleCollectSheet({required this.sale});

  final SaleListItem sale;

  @override
  ConsumerState<_SaleCollectSheet> createState() => _SaleCollectSheetState();
}

class _SaleCollectSheetState extends ConsumerState<_SaleCollectSheet> {
  late final TextEditingController _amount;
  bool _busy = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: widget.sale.remaining > 0
          ? formatAmount(widget.sale.remaining)
          : '',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(double newPaid) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      await ref
          .read(moneyRepositoryProvider)
          .updateSaleCollected(widget.sale.id, round2(newPaid));
      if (!mounted) return;
      Navigator.of(context).pop(l10n.money_ledger_collected_saved);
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
    final extra = parseAmount(_amount.text);
    final newPaid = extra == null ? null : widget.sale.paid + extra;
    final error = _amount.text.trim().isEmpty
        ? null
        : extra == null
        ? l10n.money_amount_invalid
        : extra <= 0
        ? l10n.money_amount_must_be_positive
        : switch (salePaymentError(widget.sale.total, newPaid!)) {
            SalePaymentErrorKind.negative => l10n.money_ledger_paid_negative,
            SalePaymentErrorKind.exceeds => l10n.money_ledger_paid_exceeds,
            null => null,
          };
    final valid = extra != null && extra > 0 && error == null;
    return AppSheetScaffold(
      title: l10n.money_ledger_collect_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.money_ledger_payment_summary(
              formatMoneyText(l10n, widget.sale.paid),
              formatMoneyText(l10n, widget.sale.remaining),
              formatMoneyText(l10n, widget.sale.total),
            ),
            style: TextStyle(color: colors.muted, height: 1.6),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_ledger_collect_amount,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            error: error,
            onChanged: (_) => setState(() {}),
          ),
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          _SheetActions(
            submitLabel: l10n.money_ledger_submit_collect,
            busy: _busy,
            onSubmit: valid ? () => _save(newPaid!) : null,
          ),
        ],
      ),
    );
  }
}

class _SupplierSheet extends ConsumerStatefulWidget {
  const _SupplierSheet({required this.teacherId, this.supplier});

  final String teacherId;
  final Supplier? supplier;

  @override
  ConsumerState<_SupplierSheet> createState() => _SupplierSheetState();
}

class _SupplierSheetState extends ConsumerState<_SupplierSheet> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _note;
  bool _busy = false;
  bool _submitted = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.supplier?.name ?? '');
    _phone = TextEditingController(text: widget.supplier?.phone ?? '');
    _note = TextEditingController(text: widget.supplier?.note ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _submitted = true;
      _formError = null;
    });
    final name = _name.text.trim();
    final phoneRaw = _phone.text.trim();
    final phone = phoneRaw.isEmpty ? null : validateEgyptianMobile(phoneRaw);
    if (name.isEmpty || (phoneRaw.isNotEmpty && phone == null)) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(moneyRepositoryProvider);
      final editing = widget.supplier;
      if (editing != null) {
        await repo.updateSupplier(
          editing.id,
          name: name,
          phone: phone,
          note: _blankToNull(_note.text),
        );
      } else {
        await repo.createSupplier(
          widget.teacherId,
          name: name,
          phone: phone,
          note: _blankToNull(_note.text),
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(l10n.money_ledger_saved_supplier);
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
    final phoneRaw = _phone.text.trim();
    final phoneInvalid =
        phoneRaw.isNotEmpty && validateEgyptianMobile(phoneRaw) == null;
    return AppSheetScaffold(
      title: widget.supplier == null
          ? l10n.money_ledger_supplier_new_title
          : l10n.money_ledger_supplier_edit_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: l10n.money_ledger_supplier_name,
            controller: _name,
            error: _submitted && _name.text.trim().isEmpty
                ? l10n.money_ledger_supplier_name_required
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l10n.money_ledger_supplier_phone,
            controller: _phone,
            keyboardType: TextInputType.phone,
            error: phoneInvalid
                ? l10n.money_ledger_supplier_phone_invalid
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          AppTextArea(label: l10n.money_note_optional, controller: _note),
          if (_formError != null) FormError(message: _formError!),
          const SizedBox(height: 16),
          _SheetActions(
            submitLabel: l10n.money_ledger_submit_supplier,
            busy: _busy,
            onSubmit: _save,
          ),
        ],
      ),
    );
  }
}
