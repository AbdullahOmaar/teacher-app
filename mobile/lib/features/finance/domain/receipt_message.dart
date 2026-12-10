// رسالة إيصال واتساب — مرآة apiReceipt.ts في الويب حرفيًا:
// تعويض متغيرات القالب الستة ورابط الإرسال لولي الأمر.
import 'package:mister/features/atrisk/domain/whatsapp.dart';

/// مفاتيح متغيرات قالب الإيصال — المصدر الوحيد للحقيقة.
const List<String> receiptTemplateKeys = [
  '{guardian}',
  '{name}',
  '{period}',
  '{paid}',
  '{total}',
  '{balance}',
];

/// تعويض متغيرات القالب — {period} بصيغة YYYY-MM، والمبالغ بصيغة
/// formatMoney في الويب (فواصل آلاف + «ج»).
String buildReceiptMessage(
  String template, {
  required String guardian,
  required String name,
  required String periodMonth,
  required double paid,
  required double total,
  required double balance,
  required String Function(double amount) formatMoney,
}) {
  final values = <String, String>{
    '{guardian}': guardian,
    '{name}': name,
    '{period}': periodMonth.substring(0, 7),
    '{paid}': formatMoney(paid),
    '{total}': formatMoney(total),
    '{balance}': formatMoney(balance),
  };
  var out = template;
  for (final key in receiptTemplateKeys) {
    out = out.replaceAll(key, values[key]!);
  }
  return out;
}

/// رابط إرسال الإيصال عبر واتساب (guardian_phone وإلا phone).
String? receiptWaUrl({
  required String? guardianPhone,
  required String? phone,
  required String message,
}) {
  final base = buildWaLink(guardianPhone ?? phone);
  if (base == null) return null;
  return '$base?text=${Uri.encodeComponent(message)}';
}
