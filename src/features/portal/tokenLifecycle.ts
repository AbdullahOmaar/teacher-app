import { db } from '../../lib/supabase'
import { brandLogoUrl, isValidAccent } from '../../lib/brand'
import type { Database } from '../../types/database'
import { parseGroupSlots } from '../groups/slots'

// ===========================================================================
// دورة حياة توكنات الروابط الموقّعة — وحدة مشتركة بين بوابة ولي الأمر
// (portal/api.ts) وبوابة الطالب (student-portal/api.ts) — COD-3 / 3A-362.
//
// البوابتان تتشاركان الشكل نفسه حرفياً: رمز خام ← هاش SHA-256 ← انتهاء
// بمدة يحددها المدرس (3A-385؛ الافتراضي 30 يوماً) ← إدراج (التوليد لا
// يُبطل أي رابط قائم — الرابط يموت بانتهائه أو بإلغاء صريح من المدرس
// فقط، إصلاح 2026-11-28)؛ جلب/إلغاء بنفس الاستعلامات؛
// قراءة بالرمز عبر RPC؛ وPush بنفس الشكل مع اختلاف أسماء الـ RPC فقط.
// الفروق الحقيقية (اسم الجدول، أعمدة الإدراج الزائدة مثل guardian_id،
// باني الرابط، أسماء RPC) تُمرَّر هنا كبرمترات — صفر تغيير سلوكي:
// أسماء الجداول والأعمدة وقيم الانتهاء وأسماء الـ RPC وسلاسل الروابط
// الناتجة تبقى مطابقة بايتاً لما كانت عليه في كل بوابة.
//
// generateRawToken/sha256Hex تبقيان في portal/api.ts كما هما (مصدرهما
// الأصلي) وتُمرَّران هنا كدوال محقونة حتى لا تنشأ تبعية دائرية.
// ===========================================================================

/** صلاحية رابط البوابة بالأيام — الافتراضي المعتمد عند الإطلاق (مشترك) */
export const TOKEN_TTL_DAYS = 30

/** مدد مقترحة جاهزة في واجهة اختيار مدة الرابط (3A-385) */
export const TTL_PRESET_DAYS = [7, 30, 90, 180, 365] as const

/**
 * كشف خطأ منع قاعدة البيانات (RLS — 42501 / HTTP 403): كتابة رفضتها
 * سياسة أمان (مثلاً مساعد يحاول الكتابة على جدول للمالك فقط — MR-D51:
 * ‏POST على guardians يرجع 403). النص الخام لا يصل للمستخدم أبداً؛
 * المستدعي يترجمه لرسالة مصممة («للمالك فقط»).
 */
export function isForbiddenDbError(error: unknown): boolean {
  if (!error || typeof error !== 'object') return false
  const code = (error as { code?: unknown }).code
  const status = (error as { status?: unknown }).status
  const message = (error as { message?: unknown }).message
  if (code === '42501' || status === 403) return true
  return typeof message === 'string' && message.toLowerCase().includes('row-level security')
}

/**
 * ضبط مدة رابط قادمة من أي مصدر (إعداد محفوظ/اختيار واجهة) لعدد صحيح
 * بين 1 و365 يوماً — مطابق لفحص قاعدة البيانات في 0037 حرفياً؛ القيم
 * الفاسدة تسقط للافتراضي 30 بدل كسر توليد الرابط.
 */
export function clampTtlDays(v: unknown): number {
  if (v === null || v === undefined || v === '') return TOKEN_TTL_DAYS
  const n = Math.floor(Number(v))
  if (!Number.isFinite(n)) return TOKEN_TTL_DAYS
  return Math.min(365, Math.max(1, n))
}

/** لحظة انتهاء رابط يُنشأ الآن بمدة معينة — مصدر الحقيقة الوحيد لحساب expires_at عند التوليد */
export function tokenExpiresAt(ttlDays: number, nowMs: number = Date.now()): string {
  return new Date(nowMs + clampTtlDays(ttlDays) * 24 * 60 * 60 * 1000).toISOString()
}

