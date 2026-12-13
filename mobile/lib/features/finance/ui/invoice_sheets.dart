// أوراق كتابات الفواتير — مرآة sheets.tsx في الويب عند 375px:
// إصدار شهر بخصم عام، تسجيل دفعة، خصم يدوي، إلغاء فاتورة،
// تسوية حضور، وإيصال واتساب قابل للتحرير.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/finance/data/invoices_repository.dart';
import 'package:mister/features/finance/domain/billing.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/finance/domain/payment_input.dart';
import 'package:mister/features/finance/domain/receipt_message.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

String _today() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

/// رسالة خطأ ورقة: مفاتيح ذات وسائط تُحلّ بقيم الشاشة، والباقي
/// عبر خريطة الأخطاء الموحدة — لا نص خام أبدًا.
String sheetErrorText(AppLocalizations l10n, Object error,
    {double? balance, double? total,}) {
  if (error is AppError) {
    if (error.arbKey == 'invoices_api_error_payment_exceeds_balance' &&
        balance != null) {
      return l10n.invoices_api_error_payment_exceeds_balance(
          groupThousands(balance),);
    }
    if (error.arbKey == 'invoices_api_error_discount_too_large' &&
        total != null) {
      return l10n.invoices_api_error_discount_too_large(groupThousands(total));
    }
    return localizeAppError(l10n, error);
  }
  return localizeAppError(l10n, AppError.unknown());
}

Widget _errorLine(BuildContext context, String? error) {
  if (error == null) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      error,
      style: TextStyle(
        color: Theme.of(context).colorScheme.error,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
    ),
  );
}

