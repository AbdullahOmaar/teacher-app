import { db } from '../../lib/supabase'
import { t } from '../../i18n'
import { friendlyDbError } from '../../lib/supabaseErrors'
import { brandLogoUrl, isValidAccent } from '../../lib/brand'
import type { EnrolmentLinkRow } from '../../types/database'
import { generateRawToken, sha256Hex } from '../portal/api'

// ===========================================================================
// صفحة الحجز/التسجيل العامة — Phase 5 خطوة 2 (migration ‏0019).
//
// رابط عام واحد لكل سنتر (/book?t=<rawToken>) يملأه ولي الأمر: اسم
// الطالب، موبايله، المجموعة المطلوبة، حصة تجريبية اختيارية، ملاحظات.
// الطلبات تهبط في group_waitlist بمصدر 'booking_page' وتظهر في واجهة
// مجموعة الطلب بقبول/حذف كسائر طلبات الانتظار.
//
// نموذج الرابط: التحقق العام بـSHA-256 hash فقط (نمط جداول توكنات
// البوابات/الامتحانات)، صف واحد لكل سنتر، بلا انتهاء زمني — التحكم
// بمفتاح التفعيل وبالتجديد الذي يستبدل الهاش فيبطل القديم فوراً.
// ومن 0111 (بند المالك 27) الرمز الخام محفوظ كمان في token_plain
// لاسترجاع المالك وحده من الإعدادات في أي وقت (الجدول بسياسات
// مالك فقط) — الرابط عنوان مشاركة عام بالتصميم، والبوابات الحساسة
// بتفضل بصمة فقط.
//
// جهة العامة (بلا جلسة — anon key + دالتا RPC فقط):
// enrolment_page_by_token تعيد الهوية البيضاء والمجموعات النشطة فقط
// (لا أسعار، لا أي بيانات طلاب)، وenrolment_submit_by_token تتحقق
// خادمياً من كل شيء (صيغة الموبايل المصري، المجموعة، حدود المعدل،
// honeypot) — لا وصول مباشر لأي جدول من anon إطلاقاً.
// ===========================================================================

const LINK_COLS = 'teacher_id, token_plain, enabled, last_used_at, created_at, updated_at'

/** رابط الحجز العام: /book?t=<rawToken> — السنتر يُعرَف بالتوكن وحده */
export function buildEnrolLink(origin: string, rawToken: string): string {
  return `${origin}/book?t=${encodeURIComponent(rawToken)}`
}

/**
 * رابط حجز مجموعة بعينها (بند المالك 29): نفس رمز السنتر + ‎?g=<groupId>‎ —
 * صفحة الحجز بتظبّط المجموعة دي وتقفل حقلها (الخادم بيتحقق من كل شيء
 * عند الإرسال كالمعتاد، والمعرّف الغريب/المؤرشف بيُتجاهل في الصفحة).
 */
export function buildGroupEnrolLink(origin: string, rawToken: string, groupId: string): string {
  return `${buildEnrolLink(origin, rawToken)}&g=${encodeURIComponent(groupId)}`
}

/**
 * رابط صفحة السنتر العامة (مهمة 12 — ج10-4): نفس رمز رابط الحجز ونفس
 * الـRPC، بمسار /centre بدل /book. يُشتق من رابط الحجز الكامل.
 * null إن لم يكن الرابط رابط حجز صالح البنية.
 */
export function buildCentreLink(bookUrl: string): string | null {
  try {
    const u = new URL(bookUrl)
    if (!u.pathname.endsWith('/book')) return null
    u.pathname = u.pathname.replace(/\/book$/, '/centre')
    return u.toString()
  } catch {
    return null
  }
}

// ---------------------------------------------------------------------------
// جهة المدرس (جلسة مصادقة — سياسة المالك فقط على enrolment_links)
// ---------------------------------------------------------------------------

/** حالة رابط حجز السنتر الحالي (بلا الهاش) — null إن لم يُولَّد بعد */
export async function fetchEnrolmentLink(teacherId: string): Promise<EnrolmentLinkRow | null> {
  const { data, error } = await db()
    .from('enrolment_links')
    .select(LINK_COLS)
    .eq('teacher_id', teacherId)
    .maybeSingle()
  if (error) throw error
  return data ?? null
}

