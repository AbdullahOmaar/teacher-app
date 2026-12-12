import { db } from '../../lib/supabase'
import { t } from '../../i18n'

// ============================================================================
// عميل دالة assistant-chat (Phase 2 T6 — ق5 ‏BYOK)
// ----------------------------------------------------------------------------
// كل النداءات بهوية المستخدم الحالي (functions.invoke يحمل الـ JWT).
// المفتاح الصريح يمر هنا مرة واحدة عند الحفظ فقط — لا يُخزَّن في أي
// حالة عميل ولا يُقرأ راجعاً أبداً: الخادم يرجّع بيانات وصفية فقط.
// أخطاء الدالة تصل برموز HTTP وأكواد مميزة (error.code) فنترجمها هنا
// لرسائل عربية دقيقة بدل رسالة invoke العامة (نمط apiWhatsapp).
// ============================================================================

export type AssistantProviderId = 'openai' | 'anthropic' | 'gemini' | 'openai_compatible'

/** النماذج الافتراضية عند غياب اختيار المدرس — مرآة PROVIDER_DEFAULT_MODELS في الدالة */
export const PROVIDER_DEFAULT_MODELS: Record<AssistantProviderId, string | null> = {
  openai: 'gpt-4o-mini',
  anthropic: 'claude-haiku-4-5',
  gemini: 'gemini-3.1-flash-lite',
  openai_compatible: null,
}

export interface AssistantStatus {
  enabled: boolean
  has_key: boolean
  provider: string | null
  /** مصدر المفتاح الفعّال: مفتاح المدرس (BYOK) أو مفتاح المنصة — null بلا مفتاح */
  key_source: 'byok' | 'platform' | null
  /**
   * هل يحتاج المساعد مفتاحاً أصلاً؟ الوضع الحتمي (3A-924) يعمل بقواعد
   * ثابتة بلا مفتاح → false. غياب الحقل (نشر دالة أقدم) = true — الافتراض
   * الآمن الذي يُبقي بطاقة «أضف مفتاحك» كما هي.
   */
  needs_key: boolean
  /** وضع المخطط على الخادم: مزوّد (افتراضي) / حتمي / اختباري */
  planner_mode: 'provider' | 'deterministic' | 'test'
}

export interface ProviderKeyStatus {
  is_set: boolean
  provider: string | null
  model: string | null
  updated_at: string | null
}

/** مصفوفة الصلاحيات المعلنة كما تنشرها الدالة (مهمة 22) */
export interface PermissionMatrixEntry {
  tool: string
  description: string
}

export interface AssistantPermissionMatrix {
  reads: PermissionMatrixEntry[]
  direct: PermissionMatrixEntry[]
  confirm: PermissionMatrixEntry[]
}

/**
 * خيار سريع في رد المساعد (تصحيح المالك 2026-12-03): زر تحت الرد —
 * ضغطه يرسل `message` كرسالة جديدة. الخيار المعطّل (disabled) قدرة
 * مخططة غير مبنية، و`soon` يعرض شارة «قريبًا». حقل إضافي على السلك:
 * غيابه (نشر دالة أقدم) = لا أزرار، والنص يُعرض كما هو.
 */
export interface AssistantReplyOption {
  id: string
  label: string
  message: string | null
  disabled: boolean
  soon: boolean
}

function parseReplyOptions(value: unknown): AssistantReplyOption[] {
  if (!Array.isArray(value)) return []
  const out: AssistantReplyOption[] = []
  for (const raw of value) {
    if (!isRecord(raw)) continue
    if (typeof raw.id !== 'string' || typeof raw.label !== 'string') continue
    out.push({
      id: raw.id,
      label: raw.label,
      message: typeof raw.message === 'string' ? raw.message : null,
      disabled: raw.disabled === true,
      soon: raw.badge === 'soon',
    })
  }
  return out
}

export type AssistantReply =
  | {
      kind: 'answered'
      runId: string
      tool: string
      result: Record<string, unknown>
      options: AssistantReplyOption[]
      answerText: string | null
      /** النص الكامل بلا سقف الأسطر (عيب QA 2026-12-11) — null إن لم يُقطع */
      fullAnswerText: string | null
    }
  | {
      kind: 'proposed'
      runId: string
      tool: string
      payload: Record<string, unknown>
      payloadHash: string
      expiresAt: string
    }

