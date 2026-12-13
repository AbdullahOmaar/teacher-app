// مستند الإيصال المطبوع — مرآة `ReceiptSheet` في الويب (منطقة
// الطباعة فقط): ترويسة الهوية، رقم الإيصال، التاريخ، الطالب/
// المجموعة/الشهر، بنود الفاتورة، دفعة هذا الإيصال/إجمالي الفاتورة/
// إجمالي المدفوع، و«شكراً لك». قسم الواتساب غائب: واتساب مخفي في
// v1 على الموبايل بقرار المالك (إخفاء عرض — لا يُبنى هنا).
import 'package:flutter/material.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/receipt_state.dart';
import 'package:mister/features/finance/printing/print_document_frame.dart';
import 'package:mister/features/finance/ui/line_description.dart';
import 'package:mister/l10n/app_localizations.dart';

class ReceiptDocument extends StatelessWidget {
  const ReceiptDocument({
    required this.brandTitle,
    required this.logoUrl,
    required this.accentHex,
    required this.printFontKey,
    required this.invoice,
    required this.lines,
    required this.payment,
    super.key,
  });

  final String brandTitle;
  final String? logoUrl;
  final String? accentHex;
  final String? printFontKey;
  final InvoiceListItem invoice;
  final List<InvoiceLine> lines;
  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final receiptNo = payment.receiptNo;
    // D145: إيصال فاتورة ملغاة أو دفعة معكوسة ما يعرضش مبلغ محصّل —
    // الفاتورة الملغاة بتتصفّر والدفعة بتتعكس (مرآة الويب).
    final receiptVoided = isReceiptVoided(invoice, payment);
    return PrintDocumentFrame(
      brandTitle: brandTitle,
      logoUrl: logoUrl,
      accentHex: accentHex,
      printFontKey: printFontKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            receiptNo != null
                ? l10n.invoices_sheet_receipt_title(receiptNo)
                : l10n.invoices_sheet_receipt_fallback_title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (receiptNo != null)
            PrintFieldRow(
              label: l10n.invoices_sheet_receipt_no_label,
              value: receiptNo,
            ),
          if (receiptVoided)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: PrintPaperColors.badBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                l10n.invoices_sheet_receipt_voided,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: PrintPaperColors.badText,
                ),
              ),
            ),
          PrintFieldRow(
            label: l10n.invoices_sheet_receipt_student,
            value: '${invoice.studentName} (${invoice.studentCode})',
          ),
          PrintFieldRow(
            label: l10n.invoices_sheet_receipt_group,
            value: invoice.groupName,
          ),
          PrintFieldRow(
            label: l10n.invoices_sheet_receipt_month,
            value:
                '${periodLabel(l10n, invoice.periodMonth)} (${invoice.periodMonth.substring(0, 7)})',
          ),
          // تاريخ الدفع كما في ترويسة إيصال الويب (بلا تسمية منفصلة).
          Text(
            payment.paidOn,
            style: const TextStyle(color: PrintPaperColors.muted),
          ),
          const SizedBox(height: 4),
          const Divider(color: PrintPaperColors.line, height: 20),
          for (final line in lines) ...[
            PrintAmountRow(
              label: lineDescriptionLabel(l10n, line, periodMonth: invoice.periodMonth),
              amount: formatAmount(line.amount),
            ),
            if (line.reason != null)
              Text(
                line.reason!,
                style: const TextStyle(
                  color: PrintPaperColors.muted,
                  fontSize: 12.5,
                ),
              ),
          ],
          const Divider(color: PrintPaperColors.line, height: 20),
          PrintAmountRow(
            label: l10n.invoices_sheet_receipt_this_payment,
            amount: formatAmount(receiptVoided ? 0 : payment.amount),
            bold: true,
          ),
          PrintAmountRow(
            label: l10n.invoices_sheet_receipt_invoice_total,
            amount: formatAmount(invoice.total),
          ),
          PrintAmountRow(
            label: l10n.invoices_sheet_receipt_total_paid,
            amount: formatAmount(invoice.paid),
          ),
          const SizedBox(height: 14),
          Text(
            l10n.invoices_sheet_receipt_thanks,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
