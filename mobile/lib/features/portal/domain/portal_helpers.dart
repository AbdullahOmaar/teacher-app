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
) =>
    {for (final k in keys) k: sections?[k] != false};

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

/// رابط خارجي آمن للعرض/الفتح (safeExternalUrl في الويب): http/https
/// فقط بعد التقليم — أي شكل آخر يرجع null فلا يُعرض ولا يُفتح.
String? safeExternalUrl(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final uri = Uri.tryParse(t);
  if (uri == null || !uri.hasAuthority) return null;
  return (uri.scheme == 'https' || uri.scheme == 'http') ? t : null;
}

/// فهم تسمية مدة بصيغة ساعة «M:SS» أو «H:MM:SS» (أرقام لاتينية أو
/// عربية مشرقية) — مرآة parseDurationLabelSeconds؛ غيرها null.
int? parseDurationLabelSeconds(String? label) {
  if (label == null) return null;
  final ascii = label.trim().replaceAllMapped(
        RegExp(r'[\u0660-\u0669]'),
        (m) => '${m.group(0)!.codeUnitAt(0) - 0x660}',
      );
  final match =
      RegExp(r'^(\d{1,3}):([0-5]\d)(?::([0-5]\d))?$').firstMatch(ascii);
  if (match == null) return null;
  final first = int.parse(match.group(1)!);
  final second = int.parse(match.group(2)!);
  final third = match.group(3);
  return third == null
      ? first * 60 + second
      : first * 3600 + second * 60 + int.parse(third);
}

/// تنسيق ثوانٍ لتسمية ساعة: «M:SS» تحت الساعة و«H:MM:SS» فوقها.
String formatDurationSeconds(int totalSeconds) {
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  String pad2(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${pad2(m)}:${pad2(s)}' : '$m:${pad2(s)}';
}

/// إجمالي مدة دروس كورس (totalDurationLabel) — null لو لا تسمية
/// واحدة قابلة للفهم، فالإجمالي يُحذف بدل صفر مضلّل.
String? totalDurationLabel(List<PortalContentLesson> lessons) {
  var total = 0;
  var any = false;
  for (final lesson in lessons) {
    final secs = parseDurationLabelSeconds(lesson.durationLabel);
    if (secs != null) {
      total += secs;
      any = true;
    }
  }
  return any ? formatDurationSeconds(total) : null;
}
