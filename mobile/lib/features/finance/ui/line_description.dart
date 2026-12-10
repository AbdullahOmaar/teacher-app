// حلّ وصف بند الفاتورة للعرض: البنود المولّدة من فلاتر تحمل مفتاح
// ARB + وسائطه (الريبو بلا لغة)، وبنود الويب تحمل نصًا جاهزًا يمر
// كما هو — فلا مفتاح خام يصل للواجهة أبدًا.
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/l10n/app_localizations.dart';

String lineDescriptionLabel(
  AppLocalizations l10n,
  InvoiceLine line, {
  required String periodMonth,
}) {
  final raw = line.description ?? '';
  final parts = raw.split('|');
  final key = parts.first;
  final args = <String, String>{};
  if (parts.length > 1) {
    for (final pair in parts.sublist(1).join('|').split(',')) {
      final eq = pair.indexOf('=');
      if (eq > 0) args[pair.substring(0, eq)] = pair.substring(eq + 1);
    }
  }
  final ym = args['ym'] ?? periodMonth.substring(0, 7);
  return switch (key) {
    'invoices_api_charge_monthly' => l10n.invoices_api_charge_monthly(ym),
    'invoices_api_charge_weekly' => l10n.invoices_api_charge_weekly(ym),
    'invoices_api_charge_prepaid' =>
      l10n.invoices_api_charge_prepaid(args['qty'] ?? '0'),
    'invoices_api_charge_attended' =>
      l10n.invoices_api_charge_attended(int.tryParse(args['count'] ?? '') ?? 0),
    'invoices_api_discount_desc' => l10n.invoices_api_discount_desc(
        (line.reason != null && line.reason!.isNotEmpty)
            ? line.reason!
            : l10n.invoices_api_discount_fallback,
      ),
    'invoices_api_adjustment_desc' =>
      l10n.invoices_api_adjustment_desc(args['date'] ?? ''),
    _ => raw,
  };
}