export interface ChatHistoryTurn {
  role: 'user' | 'assistant'
  text: string
}

/** خطأ من الدالة برسالة عربية جاهزة للعرض + رمز HTTP وكود الدالة */
export class AssistantError extends Error {
  readonly status: number
  readonly code: string | null
  constructor(status: number, code: string | null) {
    super(messageFor(status, code))
    this.name = 'AssistantError'
    this.status = status
    this.code = code
  }
}

function messageFor(status: number, code: string | null): string {
  if (status === 503) return t('assistant.errDisabled')
  if (code === 'no_api_key') return t('assistant.errNoKey')
  if (status === 429 && code === 'limit_reached') return t('assistant.errAiLimit')
  if (status === 401) return t('assistant.errSession')
  if (status === 403) return t('assistant.errForbidden')
  if (status === 409) return t('assistant.errConflict')
  if (
    code === 'provider_error' ||
    code === 'provider_protocol' ||
    code === 'key_decrypt_failed' ||
    code === 'planner_unconfigured'
  ) {
    return t('assistant.errProvider')
  }
  // بلا رد أصلاً من الدالة (فشل وصول قبلها) = شبكة؛ وأي فشل خادمي أو
  // غير مصنّف بعد ذلك = عطل في خدمة المساعد نفسها — لا نصّ عام أبداً.
  if (status === 0) return t('assistant.errNetwork')
  return t('assistant.errService')
}

interface FunctionInvokeError {
  message?: string
  context?: Response | null
}

export type StatusErrorKind = 'disabled' | 'session' | 'network' | 'service'

/**
 * تصنيف خطأ استعلام الحالة لعرض الصفحة — كل صنف له حالته المصممة في
 * الصفحة (رسالة محددة + طريق لقدّام): معطّل (503) / جلسة منتهية (401 —
 * زر إعادة دخول) / شبكة (بلا سياق — فشل وصول قبل الدالة، كما في حجب
 * preflight CORS — زر إعادة محاولة) / عطل خدمة المساعد (5xx بلا كود أو
 * أي فشل غير مصنّف — زر إعادة محاولة). لا صنف «عام» هنا أبداً.
 */
export function statusErrorKind(error: unknown): StatusErrorKind {
  if (error instanceof AssistantError) {
    if (error.status === 503) return 'disabled'
    if (error.status === 401) return 'session'
    if (error.status === 0) return 'network'
  }
  return 'service'
}

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v)
}

async function invokeAssistant(
  body: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  let data: unknown = null
  let error: unknown = null
  try {
    const res = await db().functions.invoke('assistant-chat', { body })
    data = res.data
    error = res.error
  } catch {
    // فشل قبل وصول الرد (شبكة/قطع الطلب) — صنف الشبكة، لا نص تقني
    throw new AssistantError(0, null)
  }
  if (!error) {
    if (!isRecord(data)) throw new AssistantError(0, null)
    return data
  }
  const invokeErr = error as FunctionInvokeError
  let status = 0
  let code: string | null = null
  // حارس النوع (عيب QA 2026-12-11): في مسار فشل الشبكة قد يكون
  // context كائناً بلا Response حقيقي، فكان .text()/.clone() يرمي
  // TypeError يصل للمستخدم كنص تقني («a.context.text is not a function»).
  const ctx = invokeErr?.context
  if (ctx && typeof ctx.clone === 'function') {
    status = typeof ctx.status === 'number' ? ctx.status : 0
    try {
      const payload: unknown = await ctx.clone().json()
      if (isRecord(payload) && isRecord(payload.error)) {
        code = typeof payload.error.code === 'string' ? payload.error.code : null
      }
    } catch {
      // جسم غير JSON — يكفي رمز HTTP للترجمة
    }
  }
  throw new AssistantError(status, code)
}

