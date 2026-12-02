import { db } from '../../lib/supabase'
import { isMissingRpcFunction } from '../auth/api'

// ---------------------------------------------------------------------------
// قسم واتساب المنصة في لوحة الأدمن (0119 — فجوة الجرد ❌ #4):
// طبقة الإدارة اليومية لقناة واتساب المنصة فوق الأساس القائم بلا
// إعادة بناء: رقم المدرّس الخاص وإعداده الذاتي (0026)، مفتاح قتل
// الإرسال الآلي (0073)، وعدّاد الاستهلاك المرجعي messages_month
// (0062/0094) الذي يُقرأ هنا كما هو — لا عدّاد ثانٍ.
// • الرقم المسجّل مرجع Meta للعرض فقط (رقم عرض + معرّفات) — لا سرّ
//   ولا توكن في هذه الطبقة إطلاقاً؛ التسجيل الأول عند Meta دائماً.
// • الإرسال الحي يبقى مقفولاً بقرار المالك ق4: هذه الطبقة إدارة
//   وتجهيز وعدّ، ومفتاح القتل يُقرأ سياقاً ولا يُقلب من هنا.
// • كل قراءة تتحمّل غياب 0119 قبل بوابة التجميد (null → القسم
//   «قريباً» مصممة)؛ أفعال الكتابة بلا رجوع متسامح — فعل بلا دالة
//   موثّقة يفشل بخطأ مصمم ولا يمرّ بلا أثر تدقيق (نمط panel.ts).
// ---------------------------------------------------------------------------

/** إعدادات رقم منصة واتساب كما ترجع من platform_whatsapp_overview() */
export interface PlatformWhatsappSettings {
  /** رقم مسجّل فعلاً = phone_number_id غير خالٍ في القاعدة */
  registered: boolean
  displayNumber: string | null
  phoneNumberId: string | null
  wabaId: string | null
  /** علم تفعيل قناة المنصة (0119) — إدارة، لا يعني إرسالاً حياً */
  channelEnabled: boolean
  /** مفتاح قتل الإرسال الآلي (0073) — قراءة سياق فقط من هذا القسم */
  autoSendEnabled: boolean
  updatedAt: string | null
}

/** صف سنتر في قسم واتساب المنصة: حوكمة المنصة + استهلاكه وحدوده */
export interface WhatsappCentreRow {
  teacherId: string
  displayName: string
  handle: string | null
  /** مفتاح قناة المنصة لهذا السنتر (0119 — افتراضي مفعّل) */
  channelEnabled: boolean
  /** السقف الشهري الإداري (رسائل) — null = بلا سقف إداري */
  monthlyCap: number | null
  /** حد رسائل الباقة الفعّال (max_messages_month) — null = بلا حد */
  planMessagesLimit: number | null
  /** رسائل الشهر الحالي من العدّاد المرجعي (0062/0094) */
  messagesUsed: number
  /** للسنتر رقم Meta خاص مُعدّ في إعداده الذاتي (0026) */
  ownNumberConfigured: boolean
  /** مفتاح السنتر الذاتي لقناته الخاصة (0026) */
  ownChannelEnabled: boolean
}

/** حمولة القسم كاملة: الإعدادات + صفوف السناتر */
export interface PlatformWhatsappOverview {
  settings: PlatformWhatsappSettings
  centres: WhatsappCentreRow[]
}

/** قيمة عددية آمنة من حمولة jsonb: عدد صحيح ≥ 0 أو null */
function asCountOrNull(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? Math.floor(value)
    : null
}

function asTextOrNull(value: unknown): string | null {
  return typeof value === 'string' && value !== '' ? value : null
}

function asBool(value: unknown): boolean {
  return value === true
}

/** تحويل حمولة platform_whatsapp_overview() الخام إلى شكل العميل */
export function parsePlatformWhatsappOverview(
  data: unknown,
): PlatformWhatsappOverview {
  const root = (data ?? {}) as Record<string, unknown>
  const s = (root.settings ?? {}) as Record<string, unknown>
  const settings: PlatformWhatsappSettings = {
    registered: asBool(s.registered),
    displayNumber: asTextOrNull(s.display_number),
    phoneNumberId: asTextOrNull(s.phone_number_id),
    wabaId: asTextOrNull(s.waba_id),
    channelEnabled: asBool(s.channel_enabled),
    autoSendEnabled: asBool(s.auto_send_enabled),
    updatedAt: asTextOrNull(s.updated_at),
  }
  const centres: WhatsappCentreRow[] = []
  if (Array.isArray(root.centres)) {
    for (const item of root.centres) {
      const row = (item ?? {}) as Record<string, unknown>
      if (
        typeof row.teacher_id !== 'string' ||
        typeof row.display_name !== 'string'
      ) {
        continue
      }
      centres.push({
        teacherId: row.teacher_id,
        displayName: row.display_name,
        handle: asTextOrNull(row.handle),
        channelEnabled: asBool(row.channel_enabled),
        monthlyCap: asCountOrNull(row.monthly_cap),
        planMessagesLimit: asCountOrNull(row.plan_messages_limit),
        messagesUsed: asCountOrNull(row.messages_used) ?? 0,
        ownNumberConfigured: asBool(row.own_number_configured),
        ownChannelEnabled: asBool(row.own_channel_enabled),
      })
    }
  }
  return { settings, centres }
}

