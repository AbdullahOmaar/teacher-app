// تحقق مدخلات الدفعة ومفتاح عدم التكرار — مرآة apiPayments.ts حرفيًا.
import 'dart:math';

/// قاعدة واحدة للورقة والريبو (MR-D13/D14/D75): مبلغ موجب فوق قرش،
/// وتاريخ موجود وليس في المستقبل. يعيد مفتاح ARB أو null.
String? paymentInputError(double amount, String paidOn, String today) {
  if (!(amount > 0)) return 'invoices_api_error_payment_amount';
  if ((amount * 100).round() < 1) {
    return 'invoices_api_error_payment_amount_too_small';
  }
  if (paidOn.isEmpty || paidOn.compareTo(today) > 0) {
    return 'invoices_api_error_payment_date_future';
  }
  return null;
}

/// مفتاح عدم تكرار جديد لكل محاولة تسجيل (16 بايت عشوائية آمنة).
String newIdempotencyKey() {
  final rng = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}
