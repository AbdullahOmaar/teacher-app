import { t } from '../i18n'

/**
 * ترجمة أخطاء قاعدة البيانات الخام إلى رسائل عربية واضحة للمستخدم.
 * أهم حالة هنا: انتهاك قيد مفتاح خارجي (Postgres 23503) عند الحذف النهائي —
 * لا يجب أن يصل للمستخدم كخطأ خام أبداً (خطوة 10 من Phase 2).
 *
 * عند الحفظ (إدراج/تحديث) يمرَّر `fkMessage` فيكون هو رسالة 23503 بدل
 * رسالة الحذف: السجل المرتبط المفقود عند الحفظ خطأ مؤقت يُصلحه تحديث
 * الصفحة، لا حظر أرشفة (3A-377 — PAT-2).
 */
export function friendlyDbError(error: unknown, fallback: string, fkMessage?: string): Error {
  const code = (error as { code?: string } | null)?.code
  const message = error instanceof Error ? error.message : ''
  // بوابة التفعيل (0091): تريجر القاعدة يرفع 'account_not_activated' لأي
  // كتابة في مساحة عمل غير مفعّلة — رسالة التصميم الواحدة، لا خطأ خاماً.
  // أخطاء PostgREST كائنات بسيطة لا Error، فالعلّامة تُقرأ من الشكلين.
  const rawMessage = (error as { message?: unknown } | null)?.message
  if (/account_not_activated/i.test(typeof rawMessage === 'string' ? rawMessage : message)) {
    return new Error(t('common.accountNotActivated'))
  }
  // تريجر حد الطلاب (0062): رفع 'limit_reached:max_students' عند بلوغ
  // الحد الفعّال — يُترجم لرسالة الترقية العربية بدل الخطأ الخام.
  if (/limit_reached:max_students/i.test(message)) {
    return new Error(t('settings.usageLimitStudentsReached'))
  }
  // حارس الخصم الخادمي (0092 — MR-D43): رسالتا الرفع من تريجري
  // invoice_lines نصّهما هو نصّا مفتاحي القاموس نفسيهما بالتصميم،
  // فتُطابَق الرسالة بقيمة المفتاح وتُعاد كمفتاح — تصل الرسالة
  // المصممة من أي مسار كتابة (إصدار/تسوية/استعادة) بلا تغيير.
  if (message.includes(t('invoices.apiErrorDiscountExceedsTotal'))) {
    return new Error(t('invoices.apiErrorDiscountExceedsTotal'))
  }
  if (message.includes(t('invoices.apiErrorDiscountNegative'))) {
    return new Error(t('invoices.apiErrorDiscountNegative'))
  }
  if (code === '23503' || /foreign key|violates foreign key/i.test(message)) {
    return new Error(fkMessage ?? t('common.deleteBlockedByLinks'))
  }
  if (error instanceof Error) return error
  return new Error(fallback)
}

/** نص خطأ آمن للعرض من أي قيمة مرمية (COD-3: كانت 5 نسخ متطابقة في الشيتات) */
export function errText(e: unknown): string {
  return e instanceof Error ? e.message : t('common.unexpectedError')
}

// أنماط رسائل خام لا تصل للمستخدم أبدًا: أخطاء متصفح/شبكة، وأكواد
// منصة تقنية، ورسائل قيود قاعدة — كلها تُستبدل بالرسالة المصممة.
const RAW_ERROR_PATTERNS: RegExp[] = [
  /failed to fetch/i,
  /networkerror/i,
  /load failed/i,
  /fetch failed/i,
  /user aborted/i,
  /signal is aborted/i,
  /timeout of \d+\s*ms exceeded/i,
  /PGRST\d+/i,
  /\bJWT\b/i,
  /unexpected token/i,
  /JSON\.parse/i,
  /permission denied for/i,
  /violates .* constraint/i,
  /duplicate key/i,
  /null value in column/i,
  /does not exist/i,
  /invalid input syntax/i,
]

/**
 * رسالة خطأ آمنة للعرض في حالات فشل القراءة وقراءة الملفات
 * (جولة بوس الداخلية 2026-12-04 — BR2-D02/BR-D07): الرسائل المصممة
 * القادمة من طبقات الترجمة/التصنيف (friendlyDbError وأخواتها) تمر
 * كما هي، وأي رسالة خام بأنماط RAW_ERROR_PATTERNS تُستبدل بالرسالة
 * الاحتياطية المصممة — قاعدة «لا خطأ خام أبدًا».
 */
export function displayErrorMessage(error: unknown, fallback: string): string {
  if (!(error instanceof Error)) return fallback
  const message = error.message
  if (!message) return fallback
  if (RAW_ERROR_PATTERNS.some((p) => p.test(message))) return fallback
  return message
}
