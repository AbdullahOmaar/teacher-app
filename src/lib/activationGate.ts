import { t } from '../i18n'

/**
 * بوابة التفعيل (0091 — 3A-956): منطق العميل الخالص.
 *
 * النموذج: قبل تفعيل مساحة العمل (teachers.account_activated = false)
 * التصفّح والقراءة يعملان كالمعتاد، وأي محاولة تنفيذ (إنشاء/تعديل/حذف)
 * تقف عند رسالة التصميم الواحدة «حسابك لسه مش مفعّل — في انتظار موافقة
 * الإدارة». الإنفاذ الحقيقي خادمي (تريجر 0091 يرفض الكتابة نفسها) —
 * هذا المنطق طبقة ودّية استباقية فوقه، ورفض الخادم نفسه يصل بنفس
 * الرسالة عبر friendlyDbError.
 *
 * التفعيل الحاكم هو تفعيل مالك مساحة العمل النشطة: المالك يُقرأ من صف
 * مدرّسه مباشرة، والمساعد من RPC ‏workspace_activated (لا يقرأ صف
 * مضيفه بـRLS).
 */
export interface ActivationState {
  /** هل حالة التفعيل معروفة يقيناً؟ (لا مساحة/جارٍ التحميل = لا) */
  known: boolean
  /** المعنى صالح فقط عند known */
  activated: boolean
}

export const ACTIVATION_UNKNOWN: ActivationState = { known: false, activated: false }

export function resolveActivationState(input: {
  role: 'owner' | 'assistant' | null
  /** تفعيل السنتر النشط حين يكون المستخدم مالكه (من صف teachers) */
  ownAccountActivated?: boolean | null
  /** تفعيل السنتر المضيف حين يكون المستخدم مساعداً فيه (من الـ RPC) */
  hostActivated?: boolean | null
}): ActivationState {
  if (input.role === 'owner') {
    return input.ownAccountActivated == null
      ? ACTIVATION_UNKNOWN
      : { known: true, activated: input.ownAccountActivated }
  }
  if (input.role === 'assistant') {
    return input.hostActivated == null
      ? ACTIVATION_UNKNOWN
      : { known: true, activated: input.hostActivated }
  }
  return ACTIVATION_UNKNOWN
}

/** هل هذا الخطأ رفض بوابة التفعيل من الخادم؟ (علّامة 0091 في الرسالة) */
export function isActivationError(error: unknown): boolean {
  const raw = (error as { message?: unknown } | null)?.message
  const message = typeof raw === 'string' ? raw : error instanceof Error ? error.message : ''
  return /account_not_activated/i.test(message)
}

/**
 * حارس كتابة استباقي: true = نفّذ الإجراء، false = لا تنفّذ (والرسالة
 * المصمّمة أُظهرت عبر notify). الحالة غير المعروفة تمرّ (لا حبس
 * احترازي أثناء التحميل) — والخادم هو الحارس الأخير على أي حال،
 * ورفضه يصل بنفس الرسالة.
 */
export function guardWrite(
  state: ActivationState,
  notify: (message: string) => void,
): boolean {
  if (!state.known || state.activated) return true
  notify(t('common.accountNotActivated'))
  return false
}