// ---------------------------------------------------------------------------
// أقسام البوابتين القابلة للإخفاء بقرار المدرس (3A-385 — هجرة 0037/0038):
// مفاتيح خريطة sections القادمة داخل حمولة العرض من الخادم.
// ---------------------------------------------------------------------------

export const GUARDIAN_SECTION_KEYS = ['attendance', 'scores', 'notes', 'money', 'groups'] as const
export const STUDENT_SECTION_KEYS = ['schedule', 'homework', 'grades', 'money', 'content'] as const
export type GuardianSectionKey = (typeof GUARDIAN_SECTION_KEYS)[number]
export type StudentSectionKey = (typeof STUDENT_SECTION_KEYS)[number]

/**
 * تطبيع خريطة أقسام من حمولة RPC: لا يُخفى قسم إلا بقيمة false صريحة —
 * الغياب (حمولة أقدم من 0038) أو أي قيمة شاذة = القسم ظاهر، وهو
 * السلوك الحالي حرفياً قبل إعادة التصميم.
 */
export function normalizeSections<K extends string>(
  raw: unknown,
  keys: readonly K[],
): Record<K, boolean> {
  const src =
    typeof raw === 'object' && raw !== null ? (raw as Record<string, unknown>) : {}
  const out = {} as Record<K, boolean>
  for (const k of keys) out[k] = src[k] !== false
  return out
}

/** جداول التوكنات القابلة للتوحيد هنا — توكنات الامتحانات/التسجيل خارج النطاق */
export type TokenTable = 'guardian_access_tokens' | 'student_access_tokens'

/** صف توكن بالحد الأدنى المشترك بين الجدولين (للعرض وحساب الحالة) */
export interface TokenRowLike {
  revoked_at: string | null
  expires_at: string
}

/** حالة رابط للعرض: ملغي صراحة، أو منتهٍ بمرور وقته، أو نشط */
export function tokenStatusOf(row: TokenRowLike): 'active' | 'expired' | 'revoked' {
  if (row.revoked_at) return 'revoked'
  if (new Date(row.expires_at).getTime() <= Date.now()) return 'expired'
  return 'active'
}

/** أقصى عدد صفوف روابط تُعرض في الشيت قبل طيّ الباقي خلف «عرض المزيد» (D5) */
export const TOKEN_ROWS_PREVIEW_COUNT = 20

/**
 * طوابع العرض الآمنة لسجل الروابط (D4): ‏created_at تُضبط خادمياً أما
 * ‏expires_at/revoked_at فيُحسبان من ساعة المتصفح (tokenExpiresAt و
 * ‏revokeTokenRow) — فأي تشغيل بساعة عميل فاسدة/مجمّدة (جولات الفحص
 * الآلي على الديمو جمّدت ساعة المتصفح عند 2026-11-21 فامتلأت القاعدة
 * بآلاف الصفوف: revoked_at قبل created_at، وexpires_at ثابتة عند
 * أساس التجميد + 30 يوماً) يخزّن قيماً مستحيلة. العرض لا يعيد كتابة
 * البيانات، لكنه لا يرسم قيمة مستحيلة أبداً: الطابع الفاسد يسقط
 * ويبقى وصف الحالة (ملغي/منتهي) من tokenStatusOf كما هو.
 */
/** تاريخ الإلغاء القابل للعرض — null إن غاب أو سبق الإنشاء (قيمة فاسدة) */
export function displayRevokedAt(row: { created_at: string; revoked_at: string | null }): string | null {
  if (!row.revoked_at) return null
  return new Date(row.revoked_at).getTime() >= new Date(row.created_at).getTime()
    ? row.revoked_at
    : null
}

/** تاريخ الانتهاء القابل للعرض — null إن لم يأتِ بعد الإنشاء (قيمة فاسدة) */
export function displayExpiresAt(row: { created_at: string; expires_at: string }): string | null {
  return new Date(row.expires_at).getTime() > new Date(row.created_at).getTime()
    ? row.expires_at
    : null
}

