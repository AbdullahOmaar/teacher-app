import 'package:mister/features/atrisk/domain/models/at_risk.dart';

/// بناء رابط متابعة واتساب لولي أمر طالب معرّض — مرآة `atRiskWaUrl`
/// في `src/features/atrisk/api.ts` في الويب (نفس الترتيب والرسالة).
///
/// القواعد من الويب حرفيًا:
/// - جهة الاتصال من `resolveGuardian` (‏`features/attendance/api.ts`):
///   الاسم = جهة الاتصال المحلولة، ثم `guardian_name`، ثم بديل
///   «ولي أمر {الاسم الأول}»؛ والهاتف = جهة الاتصال، ثم
///   `guardian_phone`، ثم هاتف الطالب.
/// - `waLink` (‏`lib/format.ts`): أرقام فقط؛ `00` البادئة تُحذف؛
///   صفر بادئ يُستبدل بـ`20` (مصر)؛ والجزء الوطني وحده (10 أرقام
///   تبدأ بـ1 — MR-D82 في الويب) يُسبق بـ`20`؛ بلا أرقام ← null.
/// - الرسالة: تحية (ولي الأمر + اسم السنتر) + سطر لكل سبب فعلي +
///   خاتمة، مفصولة بـ`\n` ومُرمَّزة في `?text=`؛ والرسالة نفسها
///   تُبنى من مفاتيح ARB ‏(atrisk_api_wa_*) — نصوص الويب حرفيًا.
///
/// الدالة نقية بالكامل (بلا l10n مباشر): النصوص المترجمة يمرّرها
/// المتصل جاهزة، فيُختبر الرابط بلا ويدجت.

/// جهة اتصال ولي الأمر المحلولة لطالب — اسم + هاتف قد يكون null.
typedef GuardianContactResolved = ({String name, String? phone});

/// حلّ جهة اتصال ولي الأمر — مرآة `resolveGuardian` في الويب.
GuardianContactResolved resolveGuardianContact(
  AtRiskStudent student,
  String Function(String firstName) guardianFallback,
) {
  final firstName = student.studentName.trim().split(RegExp(r'\s+')).first;
  final name = student.contactName ??
      (student.guardianName?.trim().isNotEmpty ?? false
          ? student.guardianName!
          : guardianFallback(firstName));
  final phone =
      student.contactPhone ?? student.guardianPhone ?? student.phone;
  return (name: name, phone: phone);
}

/// تحويل رقم هاتف مصري لصيغة wa.me الدولية — مرآة `waLink` في الويب.
String? buildWaLink(String? phone) {
  if (phone == null) return null;
  var digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('0')) {
    digits = '20${digits.substring(1)}';
  } else if (digits.length == 10 && digits.startsWith('1')) {
    // صفوف قديمة مخزّنة بالجزء الوطني وحده (MR-D82 في الويب):
    // بلا كود دولة ينكسر الرابط — دفاع في العمق للبيانات القديمة.
    digits = '20$digits';
  }
  return 'https://wa.me/$digits';
}

/// رابط متابعة واتساب الكامل لطالب معرّض — مرآة `atRiskWaUrl`.
///
/// [message] الرسالة كاملة جاهزة (تحية + أسطر الأسباب + خاتمة
/// مفصولة بـ`\n`)؛ و[guardianFallback] بديل الاسم عند غيابه
/// (‏`attendance_guardian_fallback` من ARB). null عند غياب أي
/// رقم صالح لولي الأمر.
String? buildAtRiskWhatsAppUrl({
  required AtRiskStudent student,
  required String Function(String firstName) guardianFallback,
  required String message,
}) {
  final contact = resolveGuardianContact(student, guardianFallback);
  final base = buildWaLink(contact.phone);
  if (base == null) return null;
  return '$base?text=${Uri.encodeComponent(message)}';
}