/**
 * توليد رابط الحجز أو تجديده: رمز عشوائي جديد في العميل → هاشه
 * للتحقق العام + الرمز الخام في ‏token_plain لاسترجاع المالك فقط
 * (0111 — بند المالك 27: الرابط يبقى ظاهراً وقابلاً للنسخ/المشاركة
 * في أي وقت من الإعدادات؛ الجدول بسياسات مالك فقط فالخام لا يقرأه
 * غير المالك). التجديد يستبدل الاثنين فأي رابط قديم يبطل فوراً.
 * يعيد الرابط الكامل بالرمز الخام.
 */
export async function generateEnrolmentLink(teacherId: string): Promise<string> {
  const rawToken = generateRawToken()
  const tokenHash = await sha256Hex(rawToken)
  const { error } = await db()
    .from('enrolment_links')
    .upsert(
      {
        teacher_id: teacherId,
        token_hash: tokenHash,
        token_plain: rawToken,
        enabled: true,
        updated_at: new Date().toISOString(),
      },
      { onConflict: 'teacher_id' },
    )
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return buildEnrolLink(window.location.origin, rawToken)
}

/** تفعيل/تعطيل صفحة الحجز (الرابط نفسه يبقى صالحاً عند إعادة التفعيل) */
export async function setEnrolmentEnabled(teacherId: string, enabled: boolean): Promise<void> {
  const { error } = await db()
    .from('enrolment_links')
    .update({ enabled, updated_at: new Date().toISOString() })
    .eq('teacher_id', teacherId)
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
}

/** رسالة مشاركة الرابط على واتساب (اختيار الرقم من واتساب نفسه) */
export function enrolShareWaUrl(link: string, centreName: string | null): string {
  const name = centreName?.trim() ? t('enrol.apiShareCentrePart', { name: centreName.trim() }) : ''
  const msg = t('enrol.apiShareMsg', { name, link })
  return `https://wa.me/?text=${encodeURIComponent(msg)}`
}

// ---------------------------------------------------------------------------
// جهة العامة (بلا جلسة — anon key + RPC مقيدة الحقول فقط)
// ---------------------------------------------------------------------------

export interface EnrolBrand {
  name: string | null
  logo_url: string | null
  accent: string | null
}

interface EnrolGroupOption {
  id: string
  name: string
  days: number[]
  start_time: string
  duration_minutes: number
}

export interface EnrolPageData {
  brand: EnrolBrand
  groups: EnrolGroupOption[]
}

/** بيانات الصفحة العامة بالرمز الخام — الهوية والمجموعات النشطة فقط */
export async function fetchEnrolPage(rawToken: string): Promise<EnrolPageData> {
  const { data, error } = await db().rpc('enrolment_page_by_token', { p_token: rawToken })
  if (error) throw error
  if (!data) throw new Error('invalid or disabled link')
  return parseEnrolPagePayload(data)
}

/**
 * بيانات صفحة الحجز عبر سلاج الصفحة الشخصية (0074 — 3A-929): نفس
 * الحمولة والحاكم، والاعتماد هو سلاج صفحة عامة + مستحقة + رابط حجز
 * مفعّل (enrolment_page_by_profile) — مسار زر الحجز في ‎/t/:slug‎.
 */
export async function fetchEnrolPageByProfile(slug: string): Promise<EnrolPageData> {
  const { data, error } = await db().rpc('enrolment_page_by_profile', { p_slug: slug })
  if (error) throw error
  if (!data) throw new Error('invalid or disabled link')
  return parseEnrolPagePayload(data)
}

function parseEnrolPagePayload(data: unknown): EnrolPageData {
  const raw = data as {
    brand?: {
      name?: string | null
      teacher_name?: string | null
      logo_path?: string | null
      accent?: string | null
    } | null
    groups?: {
      id: string
      name: string
      days: number[]
      start_time: string
      duration_minutes: number
    }[]
  }
  return {
    brand: {
      name: raw.brand?.name?.trim() || raw.brand?.teacher_name?.trim() || null,
      logo_url: brandLogoUrl(raw.brand?.logo_path),
      accent: isValidAccent(raw.brand?.accent) ? raw.brand.accent.toLowerCase() : null,
    },
    groups: (raw.groups ?? []).map((g) => ({
      id: g.id,
      name: g.name,
      days: (g.days ?? []).map((d) => Number(d)),
      start_time: g.start_time,
      duration_minutes: Number(g.duration_minutes) || 0,
    })),
  }
}