/**
 * السقف الفعّال الملزم لسنتر: الأدنى بين السقف الإداري وحد الباقة —
 * السقف الإداري يقف «فوق» حصة الباقة لا بديلاً عنها (خطة 2026-11-26).
 * null عندما لا يوجد أي سقف (استهلاك بلا حد).
 */
export function effectiveMonthlyCap(row: {
  monthlyCap: number | null
  planMessagesLimit: number | null
}): number | null {
  const caps = [row.monthlyCap, row.planMessagesLimit].filter(
    (c): c is number => typeof c === 'number',
  )
  return caps.length === 0 ? null : Math.min(...caps)
}

/** مستوى قرب الاستهلاك من السقف — عتبتا الخطة: 80% تنبيه، 100% بلوغ */
export type CapUsageLevel = 'ok' | 'warn' | 'full'

export interface CapUsageState {
  /** نسبة الاستهلاك من السقف (0–100+) — null بلا سقف */
  percent: number | null
  level: CapUsageLevel
}

/** حالة استهلاك سنتر مقابل سقفه الفعّال — قرار نقي للعرض */
export function capUsageState(input: {
  messagesUsed: number
  cap: number | null
}): CapUsageState {
  const { messagesUsed, cap } = input
  if (cap === null || cap <= 0) return { percent: null, level: 'ok' }
  const percent = Math.floor((messagesUsed / cap) * 100)
  if (messagesUsed >= cap) return { percent, level: 'full' }
  if (percent >= 80) return { percent, level: 'warn' }
  return { percent, level: 'ok' }
}

/** نتيجة تحقق نموذج رقم المنصة — مرآة تحقق الخادم في 0119 */
export type WhatsappNumberValidation =
  | 'ok'
  | 'display-required'
  | 'phone-id-required'

/**
 * تحقق نموذج تسجيل/تبديل الرقم: رقم العرض ومعرّف Meta يأتيان معاً
 * أو يُمسحان معاً (الإفراغ الكامل = مسح الرقم المسجّل)؛ نصف زوج
 * سجلّ ناقص لا يوجّه شيئاً فيُرفض هنا قبل الشبكة كما يرفضه الخادم.
 */
export function validateWhatsappNumberInput(input: {
  displayNumber: string
  phoneNumberId: string
}): WhatsappNumberValidation {
  const hasDisplay = input.displayNumber.trim() !== ''
  const hasPhoneId = input.phoneNumberId.trim() !== ''
  if (hasDisplay && !hasPhoneId) return 'phone-id-required'
  if (!hasDisplay && hasPhoneId) return 'display-required'
  return 'ok'
}

/** مدخل حفظ سقف/قناة سنتر — يطابق توقيع platform_whatsapp_set_centre */
export interface WhatsappCentreSettingsInput {
  teacherId: string
  channelEnabled: boolean
  monthlyCap: number | null
}

/**
 * تحويل نص حقل السقف في الواجهة إلى قيمة الإرسال: فارغ = بلا سقف
 * إداري (null)، رقم صحيح موجب = سقف، وغير ذلك خطأ صياغة يُرفض
 * محلياً قبل الشبكة (الخادم يرفضه أيضاً — دفاع مزدوج).
 */
export function parseMonthlyCapInput(
  raw: string,
): { ok: true; value: number | null } | { ok: false } {
  const trimmed = raw.trim()
  if (trimmed === '') return { ok: true, value: null }
  if (!/^\d+$/.test(trimmed)) return { ok: false }
  const value = Number(trimmed)
  if (!Number.isSafeInteger(value) || value < 1 || value > 1000000) {
    return { ok: false }
  }
  return { ok: true, value }
}

/**
 * قراءة القسم كاملة عبر platform_whatsapp_overview() — ترجع null
 * عند غياب الدالة (0119 لم تُطبَّق بعد → قسم «قريباً»)؛ أي خطأ آخر
 * يُرمى ليظهر كحالة خطأ مصممة.
 */
export async function fetchPlatformWhatsapp(): Promise<PlatformWhatsappOverview | null> {
  const { data, error } = await db().rpc('platform_whatsapp_overview')
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parsePlatformWhatsappOverview(data)
}

/** تسجيل/تبديل/مسح رقم المنصة عبر platform_whatsapp_set_number() */
export async function setPlatformWhatsappNumber(input: {
  displayNumber: string | null
  phoneNumberId: string | null
  wabaId: string | null
  channelEnabled: boolean
}): Promise<void> {
  const { error } = await db().rpc('platform_whatsapp_set_number', {
    p_display_number: input.displayNumber,
    p_phone_number_id: input.phoneNumberId,
    p_waba_id: input.wabaId,
    p_channel_enabled: input.channelEnabled,
  })
  if (error) throw error
}

/** ضبط قناة/سقف سنتر عبر platform_whatsapp_set_centre() */
export async function setWhatsappCentreSettings(
  input: WhatsappCentreSettingsInput,
): Promise<void> {
  const { error } = await db().rpc('platform_whatsapp_set_centre', {
    p_teacher_id: input.teacherId,
    p_channel_enabled: input.channelEnabled,
    p_monthly_cap: input.monthlyCap,
  })
  if (error) throw error
}