/** تحويل قيمة رقمية قادمة من RPC (نص أو رقم) لرقم آمن — 0 عند الفساد */
export function num(v: unknown): number {
  const n = typeof v === 'string' ? parseFloat(v) : (v as number)
  return Number.isFinite(n) ? n : 0
}

// ---------------------------------------------------------------------------
// تطبيع الهوية البيضاء — كانت كتلة متطابقة بايتاً داخل
// fetchPortalOverview وfetchStudentPortalOverview.
// ---------------------------------------------------------------------------

/** قسم brand الخام كما يأتي داخل حمولة الـ RPC (كل الحقول اختيارية) */
export interface RawPortalBrand {
  name?: string | null
  teacher_name?: string | null
  logo_path?: string | null
  accent?: string | null
  show_mascot?: boolean | null
}

/** الهوية البيضاء بعد التطبيع — شكل موحّد للبوابتين */
export interface NormalizedPortalBrand {
  /** اسم السنتر التجاري، وإلا اسم المدرس، وإلا null (العنوان الافتراضي) */
  name: string | null
  /** رابط الشعار العام أو null */
  logo_url: string | null
  /** لون اللهجة #RRGGBB (حروف صغيرة) أو null */
  accent: string | null
  /**
   * إظهار دُفّي عند مدرس السنتر (0029): لا يُخفى إلا بقيمة false
   * صريحة — الغياب/القيم الشاذة تسقط للافتراضي true كما في 0028.
   */
  show_mascot: boolean
}

/**
 * تطبيع قسم الهوية البيضاء من حمولة الـ RPC: الاسم التجاري يتقدم اسم
 * المدرس، والشعار يُبنى رابطه العام من مساره، واللهجة تُمرَّر بعد
 * التحقق من صيغتها — غياب قسم brand كله (نسخة RPC أقدم) يسقط
 * للافتراضي بلا كسر.
 */
export function normalizePortalBrand(raw: RawPortalBrand | null | undefined): NormalizedPortalBrand {
  return {
    name: raw?.name?.trim() || raw?.teacher_name?.trim() || null,
    logo_url: brandLogoUrl(raw?.logo_path),
    accent: isValidAccent(raw?.accent) ? raw.accent.toLowerCase() : null,
    show_mascot: raw?.show_mascot !== false,
  }
}

// ---------------------------------------------------------------------------
// جهة المدرس — إنشاء/جلب/إلغاء
// ---------------------------------------------------------------------------

interface CreateTokenLinkDeps {
  /** مولّد الرمز الخام وهاشّه — محقونتان من portal/api.ts (مصدرهما الأصلي) */
  generateRawToken: () => string
  sha256Hex: (text: string) => Promise<string>
}

export interface CreateTokenLinkInput extends CreateTokenLinkDeps {
  table: TokenTable
  teacherId: string
  studentId: string
  /** مدة صلاحية الرابط بالأيام يختارها المدرس (3A-385) — غيابها = الافتراضي 30 */
  ttlDays?: number
  /** أعمدة إدراج إضافية خاصة بالبوابة (مثل guardian_id لبوابة ولي الأمر) */
  extraInsert?: Record<string, string>
  /** باني الرابط العام الخاص بالبوابة — يستلم الرمز الخام ويعيد الرابط الكامل */
  buildLink: (rawToken: string) => string
}

