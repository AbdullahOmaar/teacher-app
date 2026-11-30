// حالات الفيتشرز الثلاثية (0100): مرآة العميل لعقد خادم
// effective_entitlements الموسّع — حقلا states وunlock_plans.
// وحدة نقية بلا أي اعتماد على طبقة الميزات (قاعدة الطبقات) عدا
// سجل المفاتيح: الحلّ هنا يعكس ترتيب الخادم حرفياً ولا يخترع مصدراً آخر.
//
// ترتيب الحسم (أمر المالك 2026-11-30):
//   حالة عالمية > استثناء حساب > حالة خطة > افتراضي السجل (working).
// الإخفاء طبقة عرض فقط — لا أثر له على الحسابات أو البيانات.
//
// المحوّل الواحد (adapter) فوق useEffectiveEntitlements القائم:
// المصدر الوحيد للحالات في العميل هو حقلا `states` و`unlock_plans`
// في حمولة effective_entitlements() — الحسم نفسه خادمي بالكامل
// والعميل يرسم المحسوم فقط: لا مسار حلّ ثانٍ ولا جلب إضافي.
//
// عقد الحمولة الحقيقي (0100): `states` قيم نصية مباشرة
// ('working' | 'plan_locked' | 'hidden') و`unlock_plans` شقيق
// منفصل (المفتاح → سلاج الباقة التي تفتحه). صيغة الكائن
// {state, plan} داخل states تُقبَل كتسامح فقط — والشقيق يغلبها
// عند التعارض. أي شكل آخر/قيمة مجهولة تسقط إلى 'working' —
// التدهور الآمن دائماً نحو السلوك الحالي. مفاتيح خارج السجل
// تُسقَط (الخريطة مكتملة دائماً بمفاتيح السجل الـ25).

import { useMemo } from 'react'
import { useEffectiveEntitlements } from '../../features/platform-admin/hooks'
import {
  FEATURE_LIST,
  type FeatureState,
  type FeatureStateMap,
  type UnlockPlanMap,
} from './registry'

export type { FeatureState, FeatureStateMap, UnlockPlanMap } from './registry'

export const FEATURE_STATE_VALUES: readonly FeatureState[] = [
  'working',
  'plan_locked',
  'hidden',
]

export function isFeatureState(value: unknown): value is FeatureState {
  return (
    value === 'working' || value === 'plan_locked' || value === 'hidden'
  )
}