Widget _footer(
  BuildContext context, {
  required String submitLabel,
  required VoidCallback? onSubmit,
  bool submitting = false,
}) {
  final l10n = AppLocalizations.of(context);
  return Column(
    children: [
      const SizedBox(height: 16),
      AppButton(
        label: submitLabel,
        full: true,
        loading: submitting,
        onPressed: onSubmit,
      ),
      const SizedBox(height: 8),
      AppButton(
        label: l10n.invoices_cancel,
        full: true,
        variant: AppButtonVariant.ghost,
        onPressed: submitting ? null : () => Navigator.of(context).pop(),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// إصدار فواتير شهر — شهر + خصم عام اختياري وسببه، idempotent.
// ---------------------------------------------------------------------------

Future<void> showIssueInvoicesSheet(
  BuildContext context, {
  required String teacherId,
  String? studentId,
  String? studentName,
  VoidCallback? onDone,
}) =>
    showAppSheet<void>(
      context,
      child: _IssueSheet(
        teacherId: teacherId,
        studentId: studentId,
        studentName: studentName,
        onDone: onDone,
      ),
    );

class _IssueSheet extends ConsumerStatefulWidget {
  const _IssueSheet({
    required this.teacherId,
    this.studentId,
    this.studentName,
    this.onDone,
  });

  final String teacherId;
  final String? studentId;
  final String? studentName;
  final VoidCallback? onDone;

  @override
  ConsumerState<_IssueSheet> createState() => _IssueSheetState();
}

class _IssueSheetState extends ConsumerState<_IssueSheet> {
  final _month = TextEditingController(text: _today().substring(0, 7));
  final _discount = TextEditingController();
  final _note = TextEditingController();
  String? _formError;
  bool _submitting = false;
  ({int created, int skipped, int total})? _result;

  @override
  void dispose() {
    _month.dispose();
    _discount.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _monthLabel {
    final m = _month.text.trim();
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(m)) return m;
    return periodLabel(AppLocalizations.of(context), '$m-01');
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    final month = _month.text.trim();
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(month);
    final monthNum = match == null ? 0 : int.parse(match.group(2)!);
    if (match == null || monthNum < 1 || monthNum > 12) {
      setState(() => _formError = l10n.invoices_sheet_month_invalid);
      return;
    }
    final parsed = parseDiscountInput(_discount.text);
    if (parsed.errorKey != null) {
      setState(() => _formError = l10n.invoices_api_error_discount_invalid);
      return;
    }
    final discountError = discountInputError(parsed.value);
    if (discountError != null) {
      setState(() => _formError = l10n.invoices_api_error_discount_negative);
      return;
    }
    setState(() {
      _formError = null;
      _submitting = true;
    });
    try {
      final result = await ref.read(invoicesRepositoryProvider).generateMonth(
            widget.teacherId,
            '$month-01',
            studentId: widget.studentId,
            discount: parsed.value,
            discountNote: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _result = result;
        _submitting = false;
      });
      widget.onDone?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = sheetErrorText(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = widget.studentId != null
        ? l10n.invoices_sheet_issue_title_student(
            _monthLabel,
            widget.studentName ?? l10n.invoices_sheet_student_fallback,
          )
        : l10n.invoices_sheet_issue_title(_monthLabel);
    final result = _result;
    return AppSheetScaffold(
      title: title,
      child: result != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.receipt_long_outlined, size: 44),
                const SizedBox(height: 12),
                Text(
                  result.created > 0
                      ? l10n.invoices_sheet_issue_created(
                          result.created, _monthLabel,)
                      : widget.studentId != null
                          ? l10n.invoices_sheet_issue_none_created_student(
                              _monthLabel,
                              widget.studentName ??
                                  l10n.invoices_sheet_student_fallback,
                            )
                          : l10n.invoices_sheet_issue_none_created,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '${result.skipped > 0 ? l10n.invoices_sheet_issue_skipped(result.skipped) : ''}'
                  '${l10n.invoices_sheet_issue_safe_note}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: l10n.invoices_sheet_ok,
                  full: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: l10n.invoices_sheet_month_label,
                  controller: _month,
                  hint: 'YYYY-MM',
                  keyboardType: TextInputType.datetime,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l10n.invoices_sheet_discount_label,
                  controller: _discount,
                  hint: '0',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() => _formError = null),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l10n.invoices_sheet_discount_reason_label,
                  controller: _note,
                  hint: l10n.invoices_sheet_discount_placeholder,
                ),
                const SizedBox(height: 12),
                Text(
                  '${widget.studentId != null ? l10n.invoices_sheet_issue_hint_student : l10n.invoices_sheet_issue_hint_all} '
                  '${l10n.invoices_sheet_issue_hint_attended}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                _errorLine(context, _formError),
                _footer(
                  context,
                  submitLabel: _submitting
                      ? l10n.invoices_sheet_issuing
                      : l10n.invoices_sheet_issue_title(_monthLabel),
                  submitting: _submitting,
                  onSubmit: _month.text.trim().isEmpty ? null : _submit,
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// تسجيل دفعة — متبقٍّ + سداد سريع كامل/نصف + مبلغ وتاريخ وطريقة.
// ---------------------------------------------------------------------------

Future<void> showPaySheet(
  BuildContext context, {
  required String teacherId,
  required InvoiceListItem invoice,
  required void Function(Payment payment) onPaid,
}) =>
    showAppSheet<void>(
      context,
      child: _PaySheet(teacherId: teacherId, invoice: invoice, onPaid: onPaid),
    );

class _PaySheet extends ConsumerStatefulWidget {
  const _PaySheet({
    required this.teacherId,
    required this.invoice,
    required this.onPaid,
  });

  final String teacherId;
  final InvoiceListItem invoice;
  final void Function(Payment payment) onPaid;

  @override
  ConsumerState<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends ConsumerState<_PaySheet> {
  late final TextEditingController _amount;
  final _paidOn = TextEditingController(text: _today());
  PaymentMethod _method = PaymentMethod.cash;
  // مفتاح واحد لكل فتح ورقة (MR-D12).
  final String _idempotencyKey = newIdempotencyKey();
  String? _formError;
  bool _submitting = false;

  double get _balance =>
      widget.invoice.balance > 0 ? widget.invoice.balance : 0;
  double get _amt => double.tryParse(normalizeArabicDigits(_amount.text)) ?? 0;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: _balance == 0 ? '' : formatAmount(_balance),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _paidOn.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    final overError = _balance > 0 && (_amt * 100).round() > (_balance * 100).round()
        ? l10n.invoices_api_error_payment_exceeds_balance(
            groupThousands(_balance),)
        : null;
    final validationKey = paymentInputError(_amt, _paidOn.text.trim(), _today());
    final validationError = overError ??
        (validationKey == null
            ? null
            : sheetErrorText(
                l10n,
                AppError(kind: AppErrorKind.validation, arbKey: validationKey),
              ));
    if (validationError != null) {
      setState(() => _formError = validationError);
      return;
    }
    setState(() {
      _formError = null;
      _submitting = true;
    });
    try {
      final payment = await ref.read(invoicesRepositoryProvider).createPayment(
            widget.teacherId,
            widget.invoice.invoiceId,
            PaymentInput(
              amount: _amt,
              method: _method,
              paidOn: _paidOn.text.trim(),
              idempotencyKey: _idempotencyKey,
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onPaid(payment);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = sheetErrorText(l10n, e, balance: _balance);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final invoice = widget.invoice;
    return AppSheetScaffold(
      title: l10n.invoices_record_payment,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(invoice.studentName,
              style: Theme.of(context).textTheme.titleSmall,),
          Text(
            '${invoice.groupName} · ${periodLabel(l10n, invoice.periodMonth)} · '
            '${l10n.invoices_remaining} ${formatMoneyText(l10n, invoice.balance)} '
            '${l10n.invoices_sheet_pay_of_total(formatMoneyText(l10n, invoice.total))}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.invoices_sheet_pay_full,
                  variant: AppButtonVariant.soft,
                  onPressed: () =>
                      setState(() => _amount.text = formatAmount(_balance)),
                ),
              ),
              if (_balance >= 100) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.invoices_sheet_pay_half(
                        formatMoneyText(l10n, _balance / 2),),
                    variant: AppButtonVariant.soft,
                    onPressed: () => setState(
                        () => _amount.text = formatAmount(_balance / 2),),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.invoices_sheet_amount_label,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text(l10n.invoices_sheet_method_label,
              style: Theme.of(context).textTheme.bodySmall,),
          const SizedBox(height: 6),
          AppChipRow(
            children: [
              for (final method in PaymentMethod.values)
                AppChip(
                  label: paymentMethodLabel(l10n, method),
                  selected: _method == method,
                  onSelected: (_) => setState(() => _method = method),
                ),
            ],
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.invoices_sheet_paid_on_label,
            controller: _paidOn,
            hint: 'YYYY-MM-DD',
            keyboardType: TextInputType.datetime,
          ),
          if (_balance > 0 && (_amt * 100).round() > (_balance * 100).round())
            _errorLine(
              context,
              l10n.invoices_sheet_pay_over_warn(
                  formatMoneyText(l10n, _balance),),
            ),
          _errorLine(context, _formError),
          _footer(
            context,
            submitLabel: _submitting
                ? l10n.invoices_sheet_paying
                : l10n.invoices_sheet_pay_submit,
            submitting: _submitting,
            onSubmit: _submit,
          ),
        ],
      ),
    );
  }
}

/// مبلغ بعملة الواجهة — formatMoney في الويب.
String formatMoneyText(AppLocalizations l10n, double value) =>
    l10n.format_money_amount(groupThousands(value));

// ---------------------------------------------------------------------------
// خصم يدوي على فاتورة صادرة (MR-D128) مع تأكيد الزيادة المدفوعة.
// ---------------------------------------------------------------------------

Future<void> showDiscountSheet(
  BuildContext context, {
  required String teacherId,
  required InvoiceListItem invoice,
  required VoidCallback onDone,
}) =>
    showAppSheet<void>(
      context,
      child: _DiscountSheet(
          teacherId: teacherId, invoice: invoice, onDone: onDone,),
    );

class _DiscountSheet extends ConsumerStatefulWidget {
  const _DiscountSheet({
    required this.teacherId,
    required this.invoice,
    required this.onDone,
  });

  final String teacherId;
  final InvoiceListItem invoice;
  final VoidCallback onDone;

  @override
  ConsumerState<_DiscountSheet> createState() => _DiscountSheetState();
}

class _DiscountSheetState extends ConsumerState<_DiscountSheet> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String? _formError;
  bool _submitting = false;
  bool _overpayOk = false;

  double get _amt => double.tryParse(normalizeArabicDigits(_amount.text)) ?? 0;
  double get _overpayAfter =>
      ((widget.invoice.paid - (widget.invoice.total - _amt)) * 100).round() /
      100;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    if (!(_amt > 0)) {
      setState(() => _formError = l10n.invoices_api_error_discount_negative);
      return;
    }
    if (_reason.text.trim().isEmpty) {
      setState(() => _formError = l10n.invoices_api_error_discount_reason);
      return;
    }
    if (_overpayAfter > 0 && !_overpayOk) {
      setState(() {
        _overpayOk = true;
        _formError = l10n.invoices_discount_overpay_confirm(
            formatMoneyText(l10n, _overpayAfter),);
      });
      return;
    }
    setState(() {
      _formError = null;
      _submitting = true;
    });
    try {
      await ref.read(invoicesRepositoryProvider).addDiscount(
            widget.teacherId,
            widget.invoice.invoiceId,
            amount: _amt,
            reason: _reason.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSuccessToast(context, l10n.invoices_discount_success_toast);
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = sheetErrorText(l10n, e, total: widget.invoice.total);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSheetScaffold(
      title: l10n.invoices_discount_sheet_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.invoices_discount_sheet_hint(
                formatMoneyText(l10n, widget.invoice.total),),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.invoices_discount_amount_label,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _overpayOk = false),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.invoices_discount_reason_label,
            controller: _reason,
            hint: l10n.invoices_discount_reason_placeholder,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
          _errorLine(context, _formError),
          _footer(
            context,
            submitLabel: _submitting
                ? l10n.invoices_discount_submitting
                : _overpayOk
                    ? l10n.invoices_discount_overpay_confirm_action
                    : l10n.invoices_discount_submit,
            submitting: _submitting,
            onSubmit: (_amt > 0 && _reason.text.trim().isNotEmpty)
                ? _submit
                : null,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// إلغاء فاتورة صادرة (MR-D29) — سبب إلزامي، لا حذف أبدًا.
// ---------------------------------------------------------------------------

Future<void> showVoidInvoiceSheet(
  BuildContext context, {
  required String teacherId,
  required InvoiceListItem invoice,
  required VoidCallback onDone,
}) =>
    showAppSheet<void>(
      context,
      child: _VoidInvoiceSheet(
          teacherId: teacherId, invoice: invoice, onDone: onDone,),
    );

class _VoidInvoiceSheet extends ConsumerStatefulWidget {
  const _VoidInvoiceSheet({
    required this.teacherId,
    required this.invoice,
    required this.onDone,
  });

  final String teacherId;
  final InvoiceListItem invoice;
  final VoidCallback onDone;

  @override
  ConsumerState<_VoidInvoiceSheet> createState() => _VoidInvoiceSheetState();
}

class _VoidInvoiceSheetState extends ConsumerState<_VoidInvoiceSheet> {
  final _reason = TextEditingController();
  String? _formError;
  bool _submitting = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _reason.text.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _formError = null;
      _submitting = true;
    });
    try {
      await ref.read(invoicesRepositoryProvider).voidInvoice(
            widget.teacherId,
            widget.invoice.invoiceId,
            _reason.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSuccessToast(
          context, l10n.invoices_detail_void_invoice_success_toast,);
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = sheetErrorText(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSheetScaffold(
      title: l10n.invoices_detail_void_invoice_sheet_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.invoices_detail_void_invoice_sheet_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.invoices_detail_void_invoice_reason_label,
            controller: _reason,
            hint: l10n.invoices_detail_void_invoice_reason_placeholder,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
          _errorLine(context, _formError),
          _footer(
            context,
            submitLabel: _submitting
                ? l10n.invoices_detail_void_invoice_voiding
                : l10n.invoices_detail_void_invoice_confirm,
            submitting: _submitting,
            onSubmit: _reason.text.trim().isEmpty ? null : _submit,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// تسوية حضور — لفواتير «حسب الحضور» فقط.
// ---------------------------------------------------------------------------

Future<void> showAdjustSheet(
  BuildContext context, {
  required String teacherId,
  required InvoiceListItem invoice,
  required VoidCallback onDone,
}) =>
    showAppSheet<void>(
      context,
      child: _AdjustSheet(
          teacherId: teacherId, invoice: invoice, onDone: onDone,),
    );

class _AdjustSheet extends ConsumerStatefulWidget {
  const _AdjustSheet({
    required this.teacherId,
    required this.invoice,
    required this.onDone,
  });

  final String teacherId;
  final InvoiceListItem invoice;
  final VoidCallback onDone;

  @override
  ConsumerState<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends ConsumerState<_AdjustSheet> {
  final _reason = TextEditingController();
  List<InvoiceMonthSession>? _sessions;
  String? _loadError;
  String? _sessionId;
  String? _statusChoice;
  String? _formError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sessions = await ref
          .read(invoicesRepositoryProvider)
          .monthAttendance(widget.teacherId, widget.invoice);
      if (!mounted) return;
      setState(() => _sessions = sessions);
    } catch (e) {
      if (!mounted) return;
      setState(
          () => _loadError = sheetErrorText(AppLocalizations.of(context), e),);
    }
  }

  InvoiceMonthSession? get _selected {
    final sessions = _sessions ?? const [];
    for (final s in sessions) {
      if (s.sessionId == _sessionId) return s;
    }
    return sessions.isEmpty ? null : sessions.first;
  }

  String _statusLabel(AppLocalizations l10n, String? status) =>
      switch (status) {
        'p' => l10n.attendance_status_present,
        'l' => l10n.attendance_status_late,
        'm' => l10n.attendance_status_makeup,
        'a' => l10n.attendance_status_absent,
        _ => l10n.invoices_sheet_adjust_no_status,
      };

  Future<void> _submit() async {
    final selected = _selected;
    if (_submitting || selected == null || _reason.text.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _formError = null;
      _submitting = true;
    });
    try {
      final delta =
          await ref.read(invoicesRepositoryProvider).applyAttendanceAdjustment(
                widget.teacherId,
                widget.invoice,
                sessionId: selected.sessionId,
                sessionDate: selected.sessionDate,
                newStatus: _statusChoice ?? selected.status ?? 'p',
                reason: _reason.text.trim(),
              );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSuccessToast(
        context,
        delta == 0
            ? l10n.invoices_sheet_adjust_done_no_delta
            : l10n.invoices_sheet_adjust_done_delta(
                '${delta > 0 ? '+' : ''}${formatMoneyText(l10n, delta)}',),
      );
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = sheetErrorText(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sessions = _sessions;
    return AppSheetScaffold(
      title: l10n.invoices_sheet_adjust_title,
      child: sessions == null
          ? Text(_loadError ?? l10n.invoices_sheet_adjust_loading)
          : sessions.isEmpty
              ? Text(l10n.invoices_sheet_adjust_empty)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l10n.invoices_sheet_adjust_session_label,
                        style: Theme.of(context).textTheme.bodySmall,),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _selected?.sessionId,
                      isExpanded: true,
                      items: [
                        for (final s in sessions)
                          DropdownMenuItem(
                            value: s.sessionId,
                            child: Text(
                              '${s.sessionDate} · ${formatTimeOfDay(s.startTime)} — '
                              '${l10n.invoices_sheet_adjust_currently} '
                              '${_statusLabel(l10n, s.status)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() {
                        _sessionId = v;
                        _statusChoice = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.invoices_sheet_adjust_new_status_label,
                        style: Theme.of(context).textTheme.bodySmall,),
                    const SizedBox(height: 6),
                    AppChipRow(
                      children: [
                        for (final code in ['p', 'l', 'm', 'a'])
                          AppChip(
                            label: _statusLabel(l10n, code),
                            selected:
                                (_statusChoice ?? _selected?.status ?? 'p') ==
                                    code,
                            onSelected: (_) =>
                                setState(() => _statusChoice = code),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: l10n.invoices_sheet_adjust_reason_label,
                      controller: _reason,
                      hint: l10n.invoices_sheet_adjust_reason_placeholder,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.invoices_sheet_adjust_note,
                        style: Theme.of(context).textTheme.bodySmall,),
                    _errorLine(context, _formError),
                    _footer(
                      context,
                      submitLabel: _submitting
                          ? l10n.invoices_sheet_adjusting
                          : l10n.invoices_sheet_adjust_save,
                      submitting: _submitting,
                      onSubmit: _reason.text.trim().isEmpty ? null : _submit,
                    ),
                  ],
                ),
    );
  }
}

// ---------------------------------------------------------------------------
// إيصال واتساب — رسالة من قالب الإعدادات قابلة للتحرير ورابط حي.
// ---------------------------------------------------------------------------

Future<void> showReceiptWhatsAppSheet(
  BuildContext context, {
  required String teacherId,
  required InvoiceListItem invoice,
  required Payment payment,
  VoidCallback? onPrint,
}) =>
    showAppSheet<void>(
      context,
      child: _ReceiptWhatsAppSheet(
        teacherId: teacherId,
        invoice: invoice,
        payment: payment,
        onPrint: onPrint,
      ),
    );

class _ReceiptWhatsAppSheet extends ConsumerStatefulWidget {
  const _ReceiptWhatsAppSheet({
    required this.teacherId,
    required this.invoice,
    required this.payment,
    this.onPrint,
  });

  final String teacherId;
  final InvoiceListItem invoice;
  final Payment payment;
  final VoidCallback? onPrint;

  @override
  ConsumerState<_ReceiptWhatsAppSheet> createState() =>
      _ReceiptWhatsAppSheetState();
}

class _ReceiptWhatsAppSheetState extends ConsumerState<_ReceiptWhatsAppSheet> {
  final _message = TextEditingController();
  ReceiptContact? _contact;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    ReceiptContact contact;
    try {
      contact = await ref
          .read(invoicesRepositoryProvider)
          .receiptContact(widget.teacherId, widget.invoice.studentId);
    } catch (_) {
      contact = const ReceiptContact();
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final String guardian =
        (contact.guardianName?.trim().isNotEmpty ?? false)
            ? contact.guardianName!.trim()
            : l10n.invoices_guardian_fallback;
    setState(() {
      _contact = contact;
      _loaded = true;
      _message.text = buildReceiptMessage(
        contact.whatsappTemplate ??
            l10n.invoices_api_default_wa_template(
              '{balance}', '{guardian}', '{name}', '{paid}', '{period}',
              '{total}',
            ),
        guardian: guardian,
        name: widget.invoice.studentName,
        periodMonth: widget.invoice.periodMonth,
        paid: widget.invoice.paid,
        total: widget.invoice.total,
        balance: widget.invoice.balance,
        formatMoney: (v) => formatMoneyText(l10n, v),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final invoice = widget.invoice;
    final payment = widget.payment;
    // D145/#369: إيصال ملغاة/معكوسة لا يقول «اتسجلت» ولا يعرض محصّلًا.
    final receiptVoided = invoice.isVoided || payment.voided;
    final overpaid = overpaidOf(invoice);
    final waUrl = _loaded
        ? receiptWaUrl(
            guardianPhone: _contact?.guardianPhone,
            phone: _contact?.phone,
            message: _message.text,
          )
        : null;
    return AppSheetScaffold(
      title:
          '${l10n.invoices_sheet_receipt_title_word} ${payment.receiptNo ?? ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (receiptVoided) ...[
            Text(
              l10n.invoices_sheet_receipt_voided,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            '${l10n.invoices_sheet_receipt_student} ${invoice.studentName}',
          ),
          Text('${l10n.invoices_sheet_receipt_group} ${invoice.groupName}'),
          Text(
            '${l10n.invoices_sheet_receipt_month} '
            '${periodLabel(l10n, invoice.periodMonth)} '
            '(${invoice.periodMonth.substring(0, 7)})',
          ),
          const Divider(height: 24),
          _row(l10n.invoices_sheet_receipt_this_payment,
              formatMoneyText(l10n, receiptVoided ? 0 : payment.amount),),
          _row(l10n.invoices_sheet_receipt_invoice_total,
              formatMoneyText(l10n, invoice.total),),
          _row(l10n.invoices_sheet_receipt_total_paid,
              formatMoneyText(l10n, invoice.paid),),
          _row(
            l10n.invoices_remaining,
            overpaid > 0
                ? l10n.invoices_overpaid_by(formatMoneyText(l10n, overpaid))
                : payStateOf(invoice) == InvoicePayState.paid
                    ? l10n.invoices_paid_in_full
                    : formatMoneyText(l10n, invoice.balance),
            bold: true,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.invoices_sheet_receipt_wa_label,
            controller: _message,
            hint: l10n.invoices_sheet_receipt_wa_placeholder,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.onPrint != null) ...[
                Expanded(
                  child: AppButton(
                    label: l10n.invoices_sheet_receipt_print,
                    icon: Icons.print_outlined,
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onPrint!();
                    },
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (waUrl != null)
                Expanded(
                  child: AppButton(
                    label: l10n.invoices_sheet_receipt_send_wa,
                    icon: Icons.chat_outlined,
                    variant: AppButtonVariant.soft,
                    onPressed: () => launchUrl(
                      Uri.parse(waUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.common_close,
            full: true,
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    final style = TextStyle(fontWeight: bold ? FontWeight.w700 : null);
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
