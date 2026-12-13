import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// عقود فيز 2 v2.2 (§8-4) — واجهة SettingsRepository حرفيًا.
///
/// - إعدادات المدرس الكاملة (نفس أعمدة teachers/settings في الويب):
///   قالب واتساب للإيصال، نسبة السنتر، التذكير، المظهر/اللغة (من v1)،
///   إعدادات وصول البوابات (`PortalAccessSettings` من `portal/api.ts`).
/// - كتابة دخول البوابات منفصلة عن `update` (v2.2 — بند 9):
///   `updatePortalAccess` تكتب الشكل كله (`ttl` مضبوط 1..365)؛
///   و`update()` لا تكتب أعمدة البوابات أبدًا.
/// - حذف الحساب (`settings/deleteAccount.ts`): كلمة سر (إعادة
///   مصادقة) + كتابة الإيميل تأكيدًا حرفيًا ← RPC الحذف؛ النتيجة
///   `DeleteAccountReport`. لا رجوع فيه — حوار تأكيد مزدوج في
///   الواجهة إلزامي.
abstract class SettingsRepository {
  Future<TeacherSettings> get(String teacherId);
  Future<void> update(String teacherId, TeacherSettingsInput input);

  /// كتابة دخول البوابات — `updatePortalAccessSettings` في الويب
  /// حرفيًا: تحديث مباشر على `teacher_settings` بالشكل كله؛
  /// و`ttlDays` يُضبط 1..365 (`clampTtlDays`).
  Future<void> updatePortalAccess(
    String teacherId,
    PortalAccessSettings access,
  );

  Future<DeleteAccountReport> deleteMyAccount({
    required String password,
    required String confirmationEmail,
  });

  /// رفع/استبدال شعار الهوية — عقود v3.10 §9-12 (`apiBrandLogo.ts`
  /// حرفيًا): التحقق من الصيغة (JPG/PNG/WebP) والحجم (≤ 2MB) قبل
  /// الرفع، والمسار دائمًا `<teacherId>/logo.<ext>` في bucket
  /// `brand-logos` بـ upsert، ثم تحديث `brand_logo_path`، وحذف
  /// الملف القديم best-effort عند اختلاف المسار. يعيد المسار الجديد.
  /// أخطاء التحقق/الرفع بـ AppError ومفاتيح `settings_settings_api_logo_*`.
  Future<String> uploadBrandLogo(
    String teacherId, {
    required List<int> bytes,
    required String contentType,
  });

  /// حذف الشعار نهائيًا — `removeBrandLogo` في الويب حرفيًا:
  /// تصفير `brand_logo_path` ثم حذف الملف best-effort، والسقوط
  /// للشعار الافتراضي في العرض.
  Future<void> removeBrandLogo(String teacherId);

  /// كتابة ظهور الماسكوت وحده — `updateMascotVisibility` في الويب
  /// حرفيًا: upsert جزئي بعمود `show_mascot` فقط (مهاجرة 0028).
  /// `mascot_accessory` موقوف بلا واجهة (v3.10) — لا يُكتب هنا.
  Future<void> updateMascotVisibility(String teacherId, {required bool visible});

  /// كتابة خط طباعة المستندات وحده — مرآة `updatePrintFontSettings`
  /// في الويب (`PrintFontCard`): upsert جزئي بعمود `print_font` فقط،
  /// والقيمة null = الافتراضي (plex).
  Future<void> updatePrintFont(String teacherId, {required String? font});

  /// كتابة الملخص اليومي وحده — مرآة `updateDigest` في الويب
  /// (`PushNotificationsCard`): upsert جزئي بعمودَي
  /// `push_daily_digest_enabled` و`push_daily_digest_time` فقط.
  Future<void> updateDigest(
    String teacherId, {
    required bool enabled,
    required String time,
  });
}
