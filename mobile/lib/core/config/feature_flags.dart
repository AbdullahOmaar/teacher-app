/// أعلام فيتشر مركزية — أي فيتشر نايم يقرأ علمه من هنا ويعرض حالة
/// مصممة «قريبًا» (قاعدة مالك 2026-11-26: لا خطأ خام لفيتشر غير مُطلق).
class FeatureFlags {
  const FeatureFlags._();

  /// واتساب OTP: الكود الخادمي جاهز في الويب خلف أعلام OFF؛ التفعيل
  /// إعدادات برودكشن فقط (أمر مالك 2026-11-27 ~23:08) — في V1 نايم.
  /// مرآة `WHATSAPP_OTP_ENABLED` في الويب (`lib/phone.ts`): مقفول
  /// افتراضيًا ولا يُفتح إلا بعلم بناء صريح بعد خطوات المالك
  /// (أصول Meta) — عند قفله لا أثر مرئي إطلاقًا في شاشة الدخول.
  static const bool whatsappOtp =
      bool.fromEnvironment('WHATSAPP_OTP_ENABLED');

  /// دخول الهاتف SMS: مرآة `PHONE_SIGNIN_ENABLED` في الويب — مقفول
  /// افتراضيًا ولا يُفتح إلا بعلم بناء صريح بعد خطوة المالك
  /// (مزوّد SMS مدفوع)؛ عند قفله لا سطح له في شاشة الدخول.
  static const bool phoneSignIn =
      bool.fromEnvironment('PHONE_SIGNIN_ENABLED');

  /// إشعارات FCM: مؤجلة للفيز التالية بقرار مالك 2026-11-28 ~03:39 —
  /// الحلقة تُبنى حتى خطوة السرّ ثم تُركن (F1-T8).
  static const bool pushNotifications = false;
}
