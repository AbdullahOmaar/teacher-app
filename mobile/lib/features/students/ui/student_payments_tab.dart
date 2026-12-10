import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/features/students/ui/student_detail_tabs_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

// تبويب المدفوعات في ملف الطالب (المرجع §3.4) — مرآة
// StudentPaymentsTab في الويب: ملخص المستحق، زر إصدار فواتير الشهر
// لهذا الطالب (شيت الويب بشهر وخصم وسبب)، بطاقات فواتيره، وسجل
// دفعاته بأرقام الإيصالات. للمالك فقط.

String _money(AppLocalizations l10n, double value) =>
    l10n.format_money_amount(formatAmount(value));

String _periodYm(String periodMonth) =>
    periodMonth.length >= 7 ? periodMonth.substring(0, 7) : periodMonth;

class StudentPaymentsTab extends ConsumerWidget {
  const StudentPaymentsTab({
    required this.studentId,
    required this.studentName,
    super.key,
  });

  final String studentId;
  final String studentName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = studentPaymentsTabProvider(studentId);
    final state = ref.watch(provider);
    return switch (state) {
      UiLoading<StudentPaymentsData>() ||
      UiInitial<StudentPaymentsData>() =>
        const LoadingState(),
      UiError<StudentPaymentsData>(:final error) => ErrorState(
          message: localizeAppError(l10n, error),
          onRetry: ref.read(provider.notifier).load,
        ),
      UiData<StudentPaymentsData>(:final value) => !value.isOwner
          ? EmptyState(
              icon: Icons.lock_outline,
              title: l10n.students_detail_pay_owner_only_title,
              hint: l10n.students_detail_pay_owner_only_hint,
            )
          : _body(context, ref, l10n, value),
    };
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    StudentPaymentsData data,
  ) {
    final colors = context.appColors;
    final summary = data.summary;
    final now = DateTime.now();
    final currentMonth =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (summary.dueTotal > 0)
                Text.rich(
                  TextSpan(
                    text: '${l10n.invoices_student_pay_due_label} ',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(
                        text: _money(l10n, summary.dueTotal),
                        style: TextStyle(color: colors.warnText),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  children: [
                    Text(
                      l10n.invoices_student_pay_no_dues,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.okText,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.check, size: 18, color: colors.okText),
                  ],
                ),
              const SizedBox(height: 2),
              Text(
                '${summary.dueCount > 0 ? l10n.invoices_student_pay_due_count_line(summary.dueCount) : ''}'
                '${l10n.invoices_student_pay_total_paid(_money(l10n, summary.totalPaid))}',
                style: TextStyle(fontSize: 13.5, color: colors.muted),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.invoices_student_pay_issue(
                  periodLabel(l10n, currentMonth),
                ),
                icon: Icons.receipt_long_outlined,
                full: true,
                onPressed: () => showAppSheet<void>(
                  context,
                  child: _IssueInvoicesSheet(
                    studentId: studentId,
                    studentName: studentName,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.invoices_student_pay_issue_note,
                style: TextStyle(fontSize: 12, color: colors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.invoices_student_pay_invoices_title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (data.invoices.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: l10n.invoices_student_pay_no_invoices_title,
              hint: l10n.invoices_student_pay_no_invoices_hint,
            ),
          )
        else
          for (final inv in data.invoices) ...[
            _invoiceCard(context, l10n, colors, inv),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 4),
        Text(
          l10n.invoices_student_pay_payments_title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (data.payments.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.payments_outlined,
              title: l10n.invoices_student_pay_no_payments_title,
              hint: l10n.invoices_student_pay_no_payments_hint,
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < data.payments.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: colors.border),
                  _paymentRow(context, l10n, colors, data, data.payments[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _invoiceCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    InvoiceListItem inv,
  ) {
    final overpaid = overpaidOf(inv);
    final state = payStateOf(inv);
    final (badgeLabel, badgeTone) = overpaid > 0
        ? (
            l10n.invoices_overpaid_by(_money(l10n, overpaid)),
            AppBadgeTone.warn,
          )
        : switch (state) {
            InvoicePayState.paid => (l10n.common_paid, AppBadgeTone.ok),
            InvoicePayState.partial => (
                l10n.invoices_badge_partial(_money(l10n, inv.balance)),
                AppBadgeTone.primary,
              ),
            InvoicePayState.due => (
                l10n.common_remaining(_money(l10n, inv.balance)),
                AppBadgeTone.warn,
              ),
          };
    return AppCard(
      onTap: () => context.push('/invoices/${inv.invoiceId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: '${periodLabel(l10n, inv.periodMonth)} ',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(
                        text: _periodYm(inv.periodMonth),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AppBadge(label: badgeLabel, tone: badgeTone),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${inv.groupName} · ${l10n.invoices_row_total(_money(l10n, inv.total))}'
            '${inv.paid > 0 ? ' · ${l10n.invoices_row_paid_part(_money(l10n, inv.paid))}' : ''}',
            style: TextStyle(fontSize: 13.5, color: colors.muted),
          ),
        ],
      ),
    );
  }

  Widget _paymentRow(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    StudentPaymentsData data,
    Payment payment,
  ) {
    final inv = data.invoiceById(payment.invoiceId);
    return InkWell(
      onTap: () => context.push('/invoices/${payment.invoiceId}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  _money(l10n, payment.amount),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: payment.amount < 0 ? colors.badText : colors.okText,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    inv == null
                        ? ''
                        : '${periodLabel(l10n, inv.periodMonth)} · ${inv.groupName}',
                    style: TextStyle(fontSize: 13.5, color: colors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${payment.paidOn} · ${paymentMethodLabel(l10n, payment.method)} · '
              '${l10n.invoices_receipt_word} ${payment.receiptNo ?? '—'}'
              '${payment.voided ? ' · ${l10n.invoices_detail_voided_badge}' : ''}'
              '${payment.reversesPaymentId != null ? ' · ${l10n.invoices_detail_reversal_badge}' : ''}',
              style: TextStyle(fontSize: 13.5, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// شيت إصدار فواتير طالب — مرآة IssueInvoicesSheet (نسخة الطالب):
/// شهر + خصم اختياري + سبب، حارس إرسال مزدوج، ونتيجة داخل الشيت.
class _IssueInvoicesSheet extends ConsumerStatefulWidget {
  const _IssueInvoicesSheet({
    required this.studentId,
    required this.studentName,
  });

  final String studentId;
  final String studentName;

  @override
  ConsumerState<_IssueInvoicesSheet> createState() =>
      _IssueInvoicesSheetState();
}

class _IssueInvoicesSheetState extends ConsumerState<_IssueInvoicesSheet> {
  late final TextEditingController _month;
  final _discount = TextEditingController();
  final _note = TextEditingController();
  String? _formError;
  bool _submitting = false;
  ({int created, int skipped})? _result;
  String _resultMonthLabel = '';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = TextEditingController(
      text: '${now.year}-${now.month.toString().padLeft(2, '0')}',
    );
  }

  @override
  void dispose() {
    _month.dispose();
    _discount.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _monthLabel {
    final parts = _month.text.trim().split('-');
    if (parts.length != 2) return '';
    final l10n = AppLocalizations.of(context);
    return periodLabel(l10n, '${parts[0]}-${parts[1]}-01');
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    // حارس الشهر (D142 في الويب): YYYY-MM بشهر 1..12.
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(_month.text.trim());
    final monthNum = match == null ? 0 : int.parse(match.group(2)!);
    if (match == null || monthNum < 1 || monthNum > 12) {
      setState(() => _formError = l10n.invoices_sheet_month_invalid);
      return;
    }
    // قراءة الخصم (MR-D110): نص غير رقمي خطأ صريح لا صفر صامت.
    final discountText = _discount.text.trim();
    var discount = 0.0;
    if (discountText.isNotEmpty) {
      final parsed = double.tryParse(discountText);
      if (parsed == null || !parsed.isFinite) {
        setState(
          () => _formError = l10n.invoices_api_error_discount_invalid,
        );
        return;
      }
      discount = parsed;
    }
    if (discount < 0) {
      setState(() => _formError = l10n.invoices_api_error_discount_negative);
      return;
    }
    setState(() {
      _formError = null;
      _submitting = true;
    });
    final monthLabel = _monthLabel;
    final outcome = await ref
        .read(studentPaymentsTabProvider(widget.studentId).notifier)
        .issueInvoices(
          periodMonth: '${_month.text.trim()}-01',
          discount: discount,
          discountNote: _note.text.trim().isEmpty ? null : _note.text.trim(),
        );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (outcome.error != null) {
        _formError = localizeAppError(l10n, outcome.error!);
      } else {
        _result = outcome.result;
        _resultMonthLabel = monthLabel;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final result = _result;
    return AppSheetScaffold(
      title: l10n.invoices_sheet_issue_title_student(
        _monthLabel,
        widget.studentName,
      ),
      child: result != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: colors.soft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.receipt_long_outlined,
                      size: 28,
                      color: colors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  result.created > 0
                      ? l10n.invoices_sheet_issue_created(
                          result.created,
                          _resultMonthLabel,
                        )
                      : l10n.invoices_sheet_issue_none_created_student(
                          _resultMonthLabel,
                          widget.studentName,
                        ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${result.skipped > 0 ? l10n.invoices_sheet_issue_skipped(result.skipped) : ''}'
                  '${l10n.invoices_sheet_issue_safe_note}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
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
                  '${l10n.invoices_sheet_issue_hint_student} '
                  '${l10n.invoices_sheet_issue_hint_attended}',
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
                ),
                if (_formError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _formError!,
                    style: TextStyle(fontSize: 13.5, color: colors.badText),
                  ),
                ],
                const SizedBox(height: 16),
                AppButton(
                  label: _submitting
                      ? l10n.invoices_sheet_issuing
                      : l10n.invoices_sheet_issue_title(_monthLabel),
                  full: true,
                  loading: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: l10n.invoices_cancel,
                  variant: AppButtonVariant.ghost,
                  full: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
    );
  }
}
