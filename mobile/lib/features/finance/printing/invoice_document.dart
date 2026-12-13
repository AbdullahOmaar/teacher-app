// مستند الفاتورة المطبوع — نفس إطار إيصال الويب بهوية السنتر وخط
// الطباعة: الطالب/المجموعة/الشهر/الكود، بنود الفاتورة بأسبابها،
// والإجمالي/المدفوع/المتبقي من الـview (بلا حساب في العميل).
import 'package:flutter/material.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/printing/print_document_frame.dart';
import 'package:mister/features/finance/ui/line_description.dart';
import 'package:mister/l10n/app_localizations.dart';

class InvoiceDocument extends StatelessWidget {
  const InvoiceDocument({
    required this.brandTitle,
    required this.logoUrl,
    required this.accentHex,
    required this.printFontKey,
    required this.invoice,
    required this.lines,
    super.key,
  });

  final String brandTitle;
  final String? logoUrl;
  final String? accentHex;
  final String? printFontKey;
  final InvoiceListItem invoice;
  final List<InvoiceLine> lines;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
            l10n.invoices_print_title(invoice.studentName),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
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
          const Divider(color: PrintPaperColors.line, height: 20),
          if (lines.isEmpty)
            Text(
              l10n.invoices_detail_no_lines,
              style: const TextStyle(color: PrintPaperColors.muted),
            )
          else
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
            label: l10n.invoices_detail_total,
            amount: formatAmount(invoice.total),
            bold: true,
          ),
          PrintAmountRow(
            label: l10n.invoices_detail_paid,
            amount: formatAmount(invoice.paid),
          ),
          PrintAmountRow(
            label: l10n.invoices_remaining,
            amount: invoice.balance > 0
                ? formatAmount(invoice.balance)
                : l10n.invoices_paid_in_full,
            bold: true,
            color: invoice.balance > 0
                ? PrintPaperColors.warn
                : PrintPaperColors.ok,
          ),
        ],
      ),
    );
  }
}
