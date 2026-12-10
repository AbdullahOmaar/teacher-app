// هل الإيصال بتاع دفعة ملغاة/معكوسة؟ (D145 — مرآة
// src/features/invoices/receiptState.ts في الويب)
//
// الإيصال كان يعرض «دفعة هذا الإيصال ٥٠ ج» جنب «إجمالي المدفوع ٠ ج»
// على فاتورة ملغاة — يعني بيقول لولي الأمر إن فلوسه اتقبضت وهي مش
// مقبوضة. القاعدة: فاتورة ملغاة أو دفعة معكوسة = إيصال ملغى، ببانر
// «ملغاة» وبلا مبلغ محصّل.
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';

bool isReceiptVoided(InvoiceBalance invoice, Payment payment) =>
    invoice.status == 'voided' || payment.voided;