/**
 * توليد رابط جديد: رمز عشوائي في العميل → هاش SHA-256 فقط يُرسل ويُخزّن،
 * **ويُبطل كل روابط نفس الطالب الحية في نفس البوابة** (revoked_at = now())
 * قبل الإدراج.
 *
 * قرار 2026-12-13 (يلغي قرار 2026-11-28): التوليد لم يبقَ إضافيًا. السبب:
 * الرابط القديم كان يفضل يفتح بيانات الطالب ٣٠ يوم بعد توليد بديل — أي رابط
 * متسرب على واتساب أو جهاز مشترك يفضل شغال. الرابط الجديد هو الوحيد الحيّ.
 *
 * النطاق مقصور على روابط نفس الطالب في نفس البوابة (teacher_id + student_id
 * + revoked_at is null) — لا يمسّ روابط طالب آخر ولا أي جدول تاني.
 *
 * تاريخ لازم يتقال: 2026-11-28 اتلغى الإبطال-عند-التوليد لأن إعادة التوليد
 * (حتى من جلسة تانية) كانت بتقتل رابط الطالب فورًا. القرار الحالي يعيده
 * بقصد، والفرق إن الشيت بيبلّغ المدرس إن الرابط القديم اتلغى.
 *
 * يعيد الرابط الكامل وتاريخ الانتهاء.
 */
export async function createTokenLink(input: CreateTokenLinkInput): Promise<{ link: string; expiresAt: string }> {
  const supa = db()
  const rawToken = input.generateRawToken()
  const tokenHash = await input.sha256Hex(rawToken)
  const expiresAt = tokenExpiresAt(input.ttlDays ?? TOKEN_TTL_DAYS)

  // 2026-12-12: الرابط الجديد بيقتل القديم — قبل الإدراج، عشان مفيش لحظة
  // يكون فيها رابطين حيّين لنفس الطالب في نفس البوابة.
  await revokeActiveTokensForStudent(input.table, input.teacherId, input.studentId)

  const { error: insErr } = await supa.from(input.table).insert({
    teacher_id: input.teacherId,
    student_id: input.studentId,
    ...(input.extraInsert ?? {}),
    token_hash: tokenHash,
    expires_at: expiresAt,
  })
  if (insErr) throw insErr

  return { link: input.buildLink(rawToken), expiresAt }
}

/**
 * سقف قراءة روابط المدرس في صفحة إدارة البوابة: الصفحة كانت تعلّق على
 * الـskeleton أكتر من ٤٠ ثانية لأنها كانت بتجيب **كل** صفوف التوكنات
 * للمدرس بلا حد (آلاف الصفوف من الروابط الملغاة والمنتهية) — والصفحة
 * أصلاً مش بتستخدم غير الروابط النشطة.
 */
export const TEACHER_TOKENS_MAX_ROWS = 1000
/** مهلة قراءة روابط المدرس — بعدها خطأ ظاهر بدل تعليق أبدي على الـskeleton */
export const TEACHER_TOKENS_TIMEOUT_MS = 15000

export interface FetchTokenRowsOptions {
  /** الروابط النشطة فقط (غير ملغاة وغير منتهية) — استعلام أصغر بكثير */
  activeOnly?: boolean
  /** سقف عدد الصفوف */
  limit?: number
  /** مهلة القراءة — انتهاؤها خطأ بدل انتظار مفتوح */
  timeoutMs?: number
}

/** جلب صفوف توكنات (طالب واحد عند تمرير studentId، وإلا كل روابط المدرس) — بلا عمود الهاش */
export async function fetchTokenRows<Row>(
  table: TokenTable,
  cols: string,
  teacherId: string,
  studentId?: string,
  options: FetchTokenRowsOptions = {},
): Promise<Row[]> {
  let query = db().from(table).select(cols).eq('teacher_id', teacherId)
  if (studentId !== undefined) query = query.eq('student_id', studentId)
  if (options.activeOnly) {
    query = query.is('revoked_at', null).gt('expires_at', new Date().toISOString())
  }
  if (options.limit !== undefined) query = query.limit(options.limit)
  if (options.timeoutMs !== undefined) query = query.abortSignal(AbortSignal.timeout(options.timeoutMs))
  const { data, error } = await query.order('created_at', { ascending: false })
  if (error) throw error
  return (data ?? []) as unknown as Row[]
}

