// دوال نقية للبوابات — مرآة portal/accounts.ts + tokenLifecycle.ts
// (نفس القواعد حرفيًا؛ بلا أي اتصال بالشبكة).
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

/// مشكلة كلمة سر البوابة (حدود الخادم في الهجرة 0041: 6..72).
enum PortalPasswordProblem { tooShort, tooLong }

PortalPasswordProblem? portalPasswordProblem(String password) {
  if (password.length < 6) return PortalPasswordProblem.tooShort;
  if (password.length > 72) return PortalPasswordProblem.tooLong;
  return null;
}

/// تطبيع رقم هاتف (مرآة portal_norm_phone): أرقام فقط؛ 0020/20 ← 0.
String normalizePhoneDigits(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('0020')) return '0${digits.substring(4)}';
  if (digits.length == 12 && digits.startsWith('20')) {
    return '0${digits.substring(2)}';
  }
  return digits;
}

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
