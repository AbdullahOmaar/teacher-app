// حالة دفع الفاتورة من الـview فقط — `payStateOf`/`overpaidOf` في الويب
// حرفيًا (apiHelpers.ts): الملغاة (0086) حالة مستقلة ولو صفّر الـview
// رصيدها، والزيادة المدفوعة رقم ظاهر لا «مسدد بالكامل» (MR-D135).
import 'package:mister/features/finance/domain/models/invoice.dart';

enum InvoicePayState { paid, partial, due, voided }

InvoicePayState payStateOf(InvoiceBalance invoice) {
  if (invoice.isVoided) return InvoicePayState.voided;
  if (invoice.balance <= 0) return InvoicePayState.paid;
  return invoice.paid > 0 ? InvoicePayState.partial : InvoicePayState.due;
}

/// المدفوع فوق الإجمالي (خصم بعد السداد مثلًا) — صفر للملغاة.
double overpaidOf(InvoiceBalance invoice) {
  if (invoice.isVoided) return 0;
  final diff = ((invoice.paid - invoice.total) * 100).round() / 100;
  return diff > 0 ? diff : 0;
}