export interface BookingInput {
  studentName: string
  guardianPhone: string
  groupId: string
  wantsTrial: boolean
  note: string | null
  /** حقل honeypot الخفي — يبقى فارغاً من البشر دائماً */
  honeypot: string
}

/** صيغة الموبايل المصري — نفس قاعدة الخادم (0019) للتحقق الفوري في النموذج */
export const EG_MOBILE_RE = /^01[0125][0-9]{8}$/

export function normalizeEgPhone(raw: string): string {
  return raw.replace(/[\s-]/g, '')
}

/**
 * تحقق حقل الموبايل في النموذج (ملاحظة مالك 2026-11-28): الرقم كما كتبه
 * ولي الأمر — بعد التطبيع — يطابق قاعدة الخادم نفسها. يُستخدم لربط الخطأ
 * بحقل الرقم نفسه بدل رسالة نموذج عامة.
 */
export function isValidEgMobile(raw: string): boolean {
  return EG_MOBILE_RE.test(normalizeEgPhone(raw))
}

/** إرسال طلب حجز عبر الـ RPC — التحقق الخادمي هو الحاكم النهائي */
export async function submitBooking(rawToken: string, input: BookingInput): Promise<void> {
  const { error } = await db().rpc('enrolment_submit_by_token', {
    p_token: rawToken,
    p_student_name: input.studentName,
    p_guardian_phone: input.guardianPhone,
    p_group_id: input.groupId,
    p_wants_trial: input.wantsTrial,
    // الوسيطان اختياريان بقيمة افتراضية NULL في المخطط: غيابهما ≡ تمرير
    // NULL حرفياً، فيُحوَّل null المحلي لغياب (COD-1 — بلا تغيير سلوكي)
    p_note: input.note ?? undefined,
    p_honeypot: input.honeypot ?? undefined,
  })
  if (error) throw error
}

/** إرسال طلب حجز عبر سلاج الصفحة الشخصية (0074) — نفس الحاكم والحدود */
export async function submitBookingByProfile(slug: string, input: BookingInput): Promise<void> {
  const { error } = await db().rpc('enrolment_submit_by_profile', {
    p_slug: slug,
    p_student_name: input.studentName,
    p_guardian_phone: input.guardianPhone,
    p_group_id: input.groupId,
    p_wants_trial: input.wantsTrial,
    p_note: input.note ?? undefined,
    p_honeypot: input.honeypot ?? undefined,
  })
  if (error) throw error
}

/**
 * استخراج رسالة الخطأ كنص: أخطاء PostgREST من supabase-js كائنات عادية
 * ({message, code, …}) لا مثيلات Error — فـString(error) وحدها تعطي
 * "[object Object]" وتضيع الرسالة الحقيقية (MR-D58).
 */
function errorMessageText(error: unknown): string {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error) {
    return String((error as { message: unknown }).message ?? '')
  }
  return String(error ?? '')
}

/** رسالة مهذبة لولي الأمر من خطأ الـ RPC — بلا أي تفاصيل داخلية */
export function enrolErrorInfo(error: unknown): { title: string; hint: string } {
  const msg = errorMessageText(error)
  if (msg.includes('invalid or disabled')) {
    return {
      title: t('enrol.apiErrDisabledTitle'),
      hint: t('enrol.apiErrDisabledHint'),
    }
  }
  if (msg.includes('too many requests')) {
    return {
      title: t('enrol.apiErrTooManyTitle'),
      hint: t('enrol.apiErrTooManyHint'),
    }
  }
  if (msg.includes('invalid phone')) {
    return {
      title: t('enrol.apiErrPhoneTitle'),
      hint: t('enrol.apiErrPhoneHint'),
    }
  }
  if (msg.includes('invalid group')) {
    return {
      title: t('enrol.apiErrGroupTitle'),
      hint: t('enrol.apiErrGroupHint'),
    }
  }
  if (msg.includes('invalid name') || msg.includes('invalid note')) {
    return {
      title: t('enrol.apiErrMissingTitle'),
      hint: t('enrol.apiErrMissingHint'),
    }
  }
  return {
    title: t('enrol.apiErrGenericTitle'),
    hint: t('enrol.apiErrGenericHint'),
  }
}
