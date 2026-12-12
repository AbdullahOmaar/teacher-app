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

/// حالة قسم واتساب المنصة (0119): قرار `panelSectionState` العام
/// نفسه — «قريباً» فقط عندما تكون دوال القسم غائبة (0119 لم
/// تُطبَّق بعد)، لا لأن الرقم غير مسجّل: غياب الرقم حالة مصممة
/// داخل القسم الجاهز (بطاقة «لا يوجد رقم مسجل بعد» + نموذج
/// التسجيل)، لا قسم نائم.
PanelSectionState whatsappSectionState({
  required bool pending,
  required bool failed,
  required bool missing,
}) =>
    panelSectionState(pending: pending, failed: failed, missing: missing);

/// هل التجاوز نشط الآن؟ دائم (بلا انتهاء) أو انتهاؤه في المستقبل —
/// المنتهي تاريخ صامت لا أثر له (نفس دلالة effective_entitlements).
/// تاريخ غير صالح ⇒ false (مقارنة NaN في الويب).
bool isOverrideActive({required String? expiresAt, DateTime? now}) {
  if (expiresAt == null) return true;
  final end = DateTime.tryParse(expiresAt);
  if (end == null) return false;
  return end.isAfter(now ?? DateTime.now());
}
