/// تطبيع أرقام الموبايل المصرية — عقود §9-4 v3.9.
/// مرآة `src/lib/phone.ts` حرفيًا (الجزء الذي يعتمد عليه التحقق
/// من هواتف قائمة السماح في `excel.ts`).
library;

/// الجزء الوطني من رقم موبايل مصري: 10 أرقام تبدأ بـ 1 وبادئة صحيحة.
final RegExp _egNationalRe = RegExp(r'^1[0125]\d{8}$');

/// تحويل الأرقام العربية المشرقية (٠-٩ U+0660–U+0669) والممتدة (۰-۹
/// U+06F0–U+06F9) إلى أرقام لاتينية.
String toLatinDigits(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 0x660 && rune <= 0x669) {
      buffer.writeCharCode(0x30 + (rune - 0x660));
    } else if (rune >= 0x6f0 && rune <= 0x6f9) {
      buffer.writeCharCode(0x30 + (rune - 0x6f0));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// تطبيع رقم مصري مكتوب بأي صيغة شائعة إلى E.164 (+20XXXXXXXXXX):
/// يقبل 01xxxxxxxxx ، +20… ، 0020… ، 20… ، أو الجزء الوطني وحده،
/// مع مسافات/شرطات/أقواس — وأرقام عربية مشرقية أو ممتدة تُحوَّل
/// للاتينية أولاً. يعيد null لأي رقم غير صالح.
String? normalizeEgyptianPhone(String raw) {
  var digits = toLatinDigits(raw).replaceAll(RegExp(r'[\s\-()]'), '');
  if (digits.startsWith('+')) digits = digits.substring(1);
  if (!RegExp(r'^\d+$').hasMatch(digits)) return null;

  late final String national;
  if (digits.startsWith('0020')) {
    national = digits.substring(4);
  } else if (digits.startsWith('20') && digits.length == 12) {
    national = digits.substring(2);
  } else if (digits.startsWith('0') && digits.length == 11) {
    national = digits.substring(1);
  } else if (digits.length == 10) {
    national = digits;
  } else {
    return null;
  }

  if (!_egNationalRe.hasMatch(national)) return null;
  return '+20$national';
}

/// هل الرقم (بأي صيغة إدخال) رقم موبايل مصري صالح؟
bool isValidEgyptianMobile(String raw) =>
    normalizeEgyptianPhone(raw) != null;