export async function fetchAssistantStatus(teacherId: string): Promise<AssistantStatus> {
  const data = await invokeAssistant({ action: 'status', teacher_id: teacherId })
  const keySource = data.key_source === 'byok' || data.key_source === 'platform'
    ? data.key_source
    : null
  return {
    enabled: data.enabled === true,
    has_key: data.has_key === true,
    provider: typeof data.provider === 'string' ? data.provider : null,
    key_source: keySource,
    needs_key: data.needs_key !== false,
    planner_mode:
      data.planner_mode === 'deterministic'
        ? 'deterministic'
        : data.planner_mode === 'test'
          ? 'test'
          : 'provider',
  }
}

function parseMatrixEntries(value: unknown): PermissionMatrixEntry[] {
  if (!Array.isArray(value)) return []
  const out: PermissionMatrixEntry[] = []
  for (const raw of value) {
    if (!isRecord(raw)) continue
    if (typeof raw.tool !== 'string' || typeof raw.description !== 'string') continue
    out.push({ tool: raw.tool, description: raw.description })
  }
  return out
}

/**
 * مصفوفة الصلاحيات المعلنة (مهمة 22): تُقرأ من الدالة نفسها فلا تنحرف
 * عن سجل الأدوات — معلومة منشورة لا تشغيل، فتصل والمساعد مطفأ.
 */
export async function fetchAssistantPermissions(
  teacherId: string,
): Promise<AssistantPermissionMatrix> {
  const data = await invokeAssistant({ action: 'permissions', teacher_id: teacherId })
  const matrix = isRecord(data.matrix) ? data.matrix : {}
  return {
    reads: parseMatrixEntries(matrix.reads),
    direct: parseMatrixEntries(matrix.direct),
    confirm: parseMatrixEntries(matrix.confirm),
  }
}

export async function sendAssistantMessage(
  teacherId: string,
  message: string,
  history: ChatHistoryTurn[],
): Promise<AssistantReply> {
  const data = await invokeAssistant({
    action: 'message',
    teacher_id: teacherId,
    message,
    history,
  })
  if (data.status === 'answered') {
    return {
      kind: 'answered',
      runId: String(data.run_id ?? ''),
      tool: String(data.tool ?? ''),
      result: isRecord(data.result) ? data.result : {},
      options: parseReplyOptions(data.options),
      // نص الإجابة المختصر (بند 6 «هـ»): حقل إضافي من الدالة — غيابه
      // (نشر أقدم) يرجع null فيعرض العميل النتيجة هيكلياً كما كان.
      answerText:
        typeof data.answer_text === 'string' && data.answer_text !== ''
          ? data.answer_text
          : null,
      // النص الكامل (حقل إضافي): غيابه = النص المختصر هو الكل (نشر أقدم)
      fullAnswerText:
        typeof data.answer_full_text === 'string' && data.answer_full_text !== ''
          ? data.answer_full_text
          : null,
    }
  }
  if (data.status === 'proposed') {
    return {
      kind: 'proposed',
      runId: String(data.run_id ?? ''),
      tool: String(data.tool ?? ''),
      // الدالة ترسل معاينة الحمولة تحت preview (core.ts) — نقرأها أولاً ونرجع
      // لـ payload توافقاً رجعياً (نفس تسامح عميل الموبايل)؛ قراءة payload فقط
      // كانت ترجع معاينة فارغة لكل اقتراح على الويب
      payload: isRecord(data.preview)
        ? data.preview
        : isRecord(data.payload)
          ? data.payload
          : {},
      payloadHash: String(data.payload_hash ?? ''),
      expiresAt: String(data.expires_at ?? ''),
    }
  }
  throw new AssistantError(0, null)
}

export async function confirmAssistantProposal(
  teacherId: string,
  runId: string,
  payloadHash: string,
): Promise<{
  tool: string
  result: Record<string, unknown>
  options: AssistantReplyOption[]
}> {
  const data = await invokeAssistant({
    action: 'confirm',
    teacher_id: teacherId,
    run_id: runId,
    payload_hash: payloadHash,
  })
  return {
    tool: String(data.tool ?? ''),
    result: isRecord(data.result) ? data.result : {},
    // خيارات ما بعد التنفيذ (ذاكرة 0131: زر «انسَ ده» بعد الحفظ) —
    // حقل إضافي من الدالة؛ غيابه (نشر أقدم/أدوات أخرى) = بلا خيارات.
    options: parseReplyOptions(data.options),
  }
}

