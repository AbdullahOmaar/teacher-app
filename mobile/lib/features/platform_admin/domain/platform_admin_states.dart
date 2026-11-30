import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// قرارات حالة نقية لأدمن المنصة — عقود §9-4 v3.9.
/// مرآة `RequirePlatformAdmin.tsx` (`adminGateState`) و
/// `platform-admin/panel.ts` (`panelSectionState`,
/// `whatsappSectionState`, `isOverrideActive`).

/// قرار البوابة: لا «allowed» إلا بجلسة قائمة + إثبات أدمن ناجح عبر
/// my_platform_admin — تسجيل الدخول العادي (إيميل + كلمة سر) وحده.
/// بلا شرط تحقق بخطوتين (قرار مالك مباشر 2026-11-28). أي فشل/غياب
/// في فحص الأدمن = denied — تدهور مصمم بلا خطأ خام.
AdminGateState adminGateState({
  required bool sessionLoading,
  required bool hasSession,
  required bool adminPending,
  required bool isAdmin,
}) {
  if (sessionLoading) return AdminGateState.loading;
  if (!hasSession) return AdminGateState.signedOut;
  if (adminPending) return AdminGateState.loading;
  if (!isAdmin) return AdminGateState.denied;
  return AdminGateState.allowed;
}

/// قرار حالة القسم: التحميل أولاً، ثم «قريباً» عندما تكون بيانات
/// القسم غائبة لأن دالتها/جدولها لم تُطبَّق بعد (null من طبقة
/// البيانات)، ثم الخطأ المصمم، وإلا جاهز. «قريباً» تسبق «خطأ»
/// عمداً: غياب المهاجرة حالة متوقعة حتى بوابة التجميد، لا عطل.
PanelSectionState panelSectionState({
  required bool pending,
  required bool failed,
  required bool missing,
}) {
  if (pending) return PanelSectionState.loading;
  if (missing) return PanelSectionState.comingSoon;
  if (failed) return PanelSectionState.error;
  return PanelSectionState.ready;
}

/// حالة قسم إعدادات واتساب المنصة: لا رقم منصة مسجّلاً بعد (لا مصدر
/// بيانات له أصلاً — الرقم قرار مالك Q4 والعدّادات مع الخطوة 5/T24)
/// فالحالة «قريباً» دائماً في هذه الخطوة.
PanelSectionState whatsappSectionState({
  required bool platformNumberRegistered,
}) =>
    platformNumberRegistered
        ? PanelSectionState.ready
        : PanelSectionState.comingSoon;

/// هل التجاوز نشط الآن؟ دائم (بلا انتهاء) أو انتهاؤه في المستقبل —
/// المنتهي تاريخ صامت لا أثر له (نفس دلالة effective_entitlements).
/// تاريخ غير صالح ⇒ false (مقارنة NaN في الويب).
bool isOverrideActive({required String? expiresAt, DateTime? now}) {
  if (expiresAt == null) return true;
  final end = DateTime.tryParse(expiresAt);
  if (end == null) return false;
  return end.isAfter(now ?? DateTime.now());
}
