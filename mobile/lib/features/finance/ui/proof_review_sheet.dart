// شيت مراجعة إثبات دفع — مرآة `ReviewProofSheet` في الويب حرفيًا:
// صورة الإثبات + بيانات الادعاء + زر القراءة التلقائية (الاستخراج
// يعبّئ الحقول — اقتراح يراجعه المدرس، لا حفظ صامت أبدًا) + اختيار
// الفاتورة المستحقة + المبلغ/الطريقة المعتمدان + الرفض بسبب اختياري.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';
import 'package:mister/features/finance/ui/payment_method_label.dart';
import 'package:mister/features/finance/ui/proof_review_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يفتح شيت المراجعة لإثبات معلّق. `onDone` بعد اعتماد/رفض ناجح
/// (القائمة الأم تحدّث نفسها).
Future<void> showProofReviewSheet(
  BuildContext context, {
  required PendingProofItem proof,
  required VoidCallback onDone,
}) {
  return showAppSheet<void>(
    context,
    child: ProofReviewSheet(proof: proof, onDone: onDone),
  );
}

class ProofReviewSheet extends ConsumerStatefulWidget {
  const ProofReviewSheet({required this.proof, required this.onDone, super.key});

  final PendingProofItem proof;
  final VoidCallback onDone;

  @override
  ConsumerState<ProofReviewSheet> createState() => _ProofReviewSheetState();
}

