// حالات الفيتشرز الثلاثية (0100): مرآة العميل لعقد خادم
// effective_entitlements الموسّع — حقلا states وunlock_plans.
// وحدة نقية بلا أي اعتماد على طبقة الميزات (قاعدة الطبقات):
// الحلّ هنا يعكس ترتيب الخادم حرفياً ولا يخترع مصدراً آخر.
//
// ترتيب الحسم (أمر المالك 2026-11-30):
//   حالة عالمية > استثناء حساب > حالة خطة > افتراضي السجل (working).
// الإخفاء طبقة عرض فقط — لا أثر له على الحسابات أو البيانات.

export type FeatureState = 'working' | 'plan_locked' | 'hidden'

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
  /** الحالة المحسومة لكل مفتاح معروف — غياب المفتاح يعني working. */
  states: Record<string, FeatureState>
  /** لكل مفتاح مقفول بالخطة: سلاج أرخص خطة نشطة تفتحه (أو غائب). */
  unlockPlans: Record<string, string>
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

/**
 * يقرأ حقلَي states وunlock_plans من حمولة effective_entitlements
 * الخام. أي قيمة مشوّهة تُسقَط بصمت — الحالة الآمنة دائماً هي
 * الافتراضي (working) ما لم يقل الخادم غير ذلك بوضوح.
 */
export function parseFeatureStates(data: unknown): ParsedFeatureStates {
  const states: Record<string, FeatureState> = {}
  const unlockPlans: Record<string, string> = {}
  if (!isPlainObject(data)) return { states, unlockPlans }

  if (isPlainObject(data.states)) {
    for (const [key, value] of Object.entries(data.states)) {
      if (isFeatureState(value)) states[key] = value
    }
  }
  if (isPlainObject(data.unlock_plans)) {
    for (const [key, value] of Object.entries(data.unlock_plans)) {
      if (typeof value === 'string' && value.length > 0) {
        unlockPlans[key] = value
      }
    }
  }
  return { states, unlockPlans }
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
