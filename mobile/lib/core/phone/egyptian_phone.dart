/// تطبيع أرقام الموبايل المصرية — مرآة `src/lib/phone.ts` في الويب
/// حرفيًا (دوال التطبيع والتحقق). التنفيذ الموحّد لكل الميزات:
/// منصة الأدمن (§9-4) كانت تحتفظ بنسختها الخاصة هنا، وحفظ الطالب
/// (فورم الإنشاء/التعديل) لم يكن يطبّع أصلًا (PAR-03) — فصار هذا
/// هو المصدر الوحيد للقاعدة حتى لا تنحرف النسخ.
library;

/// الجزء الوطني من رقم موبايل مصري: 10 أرقام تبدأ بـ 1 وبادئة صحيحة.
final RegExp _egNationalRe = RegExp(r'^1[0125]\d{8}$');

/// تحويل الأرقام العربية المشرقية (٠-٩ U+0660–U+0669) والممتدة (۰-۹
/// U+06F0–U+06F9) إلى أرقام لاتينية — الأرقام العربية ليست أرقامًا
/// ASCII فأي تطبيع بـ \D كان يحذفها صامتة، فيُرفض الرقم كله بدل
/// قبوله (دفعة الويب 11/140).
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

/// تطبيع رقم مصري مكتوب بأي صيغة شائعة إلى E.164 ‏(+20XXXXXXXXXX):
/// يقبل 01xxxxxxxxx ‏، ‎+20…‎ ‏، 0020… ‏، 20… ‏، أو الجزء الوطني وحده،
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
bool isValidEgyptianMobile(String raw) => normalizeEgyptianPhone(raw) != null;

/// الصيغة المحلية الموحدة للتخزين (01xxxxxxxxx — 11 رقمًا): تقبل
/// كل صيغ الإدخال التي يقبلها [normalizeEgyptianPhone]، ومنها الجزء
/// الوطني وحده بلا صفر أول (10 أرقام تبدأ بـ 1) فيُستعاد الصفر
/// المفقود. تعيد null لأي رقم غير صالح.
String? normalizeEgyptianLocal(String raw) {
  final e164 = normalizeEgyptianPhone(raw);
  if (e164 == null) return null;
  return '0${e164.substring(3)}';
}

/// تطبيع موبايل لصيغة التخزين الموحدة عند الحفظ: الفارغ يُترك كما
/// هو (الحقل اختياري)، وغير الصالح بعد التطبيع يُترك خامًا ليرفضه
/// التحقق برسالة عربية بدل أن يُكتب مشوّهًا (عائلة MR-D6/MR-D44).
String? normalizeStoredPhone(String? raw) {
  if (raw == null || raw.trim() == '') return raw;
  return normalizeEgyptianLocal(raw) ?? raw;
}

/// مدقق موبايل مصري مشترك (MR-D44/MR-D53 — التحقق من رقم الموبايل
/// في كل مسارات الكتابة): يفوّض إلى [normalizeEgyptianLocal] —
/// يعيد الصيغة الموحدة للتخزين 01xxxxxxxxx أو null لغير الصالح —
/// والفارغ أيضًا null (الحقل اختياري فيميّز المتصل الفارغ قبل
/// النداء).
String? validateEgyptianMobile(String raw) => normalizeEgyptianLocal(raw);