class _ProofReviewSheetState extends ConsumerState<ProofReviewSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _reason;
  PaymentMethod _method = PaymentMethod.cash;
  String? _invoiceChoice;
  String? _paidOn;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: widget.proof.amount == null
          ? ''
          : formatAmount(widget.proof.amount!),
    );
    _reason = TextEditingController();
    _method = paymentMethodOrNull(widget.proof.method) ?? PaymentMethod.cash;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(proofReviewViewModelProvider.notifier).init(widget.proof);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  InvoiceListItem? _selectedInvoice(List<InvoiceListItem> due) {
    for (final invoice in due) {
      if (invoice.invoiceId == (_invoiceChoice ?? widget.proof.invoiceId)) {
        return invoice;
      }
    }
    return due.isEmpty ? null : due.first;
  }

  void _fillFromExtraction(ExtractOk ok) {
    final extraction = ok.extraction;
    if (extraction.amount != null) {
      _amount.text = formatAmount(extraction.amount!);
    }
    if (extraction.method != null) _method = extraction.method!;
    if (extraction.paidOn != null) _paidOn = extraction.paidOn;
    setState(() {});
  }

  String _noticeText(AppLocalizations l10n, String arbKey) => switch (arbKey) {
        'payment_proofs_extract_unavailable' =>
          l10n.payment_proofs_extract_unavailable,
        'payment_proofs_extract_no_key' => l10n.payment_proofs_extract_no_key,
        _ => l10n.payment_proofs_extract_failed,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final state = ref.watch(proofReviewViewModelProvider);
    final vm = ref.read(proofReviewViewModelProvider.notifier);
    final proof = widget.proof;

    ref.listen(proofReviewViewModelProvider, (prev, next) {
      final phase = next.extractPhase;
      if (phase is ExtractDone && prev?.extractPhase is! ExtractDone) {
        _fillFromExtraction(phase.result);
      }
      if (next.approvedReceiptNo != null &&
          prev?.approvedReceiptNo == null) {
        showAppToast(
          context,
          l10n.payment_proofs_approve_success_toast(next.approvedReceiptNo!),
        );
        widget.onDone();
        Navigator.of(context).pop();
      }
      if (next.rejected && !(prev?.rejected ?? false)) {
        showAppToast(context, l10n.payment_proofs_reject_success_toast);
        widget.onDone();
        Navigator.of(context).pop();
      }
    });

    final due = state.dueInvoices;
    final selected = _selectedInvoice(due);
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final busy = state.busy;
    final extract = state.extractPhase;

    return AppSheetScaffold(
      title: l10n.payment_proofs_review_sheet_title(proof.studentName),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // صورة الإثبات (رابط موقّع) — فشلها تلميح مصمم لا كسر.
          if (state.imageFailed)
            Text(
              l10n.payment_proofs_image_error_hint,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else if (state.imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                state.imageUrl!,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) =>
                    progress == null
                        ? child
                        : Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              l10n.payment_proofs_image_loading_aria,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                errorBuilder: (_, __, ___) => Text(
                  l10n.payment_proofs_image_error_hint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          const SizedBox(height: 12),
          // سطر الادعاء كما في الويب.
          Text(
            '${l10n.payment_proofs_claim_prefix} '
            '${proof.amount == null ? '—' : formatAmount(proof.amount!)}'
            '${proof.method == null ? '' : ' · ${paymentMethodLabel(l10n, paymentMethodOrNull(proof.method) ?? PaymentMethod.cash)}'}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (proof.uploadedAt != null)
            Text(
              '${l10n.payment_proofs_claim_uploaded} '
              '${formatFullDate(l10n, proof.uploadedAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 12),
          // القراءة التلقائية (Extract-1): تعبئة اقتراحية فقط.
          AppButton(
            label: extract is ExtractRunning
                ? l10n.payment_proofs_extracting
                : l10n.payment_proofs_extract_action,
            icon: Icons.document_scanner_outlined,
            variant: AppButtonVariant.soft,
            loading: extract is ExtractRunning,
            onPressed: busy || extract is ExtractRunning
                ? null
                : () => vm.runExtract(proof.id),
          ),
          if (extract is ExtractNotice) ...[
            const SizedBox(height: 8),
            Text(
              _noticeText(l10n, extract.arbKey),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (extract is ExtractDone)
            _ExtractResultCard(result: extract.result),
          const SizedBox(height: 16),
          // الفاتورة المستحقة.
          AppField(
            label: l10n.payment_proofs_invoice_field_label,
            child: state.loading
                ? Text(
                    l10n.payment_proofs_loading_invoices,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : due.isEmpty
                    ? Text(
                        l10n.payment_proofs_no_due_invoices_warn,
                        style: TextStyle(color: colors.warnText),
                      )
                    : Column(
                        children: [
                          for (final invoice in due)
                            RadioListTile<String>(
                              value: invoice.invoiceId,
                              groupValue: selected?.invoiceId,
                              onChanged: busy
                                  ? null
                                  : (value) =>
                                      setState(() => _invoiceChoice = value),
                              title: Text(
                                '${invoice.groupName} · '
                                '${periodLabel(l10n, invoice.periodMonth)}',
                              ),
                              subtitle: Text(
                                '${l10n.payment_proofs_option_remaining} '
                                '${formatAmount(invoice.balance)}',
                              ),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                        ],
                      ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.payment_proofs_amount_field_label,
            controller: _amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.payment_proofs_method_field_label,
            child: AppChipRow(
              children: [
                for (final method in PaymentMethod.values)
                  AppChip(
                    label: paymentMethodLabel(l10n, method),
                    selected: _method == method,
                    onSelected: (_) {
                      if (!busy) setState(() => _method = method);
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.payment_proofs_reject_reason_label,
            controller: _reason,
            hint: l10n.payment_proofs_reject_reason_placeholder,
          ),
          if (state.errorKey != null) ...[
            const SizedBox(height: 12),
            FormError(
              message: localizeAppError(
                l10n,
                AppError(kind: AppErrorKind.validation, arbKey: state.errorKey!),
              ),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(
            label: busy
                ? l10n.payment_proofs_approving
                : l10n.payment_proofs_approve_action,
            full: true,
            loading: busy,
            onPressed: busy || selected == null || amount <= 0
                ? null
                : () => vm.approve(
                      proof,
                      ApproveProofInput(
                        invoiceId: selected.invoiceId,
                        amount: amount,
                        method: paymentMethodToDb(_method),
                        paidOn: _paidOn,
                      ),
                    ),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: busy
                ? l10n.payment_proofs_rejecting
                : l10n.payment_proofs_reject_action,
            variant: AppButtonVariant.danger,
            full: true,
            loading: busy,
            onPressed: busy
                ? null
                : () => vm.reject(
                      proof,
                      reason: _reason.text.trim().isEmpty
                          ? null
                          : _reason.text.trim(),
                    ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة نتيجة الاستخراج الناجح — القيم المقروءة + شارات المطابقة
/// بالمدّعى + سطر الثقة (مرآة الويب؛ وعند فراغ القراءة: نص «لا شيء»).
class _ExtractResultCard extends StatelessWidget {
  const _ExtractResultCard({required this.result});

  final ExtractOk result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final extraction = result.extraction;
    final comparison = result.comparison;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.payment_proofs_extract_title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.payment_proofs_extract_hint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (extraction.isEmpty)
            Text(
              l10n.payment_proofs_extract_nothing,
              style: Theme.of(context).textTheme.bodyMedium,
            )
          else ...[
            if (extraction.amount != null)
              _ExtractRow(
                label: l10n.payment_proofs_extract_amount_label,
                value: formatAmount(extraction.amount!),
                match: comparison.amountMatch,
              ),
            if (extraction.method != null)
              _ExtractRow(
                label: l10n.payment_proofs_extract_method_label,
                value: paymentMethodLabel(l10n, extraction.method!),
                match: comparison.methodMatch,
              ),
            if (extraction.paidOn != null)
              _ExtractRow(
                label: l10n.payment_proofs_extract_date_label,
                value: extraction.paidOn!,
                match: null,
              ),
            const SizedBox(height: 4),
            Text(
              '${l10n.payment_proofs_extract_confidence_label}: '
              '${switch (extraction.confidence) {
                ExtractionConfidence.high =>
                  l10n.payment_proofs_extract_confidence_high,
                ExtractionConfidence.medium =>
                  l10n.payment_proofs_extract_confidence_medium,
                ExtractionConfidence.low =>
                  l10n.payment_proofs_extract_confidence_low,
              }}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _ExtractRow extends StatelessWidget {
  const _ExtractRow({required this.label, required this.value, required this.match});

  final String label;
  final String value;

  /// true = مطابق، false = مختلف، null = بلا شارة.
  final bool? match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (match != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: match! ? colors.ok.withOpacity(0.12) : colors.warn.withOpacity(0.15),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                match!
                    ? l10n.payment_proofs_extract_match
                    : l10n.payment_proofs_extract_mismatch,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: match! ? colors.ok : colors.warnText,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
