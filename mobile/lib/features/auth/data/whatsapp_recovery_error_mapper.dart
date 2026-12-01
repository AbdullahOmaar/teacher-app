import 'package:mister/core/error/app_error.dart';

/// ترجمة حالات دالة `send-whatsapp-recovery` — عقود §9-11-ب.
/// مرآة عميل الويب (features/auth/api.ts: ‏`requestWhatsappRecoveryCode`/
/// `verifyWhatsappRecoveryCode`) حرفيًا: الترجمة برمز HTTP وحده،
/// ورسالة الدالة الخام لا تصل للواجهة أبدًا. كل فشل تحقق برسالة
/// واحدة محايدة — لا أوراكل يفرّق بين كود خاطئ ومنتهٍ ومستهلَك.
AppError mapWhatsappRecoveryError({
  required int status,
  required bool isVerify,
}) {
  // بلا رد أصلًا من الدالة (فشل وصول قبلها) = شبكة.
  if (status == 0) return AppError.network();
  if (status == 429) {
    return const AppError(
        kind: AppErrorKind.auth, arbKey: 'auth_err_wa_recovery_rate',);
  }
  if (status == 503) {
    // Kill switch الخادم مطفأ — نفس حالة بوابة العميل المصممة.
    return const AppError(
        kind: AppErrorKind.auth, arbKey: 'auth_err_wa_recovery_off',);
  }
  if (status == 400) {
    // طلب: الرقم غير صالح. تحقق: أي فشل (كود/رقم/كلمة سر قصيرة)
    // برسالة التحقق المحايدة الواحدة — كما في الويب بالضبط.
    return AppError(
      kind: AppErrorKind.auth,
      arbKey:
          isVerify ? 'auth_err_wa_recovery_invalid' : 'auth_err_invalid_phone',
    );
  }
  // أي فشل خادمي آخر (500 أسرار غير مضبوطة / 502 إرسال أو تحديث):
  // رسالة الإجراء العامة المصممة.
  return AppError(
    kind: AppErrorKind.unknown,
    arbKey: isVerify
        ? 'auth_err_wa_recovery_failed'
        : 'auth_err_wa_recovery_send_failed',
  );
}
