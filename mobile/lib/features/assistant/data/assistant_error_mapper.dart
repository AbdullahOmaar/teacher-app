// ترجمة أخطاء دالة `assistant-chat` — عقود v3.1 §9-1
// (من `src/features/assistant/apiAssistant.ts` حرفيًا: `messageFor` +
// `statusErrorKind`). كل خطأ يخرج AppError بمفتاح ARB؛ النص الخام
// لا يغادر هذه الطبقة أبدًا.

import 'package:mister/core/error/app_error.dart';

/// تصنيف خطأ استعلام الحالة لعرض الصفحة — كل صنف له حالته المصممة:
/// معطّل (503) / جلسة منتهية (401) / شبكة (بلا رد أصلًا) / عطل خدمة
/// المساعد (أي فشل غير مصنّف). لا صنف «عام» هنا أبدًا.
enum AssistantStatusErrorKind { disabled, session, network, service }

/// ترجمة رمز HTTP + كود الدالة إلى AppError — جدول الويب حرفيًا.
AppError mapAssistantError({required int status, String? code}) {
  if (status == 503) {
    return const AppError(
        kind: AppErrorKind.unknown, arbKey: 'assistant_err_disabled',);
  }
  if (code == 'no_api_key') {
    return const AppError(
        kind: AppErrorKind.unknown, arbKey: 'assistant_err_no_key',);
  }
  if (status == 429 && code == 'limit_reached') {
    return const AppError(
        kind: AppErrorKind.unknown, arbKey: 'assistant_err_ai_limit',);
  }
  if (status == 401) {
    return const AppError(
        kind: AppErrorKind.auth, arbKey: 'assistant_err_session',);
  }
  if (status == 403) {
    return const AppError(
        kind: AppErrorKind.permission, arbKey: 'assistant_err_forbidden',);
  }
  if (status == 409) {
    return const AppError(
        kind: AppErrorKind.conflict, arbKey: 'assistant_err_conflict',);
  }
  if (code == 'provider_error' ||
      code == 'provider_protocol' ||
      code == 'key_decrypt_failed' ||
      code == 'planner_unconfigured') {
    return const AppError(
        kind: AppErrorKind.unknown, arbKey: 'assistant_err_provider',);
  }
  // بلا رد أصلًا من الدالة (فشل وصول قبلها) = شبكة؛ وأي فشل خادمي أو
  // غير مصنّف بعد ذلك = عطل في خدمة المساعد نفسها — لا نصّ عام أبداً.
  if (status == 0) {
    return AppError.network();
  }
  return const AppError(
      kind: AppErrorKind.unknown, arbKey: 'assistant_err_service',);
}

/// تصنيف AppError ناتج عن استعلام الحالة — من مفتاح ARB وحده
/// (الرمز الأصلي لا يعبر طبقة الخدمة).
AssistantStatusErrorKind statusErrorKind(AppError error) {
  return switch (error.arbKey) {
    'assistant_err_disabled' => AssistantStatusErrorKind.disabled,
    'assistant_err_session' => AssistantStatusErrorKind.session,
    'common_network_error' => AssistantStatusErrorKind.network,
    _ => AssistantStatusErrorKind.service,
  };
}
