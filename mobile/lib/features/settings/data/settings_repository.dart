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
}