/**
 * مهلة إلغاء رابط (MR-D66): بلا مهلة يبقى زر «إلغاء الرابط» معطّلاً
 * إلى الأبد عند تعليق الشبكة/القاعدة — الطفرة لا تنتهي أبداً فلا يظهر
 * توست الخطأ المصمّم ولا يعود الزر قابلاً للضغط (بلاغ سند الحي
 * 06:06 — اتكرر مرتين على البناء الحي 506c57fe). 8ث = سابقة
 * ADMIN_GATE_TIMEOUT_MS نفسها؛ الإلغاء الصحي قيس 196ms والقراءات
 * البطيئة السليمة حتى ~4.5ث. انتهاء المهلة خطأ يصعد كأي فشل فيصله
 * توست «حصلت مشكلة في إلغاء الرابط — حاول تاني» ويعود الزر للعمل؛
 * وإعادة المحاولة آمنة لأن التحديث محروس بـ revoked_at IS NULL
 * (صف ملغي أصلاً = نجاح بلا تغيير).
 */
export const REVOKE_TOKEN_TIMEOUT_MS = 8000

/**
 * إلغاء كل روابط الطالب الحية في بوابة واحدة (revoked_at = now()).
 * يُستدعى من createTokenLink قبل الإدراج: توليد رابط جديد يُلغي الروابط
 * النشطة السابقة لنفس الطالب في نفس الجدول (طالب أو ولي أمر) — قرار
 * سند 2026-12-12 بعد ما اتأكد إن الرابط القديم كان بيفضل شغال ٣٠ يوم.
 * تحديث واحد على الصفوف الحية بس (revoked_at IS NULL) — الملغى مسبقًا
 * مايتلمسش، وسجل التدقيق يفضل سليم.
 */
export async function revokeActiveTokensForStudent(
  table: TokenTable,
  teacherId: string,
  studentId: string,
  timeoutMs: number = REVOKE_TOKEN_TIMEOUT_MS,
): Promise<void> {
  const { error } = await db()
    .from(table)
    .update({ revoked_at: new Date().toISOString() })
    .abortSignal(AbortSignal.timeout(timeoutMs))
    .eq('teacher_id', teacherId)
    .eq('student_id', studentId)
    .is('revoked_at', null)
  if (error) throw error
}

/** إلغاء رابط (revoked_at) — لا حذف: سجل التوكن يبقى للتدقيق */
export async function revokeTokenRow(
  table: TokenTable,
  teacherId: string,
  tokenId: string,
  timeoutMs: number = REVOKE_TOKEN_TIMEOUT_MS,
): Promise<void> {
  const { error } = await db()
    .from(table)
    .update({ revoked_at: new Date().toISOString() })
    .abortSignal(AbortSignal.timeout(timeoutMs))
    .eq('teacher_id', teacherId)
    .eq('id', tokenId)
    .is('revoked_at', null)
  if (error) throw error
}

// ---------------------------------------------------------------------------
// Push — نفس الشكل في البوابتين، أسماء الـ RPC تُمرَّر كبرمترات
// (portal_push_* مقابل student_portal_push_*).
// ---------------------------------------------------------------------------

export type PushRpcName =
  | 'portal_push_status'
  | 'portal_push_subscribe'
  | 'portal_push_unsubscribe'
  | 'student_portal_push_status'
  | 'student_portal_push_subscribe'
  | 'student_portal_push_unsubscribe'

/** وسيطات RPC باسمها المولّد من المخطط الحي (COD-1) — كل بوابة تُدقَّق وسيطاتها */
type PushRpcArgs<N extends PushRpcName> = Database['public']['Functions'][N]['Args']

/** حالة اشتراك Push لهذا المتصفح (نشط؟) عبر RPC الحالة الخاصة بالبوابة */
export async function fetchPushStatus<N extends PushRpcName>(
  rpc: N,
  params: PushRpcArgs<N>,
  mapError: (error: unknown) => string,
): Promise<boolean> {
  const { data, error } = await db().rpc(rpc, params)
  if (error) throw new Error(mapError(error))
  // تضييق تشغيلي بلا صبّ: RPC يرجع Json؛ الاشتراك موجود فقط حين
  // يكون كائناً فيه subscribed === true حرفياً (3A-377 — د)
  if (typeof data !== 'object' || data === null || Array.isArray(data)) return false
  const rec: Record<string, unknown> = data
  return rec.subscribed === true
}

