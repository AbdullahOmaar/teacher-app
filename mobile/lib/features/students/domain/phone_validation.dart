/// تحقق أرقام الموبايل المصرية — مرآة `lib/phone.ts` في الويب
/// (`normalizeEgyptianPhone`/`isValidEgyptianMobile`) وحرّاس
/// `validateStudentPhones` في `students/api.ts` حرفيًا.
library;

final _egNationalRe = RegExp(r'^1[0125]\d{8}$');
final _stripRe = RegExp(r'[\s\-()]');
final _digitsRe = RegExp(r'^\d+$');

/// تطبيع رقم مصري مكتوب بأي صيغة شائعة إلى E.164 ‏(+20XXXXXXXXXX):
/// يقبل 01xxxxxxxxx ‏، ‎+20…‎ ‏، 0020… ‏، 20… ‏، أو الجزء الوطني وحده،
/// مع مسافات/شرطات/أقواس. يعيد null لأي رقم غير صالح.
String? normalizeEgyptianPhone(String raw) {
  var digits = raw.replaceAll(_stripRe, '');
  if (digits.startsWith('+')) digits = digits.substring(1);
  if (!_digitsRe.hasMatch(digits)) return null;

  final String national;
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
bool isValidEgyptianMobile(String raw) => normalizeEgyptianPhone(raw) != null;

/// تحقق نقي من موبايلات طالب (مرآة `validateStudentPhones`):
/// أي رقم غير فارغ لازم يكون موبايلًا مصريًا صالحًا؛ الفارغ مسموح.
/// يعيد مفتاح ARB للخطأ أو null — طبقة البيانات بلا نصوص عرض.
String? validateStudentPhones({String? phone, String? guardianPhone}) {
  if (phone != null && phone.trim() != '' && !isValidEgyptianMobile(phone)) {
    return 'students_form_phone_error';
  }
  if (guardianPhone != null &&
      guardianPhone.trim() != '' &&
      !isValidEgyptianMobile(guardianPhone)) {
    return 'students_form_guardian_phone_error';
  }
  return null;
}
