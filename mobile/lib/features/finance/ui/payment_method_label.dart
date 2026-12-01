// تسمية طريقة الدفع من مفاتيح `invoices_api_method_*` — مشتركة بين
// شاشات المالية (مراجعة الإثباتات/تفاصيل الفاتورة/المستندات).
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/l10n/app_localizations.dart';

String paymentMethodLabel(AppLocalizations l10n, PaymentMethod method) =>
    switch (method) {
      PaymentMethod.cash => l10n.invoices_api_method_cash,
      PaymentMethod.vodafoneCash => l10n.invoices_api_method_vodafone,
      PaymentMethod.instapay => l10n.invoices_api_method_instapay,
      PaymentMethod.bankTransfer => l10n.invoices_api_method_bank,
    };

/// تحويل قيمة مدّعاة (نص من القاعدة) لطريقة — غير المعروف = null.
PaymentMethod? paymentMethodOrNull(String? dbValue) {
  if (dbValue == null) return null;
  try {
    return paymentMethodFromDb(dbValue);
  } on ArgumentError {
    return null;
  }
}
