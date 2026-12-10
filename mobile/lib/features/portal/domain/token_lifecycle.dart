// دورة حياة روابط البوابة جهة المدرس — مرآة
// `src/features/portal/tokenLifecycle.ts` + `TokenRow.tsx` (D4/D5).
// دوال نقية فقط: لا شبكة ولا إعادة كتابة بيانات.
import 'package:mister/features/portal/domain/models/portal.dart';

/// أقصى عدد صفوف روابط تُعرض في الشيت قبل طيّ الباقي خلف
/// «عرض المزيد» (D5 — `TOKEN_ROWS_PREVIEW_COUNT` في الويب).
const int tokenRowsPreviewCount = 20;

/// صف رابط موحّد للعرض في الشيتين (ولي الأمر/الطالب) — نفس حقول
/// `TokenRowLike` في الويب بلا أي هاش.
class PortalTokenRow {
  const PortalTokenRow({
    required this.id,
    required this.createdAt,
    required this.expiresAt,
    required this.revokedAt,
    required this.lastUsedAt,
  });

  factory PortalTokenRow.fromGuardian(GuardianAccessToken t) => PortalTokenRow(
        id: t.id,
        createdAt: t.createdAt,
        expiresAt: t.expiresAt,
        revokedAt: t.revokedAt,
        lastUsedAt: t.lastUsedAt,
      );

  factory PortalTokenRow.fromStudent(StudentAccessToken t) => PortalTokenRow(
        id: t.id,
        createdAt: t.createdAt,
        expiresAt: t.expiresAt,
        revokedAt: t.revokedAt,
        lastUsedAt: t.lastUsedAt,
      );

  final String id;
  final String createdAt;
  final String expiresAt;
  final String? revokedAt;
  final String? lastUsedAt;

  TokenStatus status({DateTime? now}) {
    if (revokedAt != null) return TokenStatus.revoked;
    final expires = DateTime.tryParse(expiresAt);
    if (expires == null || !expires.isAfter(now ?? DateTime.now())) {
      return TokenStatus.expired;
    }
    return TokenStatus.active;
  }
}

/// تاريخ الإلغاء القابل للعرض (D4 — `displayRevokedAt` حرفيًا):
/// null إن غاب أو سبق الإنشاء (قيمة فاسدة من ساعة عميل مجمّدة) —
/// الحالة «ملغي» تبقى والتاريخ المستحيل لا يُرسم أبدًا.
String? displayRevokedAt(PortalTokenRow row) {
  final revoked = row.revokedAt;
  if (revoked == null) return null;
  final revokedMs = DateTime.tryParse(revoked)?.millisecondsSinceEpoch;
  final createdMs = DateTime.tryParse(row.createdAt)?.millisecondsSinceEpoch;
  if (revokedMs == null || createdMs == null) return null;
  return revokedMs >= createdMs ? revoked : null;
}

/// تاريخ الانتهاء القابل للعرض (D4 — `displayExpiresAt` حرفيًا):
/// null إن لم يأتِ بعد الإنشاء (قيمة فاسدة) — يُعرض سطر الإنشاء وحده.
String? displayExpiresAt(PortalTokenRow row) {
  final expiresMs = DateTime.tryParse(row.expiresAt)?.millisecondsSinceEpoch;
  final createdMs = DateTime.tryParse(row.createdAt)?.millisecondsSinceEpoch;
  if (expiresMs == null || createdMs == null) return null;
  return expiresMs > createdMs ? row.expiresAt : null;
}

/// ولي الأمر الفعّال من حقول الطالب — `effectiveGuardianFromStudent`
/// في الويب: الاسم الغائب يسقط لـ«ولي أمر {الاسم الأول}» (يُمرَّر
/// [fallbackName] جاهزًا من ARB)، والهاتف guardian_phone ثم phone.
({String name, String? phone}) effectiveGuardian({
  required String? guardianName,
  required String? guardianPhone,
  required String? studentPhone,
  required String fallbackName,
}) {
  final name = guardianName?.trim();
  final phone = (guardianPhone?.trim().isNotEmpty ?? false)
      ? guardianPhone!.trim()
      : (studentPhone?.trim().isNotEmpty ?? false)
          ? studentPhone!.trim()
          : null;
  return (
    name: (name != null && name.isNotEmpty) ? name : fallbackName,
    phone: phone,
  );
}

/// رابط واتساب من رقم — `waLink` في `src/lib/format.ts` حرفيًا
/// (بما فيه دفاع الصفوف القديمة ذات 10 أرقام بلا صفر أول — MR-D82).
String? waLink(String? phone) {
  if (phone == null) return null;
  var digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('0')) {
    digits = '20${digits.substring(1)}';
  } else if (digits.length == 10 && digits.startsWith('1')) {
    digits = '20$digits';
  }
  return 'https://wa.me/$digits';
}

/// رابط واتساب برسالة جاهزة — null إن غاب الرقم (لا زر في الواجهة).
String? waUrlWithMessage(String? phone, String message) {
  final base = waLink(phone);
  if (base == null) return null;
  return '$base?text=${Uri.encodeComponent(message)}';
}
