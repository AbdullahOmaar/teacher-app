import { db } from '../../lib/supabase'
import { timed } from '../../lib/perfTiming'
import { isMissingRpcFunction } from '../auth/api'
import type { PlatformWorkspace } from './panel'

// ---------------------------------------------------------------------------
// لوحة قيادة أدمن المنصة (3A-949 — الدفعة 1، مهاجرة 0090): تجميعات
// platform_dashboard (إجماليات + جديد الشهر/الشهر الماضي + سلسلة نمو
// 30 يوماً) تُحوَّل هنا إلى شكل العميل، والاشتقاقات النقية لعرضها
// (اتجاه الشهر، خط منحنى النمو، قوائم المعلّقة/الأحدث، مرشّح بحث
// المدرسين، أساس تمديد التجربة) دوال خالصة قابلة للاختبار بلا تصيير.
//
// الإيراد الشهري null قسراً في المحلّل كما في مؤشرات 0061: لا أسعار
// معتمدة (عقد 0058) ولا دفتر مدفوعات اشتراكات — لا رقم مخترع أبداً.
//
// قاعدة التسامح كسائر اللوحة: غياب دالة 0090 قبل تطبيقها عند بوابة
// التجميد يرجع null هنا فتعرض الصفحة حالة «قريباً» المصممة — لا خطأ
// خام أبداً؛ أي خطأ آخر يصعد.
// ---------------------------------------------------------------------------

/** يوم واحد في سلسلة نمو تسجيلات المدرسين */
export interface GrowthDay {
  /** تاريخ اليوم القاهري بصيغة ISO ‏(YYYY-MM-DD) */
  day: string
  newCount: number
  cumulative: number
}

/** تجميعات لوحة القيادة كما ترجع من platform_dashboard() */
export interface PlatformDashboard {
  teachersTotal: number
  teachersNewThisMonth: number
  teachersNewLastMonth: number
  studentsTotal: number
  studentsNewThisMonth: number
  studentsNewLastMonth: number
  subscriptionsActive: number
  subscriptionsNewThisMonth: number
  subscriptionsNewLastMonth: number
  /** null دائماً حتى تُعتمد الأسعار وتوجد مدفوعات اشتراكات مسجلة */
  monthlyRevenue: null
  growth: GrowthDay[]
}

/** قيمة عددية آمنة من حمولة jsonb غير موثوقة الشكل: رقم صحيح ≥ 0 أو 0 */
function asCount(value: unknown): number {
  return typeof value === 'number' && Number.isFinite(value) && value > 0
    ? Math.floor(value)
    : 0
}

/** تحويل صف نمو خام — null عند التشوّه (يُتخطى من السلسلة) */
function parseGrowthDay(data: unknown): GrowthDay | null {
  if (typeof data !== 'object' || data === null) return null
  const row = data as Record<string, unknown>
  if (typeof row.day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(row.day)) {
    return null
  }
  return {
    day: row.day,
    newCount: asCount(row.new_count),
    cumulative: asCount(row.cumulative),
  }
}

/**
 * تحويل حمولة platform_dashboard الخام إلى شكل العميل — القيم
 * الغائبة/المشوّهة تسقط إلى 0، والإيراد null مهما رجع من الخادم.
 */
export function parsePlatformDashboard(data: unknown): PlatformDashboard {
  const row = (data ?? {}) as Record<string, unknown>
  const growth = Array.isArray(row.growth)
    ? row.growth
        .map(parseGrowthDay)
        .filter((d): d is GrowthDay => d !== null)
    : []
  return {
    teachersTotal: asCount(row.teachers_total),
    teachersNewThisMonth: asCount(row.teachers_new_this_month),
    teachersNewLastMonth: asCount(row.teachers_new_last_month),
    studentsTotal: asCount(row.students_total),
    studentsNewThisMonth: asCount(row.students_new_this_month),
    studentsNewLastMonth: asCount(row.students_new_last_month),
    subscriptionsActive: asCount(row.subscriptions_active),
    subscriptionsNewThisMonth: asCount(row.subscriptions_new_this_month),
    subscriptionsNewLastMonth: asCount(row.subscriptions_new_last_month),
    monthlyRevenue: null,
    growth,
  }
}

/** تجميعات لوحة القيادة — null عند غياب 0090 (حالة «قريباً») */
export async function fetchPlatformDashboard(): Promise<PlatformDashboard | null> {
  // OS-17: زمن اللوحة وحجم ناتجها يُسجَّلان محلياً قبل أي تخفيف
  return timed('platform_dashboard', async () => {
    const { data, error } = await db().rpc('platform_dashboard')
    if (error) {
      if (isMissingRpcFunction(error)) return null
      throw error
    }
    return parsePlatformDashboard(data)
  })
}

/**
 * تمديد فترة تجربة حساب (0090) — فعل أدمن موثّق خادمياً بسطر
 * trial_extended. بلا رجوع متسامح عمداً كسائر أفعال اللوحة: غياب
 * الدالة يفشل بخطأ مصمم لا بتمديد بلا أثر. يرجع نهاية التجربة الجديدة.
 */