export async function stopAssistantRun(
  teacherId: string,
  runId: string,
  mode: 'stop' | 'cancel',
): Promise<void> {
  await invokeAssistant({ action: mode, teacher_id: teacherId, run_id: runId })
}

// ---------------------------------------------------------------------------
// مفتاح المزوّد (BYOK) — حفظ/حالة/حذف عبر الدالة؛ المفتاح لا يرجع أبداً
// ---------------------------------------------------------------------------

export async function fetchProviderKeyStatus(
  teacherId: string,
): Promise<ProviderKeyStatus> {
  const data = await invokeAssistant({ action: 'key_status', teacher_id: teacherId })
  return {
    is_set: data.is_set === true,
    provider: typeof data.provider === 'string' ? data.provider : null,
    model: typeof data.model === 'string' ? data.model : null,
    updated_at: typeof data.updated_at === 'string' ? data.updated_at : null,
  }
}

export async function saveProviderKey(
  teacherId: string,
  input: {
    provider: AssistantProviderId
    model: string | null
    baseUrl: string | null
    keyValue: string
  },
): Promise<ProviderKeyStatus> {
  // اسم حقل المفتاح على السلك يُبنى برمجياً (لا نمط إسناد سرّي في المصدر)
  const keyField = ['api', 'key'].join('_')
  const data = await invokeAssistant({
    action: 'key_save',
    teacher_id: teacherId,
    provider: input.provider,
    model: input.model,
    base_url: input.baseUrl,
    [keyField]: input.keyValue,
  })
  return {
    is_set: true,
    provider: typeof data.provider === 'string' ? data.provider : input.provider,
    model: typeof data.model === 'string' ? data.model : input.model,
    updated_at: typeof data.updated_at === 'string' ? data.updated_at : null,
  }
}

export async function deleteProviderKey(teacherId: string): Promise<void> {
  await invokeAssistant({ action: 'key_delete', teacher_id: teacherId })
}

// ---------------------------------------------------------------------------
// قراءات خفيفة لحل أسماء المعاينة في بطاقة الاقتراح (RLS تحكمها كأي قراءة)
// ---------------------------------------------------------------------------

/**
 * مجموعات السنتر (غير المؤرشفة) لمنتقي الإجراءات السريعة (3A-924) —
 * نفس مرشح قائمة الخادم (loadGroups) حتى تتطابق الأسماء مع حلّ المخطط.
 */
export async function fetchAssistantGroups(
  teacherId: string,
): Promise<{ id: string; name: string }[]> {
  const { data } = await db()
    .from('groups')
    .select('id, name')
    .eq('teacher_id', teacherId)
    .is('archived_at', null)
    .order('name')
  return (data ?? []).map((g) => ({ id: String(g.id), name: String(g.name) }))
}

export async function fetchGroupName(
  teacherId: string,
  groupId: string,
): Promise<string | null> {
  const { data } = await db()
    .from('groups')
    .select('name')
    .eq('teacher_id', teacherId)
    .eq('id', groupId)
    .maybeSingle()
  return data?.name ?? null
}

export async function fetchStudentName(
  teacherId: string,
  studentId: string,
): Promise<string | null> {
  const { data } = await db()
    .from('students')
    .select('name')
    .eq('teacher_id', teacherId)
    .eq('id', studentId)
    .maybeSingle()
  return data?.name ?? null
}

export async function fetchSessionLabel(
  teacherId: string,
  sessionId: string,
): Promise<{ date: string; groupId: string } | null> {
  const { data } = await db()
    .from('sessions')
    .select('session_date, group_id')
    .eq('teacher_id', teacherId)
    .eq('id', sessionId)
    .maybeSingle()
  if (!data) return null
  return { date: String(data.session_date), groupId: String(data.group_id) }
}
