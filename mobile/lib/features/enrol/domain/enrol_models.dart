// موديلات رابط التسجيل/الحجز + البنّاؤون النقيون — عقود v3.0 §9-7
// (F3-T9). منقولة حرفيًا من `src/features/enrol/api.ts`
// (LINK_COLS / generateEnrolmentLink / buildEnrolLink /
// buildCentreLink / enrolShareWaUrl) + `src/types/database.ts`
// (EnrolmentLinkRow). التوكن الخام لا يُخزَّن أبدًا — القاعدة
// تحتفظ ببصمته (SHA-256) فقط.

import 'package:mister/features/portal/domain/portal_helpers.dart';

/// صف `enrolment_links` — رابط حجز عام واحد لكل مدرّس
/// (بلا `token_hash` — البصمة لا تصل للعميل أبدًا).
class EnrolmentLink {
  const EnrolmentLink({
    required this.teacherId,
    required this.enabled,
    required this.lastUsedAt,
    required this.createdAt,
    required this.updatedAt,
    this.tokenPlain,
  });

  factory EnrolmentLink.fromJson(Map<String, dynamic> json) => EnrolmentLink(
        teacherId: json['teacher_id'] as String,
        enabled: json['enabled'] as bool,
        lastUsedAt: json['last_used_at'] == null
            ? null
            : DateTime.parse(json['last_used_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
        tokenPlain: json['token_plain'] as String?,
      );

  final String teacherId;
  final bool enabled;
  final DateTime? lastUsedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// الرمز الخام المحفوظ للمالك (0111) لعرض رابط الحجز دائمًا —
  /// null لرابط أُنشئ قبل الحفظ أو قبل المهاجرة. نقطة ربط: PR #373
  /// يمسك قراءة/حفظ token_plain في شاشة enrol نفسها؛ هنا القراءة
  /// المتسامحة فقط لبطاقة رابط حجز المجموعة.
  final String? tokenPlain;
}

/// نتيجة توليد رابط جديد — الرابط الكامل يُعرض مرة واحدة فقط
/// عند التوليد/التجديد (التوكن الخام لا يُحفَظ ولا يُسترجَع).
class GeneratedEnrolmentLink {
  const GeneratedEnrolmentLink({
    required this.link,
    required this.centreLink,
  });

  final String link;
  final String? centreLink;
}

/// يبني رابط الحجز العام من أصل الويب + التوكن الخام
/// (مرآة `buildEnrolLink` في الويب: `{origin}/book?t={rawToken}`).
String buildEnrolLink(String origin, String rawToken) =>
    '$origin/book?t=${Uri.encodeComponent(rawToken)}';

/// رابط حجز مجموعة بعينها — مرآة `buildGroupEnrolLink` في الويب:
/// نفس رمز السنتر + `&g=<groupId>` فتفتح استمارة الحجز على
/// المجموعة دي مباشرة.
String buildGroupEnrolLink(String origin, String rawToken, String groupId) =>
    '${buildEnrolLink(origin, rawToken)}&g=${Uri.encodeComponent(groupId)}';

/// يبني رابط صفحة المركز من رابط الحجز — null إلا إن انتهى
/// مسار الـURL بـ`/book` (الاستعلام `?t=...` يُحفَظ كما هو —
/// مرآة `buildCentreLink` في الويب حرفيًا).
String? buildCentreLink(String bookUrl) {
  final uri = Uri.tryParse(bookUrl);
  if (uri == null || !uri.path.endsWith('/book')) return null;
  return uri
      .replace(path: uri.path.replaceFirst(RegExp(r'/book$'), '/centre'))
      .toString();
}

/// يبني رابط مشاركة واتساب بصيغة الويب (`enrolShareWaUrl`) من
/// نص الرسالة الجاهز — التركيب (جزء اسم المركز + `enrol_apiShareMsg`)
/// يتم في الـViewModel عبر l10n (القالب الخام لا يصل للكود لأن
/// gen-l10n يستبدل الـplaceholders وقت الاستدعاء).
/// (المدخل مخفي في v1 بأمر مالك — الدالة نفسها باقية للاختبار.)
String enrolShareWaUrl(String messageText) =>
    'https://wa.me/?text=${Uri.encodeComponent(messageText)}';

/// يولّد توكنًا خامًا + بصمته — مرآة `generateEnrolmentLink`
/// (32 بايت عشوائي base64url + SHA-256 سداسي).
({String rawToken, String tokenHash}) generateEnrolToken() {
  final rawToken = generateRawToken();
  return (rawToken: rawToken, tokenHash: sha256Hex(rawToken));
}
