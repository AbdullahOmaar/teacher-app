// حالة دفع الفاتورة من الـview فقط — `payStateOf` في الويب حرفيًا
// (بلا حساب حالة في العميل: `is_paid`/`paid` من `invoice_balances`).
import 'package:mister/features/finance/domain/models/invoice.dart';

enum InvoicePayState { paid, partial, due }

InvoicePayState payStateOf(InvoiceBalance invoice) {
  if (invoice.isPaid) return InvoicePayState.paid;
  if (invoice.paid > 0) return InvoicePayState.partial;
  return InvoicePayState.due;
}

/// الزيادة المدفوعة فوق الإجمالي — `overpaidOf` في الويب حرفيًا
/// (MR-D135): تظهر رقمًا ولا تُخفى تحت «مسدد». بلا حالة فاتورة في
/// نموذج فلاتر الحالي (status من الـview — بند D145) فلا فرع ملغاة؛
/// الفاتورة الملغاة رصيدها صفر ومدفوعها لا يتجاوز إجماليها عمليًا.
double overpaidOf(InvoiceBalance invoice) {
  final diff = ((invoice.paid - invoice.total) * 100).round() / 100;
  return diff > 0 ? diff : 0;
}

/// ملخص فواتير طالب واحد — `summarizeStudentInvoices` في الويب
/// حرفيًا: إجمالي وعدد غير المسدد (balance > 0) وإجمالي المدفوع.
class StudentInvoicesSummary {
  const StudentInvoicesSummary({
    required this.dueTotal,
    required this.dueCount,
    required this.totalPaid,
  });

  final double dueTotal;
  final int dueCount;
  final double totalPaid;
}

StudentInvoicesSummary summarizeStudentInvoices(
  List<InvoiceBalance> invoices,
) {
  final due = invoices.where((i) => i.balance > 0).toList();
  return StudentInvoicesSummary(
    dueTotal: due.fold(0, (s, i) => s + i.balance),
    dueCount: due.length,
    totalPaid: invoices.fold(0, (s, i) => s + i.paid),
  );
}