export async function extendTrial(
  teacherId: string,
  days: number,
  reason: string,
): Promise<string> {
  const { data, error } = await db().rpc('platform_extend_trial', {
    p_teacher_id: teacherId,
    p_days: days,
    ...(reason.trim() !== '' ? { p_reason: reason.trim() } : {}),
  })
  if (error) throw error
  return typeof data === 'string' ? data : ''
}

// ---------------------------------------------------------------------------
// التفعيل = اعتماد + تعيين باقة (3A-956 — قرار مالك 2026-11-29)
// ---------------------------------------------------------------------------

/** خيارات باقة التفعيل الأربعة بقرار المالك — تجربة البرو خيار مستقل */
export const ACTIVATION_CHOICES = ['free', 'pro', 'center', 'pro_trial'] as const

export type ActivationChoice = (typeof ACTIVATION_CHOICES)[number]

/** مدة تجربة البرو بالأيام — ثابت القرار (30 يوماً) */
export const PRO_TRIAL_DAYS = 30

/**
 * ترجمة خيار التفعيل إلى باقة + نهاية تجربة: تجربة البرو = باقة pro
 * بنهاية بعد 30 يوماً من لحظة التفعيل، وباقي الخيارات باقة مباشرة
 * بلا نهاية تجربة. now قابل للحقن للاختبار الحتمي.
 */
export function activationPlan(
  choice: ActivationChoice,
  now: Date = new Date(),
): { planSlug: string; trialEndsAt: string | null } {
  if (choice === 'pro_trial') {
    return {
      planSlug: 'pro',
      trialEndsAt: new Date(
        now.getTime() + PRO_TRIAL_DAYS * 24 * 60 * 60 * 1000,
      ).toISOString(),
    }
  }
  return { planSlug: choice, trialEndsAt: null }
}

/**
 * تفعيل حساب باعتماد + باقة (0090) — فعل واحد خادمي بسطر تدقيق
 * واحد يحمل الباقة. بلا رجوع متسامح: غياب الدالة يفشل بخطأ مصمم.
 */
export async function activateTeacher(
  teacherId: string,
  choice: ActivationChoice,
  reason: string,
): Promise<void> {
  const plan = activationPlan(choice)
  const { error } = await db().rpc('platform_activate_teacher', {
    p_teacher_id: teacherId,
    p_plan_slug: plan.planSlug,
    ...(plan.trialEndsAt ? { p_trial_ends_at: plan.trialEndsAt } : {}),
    ...(reason.trim() !== '' ? { p_reason: reason.trim() } : {}),
  })
  if (error) throw error
}

/** مدخل تسجيل مدرس من اللوحة — نفس خيارات باقة التفعيل */
export interface RegisterTeacherInput {
  displayName: string
  email: string
  phone: string
  password: string
  choice: ActivationChoice
}

/** نتيجة تسجيل مدرس من الدالة الحدّية — فشل مصنّف لا خطأ خام */
export type RegisterTeacherResult =
  | { kind: 'ok'; teacherId: string }
  | { kind: 'email_exists' }
  | { kind: 'forbidden' }
  | { kind: 'failed' }

/**
 * تسجيل مدرس جديد من اللوحة (دالة admin-register-teacher الحدّية):
 * تنشئ حساب المصادقة وتفعّله بباقته في تدفق واحد — الحساب مولود
 * مفعّلاً لأن الأدمن هو المفعِّل. أخطاء الدالة المصنّفة تُقرأ من
 * جسم ردها، وأي فشل آخر يسقط إلى failed المصمم.
 */
export async function registerTeacher(
  input: RegisterTeacherInput,
): Promise<RegisterTeacherResult> {
  const plan = activationPlan(input.choice)
  const { data, error } = await db().functions.invoke(
    'admin-register-teacher',
    {
      body: {
        display_name: input.displayName.trim(),
        email: input.email.trim(),
        phone: input.phone.trim(),
        password: input.password,
        plan_slug: plan.planSlug,
        trial_ends_at: plan.trialEndsAt,
      },
    },
  )
  if (!error) {
    const row = (data ?? {}) as Record<string, unknown>
    return typeof row.teacher_id === 'string'
      ? { kind: 'ok', teacherId: row.teacher_id }
      : { kind: 'failed' }
  }
  try {
    const body: unknown = await error.context.json()
    const code =
      typeof body === 'object' && body !== null
        ? ((body as Record<string, unknown>).error as
            | Record<string, unknown>
            | undefined)?.code
        : null
    if (code === 'email_exists') return { kind: 'email_exists' }
    if (code === 'forbidden') return { kind: 'forbidden' }
  } catch {
    // جسم خطأ غير مقروء — يسقط للفشل المصمم العام
  }
  return { kind: 'failed' }
}