export interface ParsedFeatureStates {
  /** الحالة المحسومة لكل مفاتيح السجل — مكتملة دائماً (25 مفتاحاً)؛ الغائب = working. */
  states: FeatureStateMap
  /** سلاج الباقة التي تفتح كل فيتشر مقفول — عند معرفتها من الخادم. */
  unlockPlans: UnlockPlanMap
  /** true فقط عندما حملت الحمولة حقل states فعلياً (0100 مطبّقة) */
  statesAvailable: boolean
  /** وصلت حمولة فعلية (الدالة موجودة ورجعت صفاً) — قبلها لا يُحسم أي قفل */
  resolved: boolean
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function asState(value: string): FeatureState | null {
  return isFeatureState(value) ? value : null
}

/**
 * تحويل حمولة الاستحقاقات إلى حالات فيتشرز — خالص وقابل للاختبار.
 * يقبل الحمولة الخام (صف effective_entitlements) أو الكائن المحلَّل
 * (EffectiveEntitlements) — الحقلان states وunlock_plans في الموضع
 * نفسه في الشكلين. قبل 0100 (لا حقل states) يبقى اشتقاق وحيد
 * موروث: `personal_page` هي الفيتشر الوحيدة التي كانت تُستهلك في
 * العميل أصلاً بمعنى «قيمتها الفعّالة ليست true = مقفولة بباقة» —
 * نفس المعنى حرفياً حتى لا يتغيّر أي سطح قبل تطبيق المهاجرة؛ وكل
 * مفتاح آخر شغّال كما هو اليوم. الاشتقاق يسري فقط عندما تحمل
 * الحمولة خريطة features فعلاً.
 */
export function parseFeatureStates(data: unknown): ParsedFeatureStates {
  const states = {} as FeatureStateMap
  for (const def of FEATURE_LIST) states[def.key] = 'working'
  const unlockPlans: UnlockPlanMap = {}
  if (!isPlainObject(data)) {
    return { states, unlockPlans, statesAvailable: false, resolved: false }
  }
  const raw = data.states
  if (isPlainObject(raw)) {
    for (const def of FEATURE_LIST) {
      const value = raw[def.key]
      if (typeof value === 'string') {
        const s = asState(value)
        if (s) states[def.key] = s
      } else if (isPlainObject(value)) {
        const s =
          typeof value.state === 'string' ? asState(value.state) : null
        if (s) {
          states[def.key] = s
          if (typeof value.plan === 'string' && value.plan !== '') {
            unlockPlans[def.key] = value.plan
          }
        }
      }
    }
    // الشقيق unlock_plans (عقد 0100 الحقيقي) يغلب صيغة الكائن عند التعارض.
    if (isPlainObject(data.unlock_plans)) {
      for (const def of FEATURE_LIST) {
        const v = data.unlock_plans[def.key]
        if (typeof v === 'string' && v !== '') unlockPlans[def.key] = v
      }
    }
    return { states, unlockPlans, statesAvailable: true, resolved: true }
  }
  if (isPlainObject(data.features) && data.features.personal_page !== true) {
    states.personal_page = 'plan_locked'
  }
  return { states, unlockPlans, statesAvailable: false, resolved: true }
}

/** حالة مفتاح واحد من خريطة محسومة — الافتراضي working. */
export function featureStateOf(
  states: Record<string, FeatureState>,
  key: string,
): FeatureState {
  return states[key] ?? 'working'
}

export interface FeatureResolutionInput {
  /** طبقة feature_states العالمية: غياب المفتاح = لا قيد عالمياً. */
  globalStates: Record<string, FeatureState>
  /** افتراضيات خطة المعلم (plans.features): غياب المفتاح = working. */
  planFeatures: Record<string, FeatureState>
  /** استثناءات الحساب البوليانية الفعّالة: true يفتح، false يقفل. */
  featureOverrides: Record<string, boolean>
  /** المفاتيح المطلوب حسمها (سجل المفاتيح المعروفة). */
  keys: readonly string[]
}

/**
 * حسم نقي بترتيب الخادم نفسه (0100 §8) — يُستخدم للاختبار ولأي
 * معاينة محلية؛ المصدر الحاكم في التشغيل هو حقل states الخادمي.
 */
export function resolveFeatureStates(
  input: FeatureResolutionInput,
): Record<string, FeatureState> {
  const resolved: Record<string, FeatureState> = {}
  for (const key of input.keys) {
    const global = input.globalStates[key]
    if (global === 'hidden' || global === 'plan_locked') {
      resolved[key] = global
      continue
    }
    const override = input.featureOverrides[key]
    if (override !== undefined) {
      resolved[key] = override ? 'working' : 'plan_locked'
      continue
    }
    const plan = input.planFeatures[key]
    resolved[key] = isFeatureState(plan) ? plan : 'working'
  }
  return resolved
}

/**
 * الخطاف الموحّد: يركب استعلام الاستحقاقات القائم نفسه (بلا نداء
 * إضافي) ويحوّل حمولته لحالات. التفعيل بنفس عقد المستهلكين القائمين
 * (المالك عادة) — لغير المفعَّل تبقى الحالات كلها «شغالة» افتراضياً.
 */
export function useFeatureStates(
  teacherId: string | undefined,
  enabled: boolean,
): ParsedFeatureStates {
  const entQ = useEffectiveEntitlements(teacherId, enabled)
  return useMemo(() => parseFeatureStates(entQ.data), [entQ.data])
}
