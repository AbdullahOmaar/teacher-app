// دوال نقية للبوابات — مرآة portal/accounts.ts + tokenLifecycle.ts
// (نفس القواعد حرفيًا؛ بلا أي اتصال بالشبكة).
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:mister/core/phone/egyptian_phone.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

/// مشكلة كلمة سر البوابة (حدود الخادم في الهجرة 0041: 6..72).
enum PortalPasswordProblem { tooShort, tooLong }

PortalPasswordProblem? portalPasswordProblem(String password) {
  if (password.length < 6) return PortalPasswordProblem.tooShort;
  if (password.length > 72) return PortalPasswordProblem.tooLong;
  return null;
}

/// تطبيع هاتف لصيغة اسم الدخول المحلية — مرآة `normalizePhoneDigits`
/// في `portal/accounts.ts` حرفيًا: أرقام عربية مشرقية/ممتدة تُحوَّل
/// للاتينية أولًا (140)، أرقام فقط، 0020/20 ← 0، والرقم الوطني وحده
/// بلا صفر أول (10 أرقام تبدأ بـ 1) يُستعاد صفره (177).
String normalizePhoneDigits(String phone) {
  var digits = toLatinDigits(phone).replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('0020')) {
    digits = '0${digits.substring(4)}';
  } else if (digits.length == 12 && digits.startsWith('20')) {
    digits = '0${digits.substring(2)}';
  } else if (digits.length == 10 && digits.startsWith('1')) {
    digits = '0$digits';
  }
  return digits;
}

/// بيانات ولي الأمر الفعّالة من حقول الطالب — مرآة
/// `effectiveGuardianFromStudent` في `portal/api.ts` حرفيًا: الاسم
/// من `guardian_name` وإلا بديل «ولي أمر {الاسم الأول}» (نص البديل
/// يمرّره المتصل من ARB)، والهاتف **خام مقصوص** من `guardian_phone`
/// ثم `phone` — بلا أي تطبيع: البحث/الإنشاء في `guardians` يطابق ما
/// خُزّن فعلًا، والتطبيع هنا كان يصنع ولي أمر مكررًا حين المخزّن
/// غير مطبّع (فحص مطابقة 2026-12-10).
({String name, String? phone}) effectiveGuardianFromStudent({
  required String studentName,
  required String? guardianName,
  required String? guardianPhone,
  required String? phone,
  required String Function(String firstName) fallbackName,
}) {
  final trimmedName = guardianName?.trim() ?? '';
  final firstName = studentName.trim().split(RegExp(r'\s+')).first;
  String? trimmedOrNull(String? v) {
    final t = v?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  return (
    name: trimmedName.isNotEmpty ? trimmedName : fallbackName(firstName).trim(),
    phone: trimmedOrNull(guardianPhone) ?? trimmedOrNull(phone),
  );
}

/// تحويل رقم هاتف مصري لصيغة wa.me الدولية — مرآة `waLink` في
/// `lib/format.ts`: أرقام فقط؛ `00` البادئة تُحذف؛ صفر بادئ يُستبدل
/// بـ`20`؛ بلا أرقام ← null.
String? waLink(String? phone) {
  if (phone == null) return null;
  var digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('0')) digits = '20${digits.substring(1)}';
  return 'https://wa.me/$digits';
}

/// رابط واتساب ببيانات دخول البوابة بعد تعيينها — مرآة
/// `portalCredentialsWaUrl` في `portal/accounts.ts`: الرسالة كاملة
/// يبنيها المتصل من ARB (فيها كلمة السر المكتوبة للتو فقط — لا
/// تُقرأ من أي مكان ولا تُحفظ)، وnull عند غياب رقم صالح.
String? portalCredentialsWaUrl(String? phone, String message) {
  final base = waLink(phone);
  if (base == null) return null;
  return '$base?text=${Uri.encodeComponent(message)}';
}

/// مهلة إلغاء رابط بوابة (MR-D66 في `tokenLifecycle.ts`): 8 ثوانٍ —
/// بلا مهلة يبقى زر الإلغاء معطّلًا للأبد عند تعليق الشبكة.
const Duration revokeTokenTimeout = Duration(seconds: 8);

/// تطبيع كود الطالب: تقليم + أحرف كبيرة.
String normalizeStudentCode(String code) => code.trim().toUpperCase();

/// مدة الروابط الجاهزة في واجهة الإنشاء (معروضة للمدرس).
const List<int> ttlPresetDays = [7, 30, 90, 180, 365];

/// تاريخ انتهاء رابط من مدته (بالمللي ثانية منذ الآن).
DateTime tokenExpiresAt(int ttlDays, [DateTime? now]) =>
    (now ?? DateTime.now()).add(Duration(days: clampTtlDays(ttlDays)));

/// تطبيع أقسام العرض: false الصريحة وحدها تُخفي (tokenLifecycle.ts).
Map<T, bool> normalizeSections<T>(
  List<T> keys,
  Map<T, bool>? sections,
) => {for (final k in keys) k: sections?[k] != false};

/// حالة رابط للعرض (tokenStatusOf): الملغى أولًا، ثم المنتهي، ثم النشط.
TokenStatus tokenStatusOf({
  required String? revokedAt,
  required DateTime expiresAt,
  DateTime? now,
}) {
  if (revokedAt != null) return TokenStatus.revoked;
  if (!expiresAt.isAfter(now ?? DateTime.now())) return TokenStatus.expired;
  return TokenStatus.active;
}

/// توليد توكن خام (مرآة generateRawToken): 32 بايت عشوائي base64url.
String generateRawToken([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// SHA-256 hex — صيغة token_hash المخزنة في القاعدة حرفيًا.
String sha256Hex(String text) => sha256.convert(utf8.encode(text)).toString();

/// بناء رابط بوابة ولي أمر من الأصل والتوكن الخام (مرآة createPortalLink).
String buildPortalLink(String origin, String studentId, String rawToken) =>
    '$origin/portal?student=$studentId&t=$rawToken';

/// بناء رابط بوابة طالب (التوكن وحده يعرّف الطالب).
String buildStudentPortalLink(String origin, String rawToken) =>
    '$origin/student-portal?t=$rawToken';

/// بناء رابط امتحان أونلاين.
String buildExamLink(String origin, String rawToken) =>
    '$origin/exam?t=$rawToken';