// ---------------------------------------------------------------------------
// اشتقاقات نقية للعرض
// ---------------------------------------------------------------------------

/** اتجاه عدّاد الشهر: جديد هذا الشهر مقابل جديد الشهر الماضي */
export interface MomChange {
  direction: 'up' | 'down' | 'flat'
  /** نسبة التغير — null عندما لا قاعدة للمقارنة (الماضي صفر والآن موجب) */
  pct: number | null
}

/**
 * قرار اتجاه الشهر النقي: الصعود/الهبوط من مقارنة العددين، والنسبة
 * محسوبة على أساس الشهر الماضي؛ ماضٍ صفري وآنٍ موجب = صعود بلا نسبة
 * (لا قسمة على صفر ولا نسبة مخترعة)، وصفر/صفر = ثبات بنسبة 0.
 */
export function momChange(thisMonth: number, lastMonth: number): MomChange {
  if (thisMonth === lastMonth) {
    return { direction: 'flat', pct: 0 }
  }
  if (thisMonth > lastMonth) {
    return {
      direction: 'up',
      pct:
        lastMonth > 0
          ? Math.round(((thisMonth - lastMonth) / lastMonth) * 100)
          : null,
    }
  }
  return {
    direction: 'down',
    pct: Math.round(((lastMonth - thisMonth) / lastMonth) * 100),
  }
}

/** نقاط منحنى SVG جاهزة للرسم: خط التراكمي + مضلّع المساحة تحته */
export interface GrowthPolyline {
  line: string
  area: string
  max: number
}

/**
 * تحويل سلسلة النمو إلى نقاط polyline داخل صندوق العرض: التراكمي
 * يُقاس على أعلى قيمة في السلسلة (بحد أدنى 1 حتى لا تنهار سلسلة
 * الأصفار)، والأيام موزعة بالتساوي أفقياً. سلسلة من يوم واحد ترسم
 * نقطة ممتدة أفقياً لا خطاً منحدراً مخترعاً.
 */
export function growthPolyline(
  growth: GrowthDay[],
  width: number,
  height: number,
  padding: number,
): GrowthPolyline {
  const max = Math.max(1, ...growth.map((d) => d.cumulative))
  const innerW = Math.max(0, width - padding * 2)
  const innerH = Math.max(0, height - padding * 2)
  const stepX = growth.length > 1 ? innerW / (growth.length - 1) : 0
  const points = growth.map((d, i) => {
    const x = padding + (growth.length > 1 ? i * stepX : innerW / 2)
    const y = padding + innerH - (d.cumulative / max) * innerH
    return `${Math.round(x * 10) / 10},${Math.round(y * 10) / 10}`
  })
  const line = points.join(' ')
  const area =
    points.length > 0
      ? `${padding},${height - padding} ${line} ${
          padding + (growth.length > 1 ? innerW : innerW / 2)
        },${height - padding}`
      : ''
  return { line, area, max }
}

/**
 * طلبات التفعيل المعلّقة: مساحات بلا تفعيل حساب، الأقدم أولاً (أقدم
 * انتظاراً يُعالج أولاً) — مصدر زر التفعيل الفوري في لوحة القيادة.
 */
export function pendingActivations(
  workspaces: PlatformWorkspace[],
): PlatformWorkspace[] {
  return workspaces
    .filter((w) => !w.accountActivated)
    .sort((a, b) => a.createdAt.localeCompare(b.createdAt))
}

/** أحدث المسجلين: الأحدث إنشاءً أولاً بحدّ العدد المطلوب */
export function latestRegistrants(
  workspaces: PlatformWorkspace[],
  limit: number,
): PlatformWorkspace[] {
  return [...workspaces]
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt))
    .slice(0, Math.max(0, limit))
}

/**
 * مرشّح بحث صفحة المدرسين: مطابقة جزئية بلا حساسية لحالة الأحرف على
 * الاسم والهاندل والبريد؛ استعلام فارغ يرجع القائمة كما هي.
 */
export function filterWorkspaces(
  workspaces: PlatformWorkspace[],
  query: string,
): PlatformWorkspace[] {
  const q = query.trim().toLowerCase()
  if (q === '') return workspaces
  return workspaces.filter(
    (w) =>
      w.displayName.toLowerCase().includes(q) ||
      (w.handle ?? '').toLowerCase().includes(q) ||
      w.ownerEmail.toLowerCase().includes(q),
  )
}

/**
 * أساس تمديد التجربة النقي (مرآة قاعدة 0090): التمديد يبدأ من
 * الأبعد من النهاية الحالية والآن — نهاية مستقبلية تُمدَّد من
 * نهايتها، ومنقضية/غائبة من الآن. المعامل now قابل للحقن للاختبار.
 */
export function trialExtensionBase(
  currentEnd: string | null,
  now: Date = new Date(),
): Date {
  if (!currentEnd) return now
  const end = new Date(currentEnd)
  return Number.isNaN(end.getTime()) || end.getTime() < now.getTime()
    ? now
    : end
}