/** تسجيل/إيقاف اشتراك Push عبر RPC البوابة — أي خطأ يُترجم بمترجم البوابة */
export async function callPushRpc<N extends PushRpcName>(
  rpc: N,
  params: PushRpcArgs<N>,
  mapError: (error: unknown) => string,
): Promise<void> {
  const { error } = await db().rpc(rpc, params)
  if (error) throw new Error(mapError(error))
}

// ---------------------------------------------------------------------------
// شارات الحضور — الشارات (badge) متطابقة بايتاً في البوابتين، ومفاتيح
// i18n (ومِن ثم التسميات المترجمة) تختلف فتُمرَّر كمفاتيح/تسميات.
// ---------------------------------------------------------------------------

export interface AttMetaLabels {
  p: string
  a: string
  l: string
  m: string
}

/** بناء خريطة شارات الحضور الأربع من تسميات البوابة المستدعية */
export function buildAttMeta(labels: AttMetaLabels): Record<string, { label: string; badge: string }> {
  return {
    p: { label: labels.p, badge: 'bg-ok/10 text-ok border-ok/30' },
    a: { label: labels.a, badge: 'bg-bad/10 text-bad border-bad/30' },
    l: { label: labels.l, badge: 'bg-warn/15 text-warn border-warn/40' },
    m: { label: labels.m, badge: 'bg-soft text-primary border-primary/30' },
  }
}

// ---------------------------------------------------------------------------
// رأس تطبيع العرض المشترك بين fetchPortalOverview و
// fetchStudentPortalOverview: الطالب + الهوية + نسبة الحضور + الرصيد +
// المجموعات — متطابقة بايتاً في البوابتين، وباقي أقسام العرض خاصة بكل
// بوابة فتبقى في مكانها.
// ---------------------------------------------------------------------------

interface PortalGroupLike {
  name: string
  days: number[]
  start_time: string
  room: string | null
  links: string[]
  /** مواعيد المجموعة الكاملة (0071) — غيابها (خادم أقدم) = اشتقاق من الأيام/الوقت */
  slots?: unknown
}

export interface OverviewHeadRaw {
  student: { name: string; code: string; grade: string | null }
  brand?: RawPortalBrand | null
  attendance_rate?: unknown
  balance?: unknown
  /** وجود أي فاتورة للطالب (0071). (QA-3) الغياب/null = غير معروف ⇒ «لا فواتير»
   * (مش «مسدد»): الحقل موجود في الخادم من 0071، فغيابه مش إثبات إن الطالب دفع. */
  has_invoices?: unknown
  groups?: PortalGroupLike[] | null
}

export function normalizeOverviewHead(raw: OverviewHeadRaw) {
  return {
    student: raw.student,
    brand: normalizePortalBrand(raw.brand),
    attendance_rate: raw.attendance_rate == null ? null : num(raw.attendance_rate),
    balance: num(raw.balance),
    has_invoices: raw.has_invoices === true,
    groups: (raw.groups ?? []).map((g) => ({
      name: g.name,
      days: (g.days ?? []).map((d) => Number(d)),
      start_time: g.start_time,
      // المواعيد الكاملة للعرض سطراً لكل موعد — مدة الاشتقاق الاحتياطي
      // 60 افتراضية لأن البوابتين تعرضان اليوم والوقت فقط لا المدة
      slots: parseGroupSlots(g.slots, {
        days: (g.days ?? []).map((d) => Number(d)),
        start_time: g.start_time,
        duration_minutes: 60,
      }),
      room: g.room ?? null,
      links: g.links ?? [],
    })),
  }
}
