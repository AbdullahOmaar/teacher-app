// حالة دفع الفاتورة من الـview فقط — `payStateOf` في الويب حرفيًا
// (بلا حساب حالة في العميل: `is_paid`/`paid` من `invoice_balances`).
import 'package:mister/features/finance/domain/models/invoice.dart';

enum InvoicePayState { paid, partial, due }

InvoicePayState payStateOf(InvoiceBalance invoice) {
  if (invoice.isPaid) return InvoicePayState.paid;
  if (invoice.paid > 0) return InvoicePayState.partial;
  return InvoicePayState.due;
}
