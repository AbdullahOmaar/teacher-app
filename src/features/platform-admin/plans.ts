import { db } from '../../lib/supabase'
import { fetchPlatformIndicators } from './panel'
import { parsePlanLimits, type PlanLimits } from './subscription'

// ---------------------------------------------------------------------------
// كتالوج الخطط وحالات الفيتشرز (0100 — مسار ب: واجهة الأدمن): طبقة
// بيانات صفحة «الخطط والفيتشرز» (/admin/plans). تعريف الخطة (فيتشرزها
// وحدودها) يُحرَّر هنا لكل المشتركين دفعة واحدة، والحالات العالمية
// (feature_states) تسري على الجميع — والكتابة كلها عبر RPCs الأدمن
// الثلاثة من 0100 (set_plan_features / set_plan_limits /
// set_feature_state) وكل فعل يكتب سطر تدقيق خادمياً في نفس المعاملة.
// المحتوى (أنهي فيتشر في أنهي حالة) قرار مالك يُدخله الأدمن من
// الواجهة — لا منطق مبرمَج هنا يقرر فيتشر لخطة.
//
// عقد الحالات (ملحق توضيح المالك 2026-11-30): قيمة plans.features
// حالة ثلاثية لكل مفتاح (working / plan_locked / hidden) لا قيمة
// منطقية؛ وطبقة feature_states العالمية تغلب الكل. ترتيب الحسم
// الكامل (عالمية > استثناء > باقة > افتراضي السجل) يُنفَّذ خادمياً
// في effective_entitlements — هذا الملف يحرّر المدخلات بس.
//
// افتراضات العقد مع مسار (أ) — تُراجَع عند دمج فرعه:
// (١) القراءة بلا RPC: صفوف plans وfeature_states تُقرأ مباشرة
//     بسياسات الأدمن فقط (نمط fetchAccountOverrides/fetchAllowlist
//     القائم) — عقد الخطة لا يعرّف RPC قراءة للكتالوج.
// (٢) set_feature_state بقيمة 'working' تعني رفع القيد العالمي
//     (حذف الصف أو تخزينه working — الحسم يعامل الاثنين سواء).
// (٣) حتى يولّد مسار (أ) أنواع 0100 في database.generated.ts يمرّ
//     الوصول للجدول/الدوال الجديدة عبر واجهة محلية ضيّقة واحدة هنا
//     (تحويل واحد موثّق) — تُحذف الواجهة لما تهبط الأنواع المولّدة.
//
// قاعدة التسامح: غياب 0100 (عمود plans.features أو جدول
// feature_states) يرجع null هنا فتعرض الصفحة «قريباً» المصممة —
// لا خطأ خام أبداً. أفعال الكتابة بلا رجوع متسامح عمداً (نمط
// panel.ts): فعل بلا دالة موثّقة يفشل بخطأ مصمم لا يمرّ بلا أثر.
// ---------------------------------------------------------------------------

/** حالات الفيتشر الثلاث — على مستوى الباقة وعلى المستوى العالمي */
export const FEATURE_STATE_VALUES = ['working', 'plan_locked', 'hidden'] as const

export type FeatureStateValue = (typeof FEATURE_STATE_VALUES)[number]

/**
 * مفاتيح سجل الصفحات/الفيتشرز (خطة §3.1) — مرآة أدمن لقائمة السجل
 * الذي يبنيه مسار (ج) في src/lib/features/registry.ts؛ عند هبوط
 * السجل تُستبدل هذه القائمة باستيراد منه. مفتاح الصفحة هو مفتاح
 * القدرة القائم حيث وُجد (personal_page) — لا مفاتيح مزدوجة لسطح.
 */
export const PAGE_FEATURE_KEYS = [
  'home',
  'attendance',
  'students',
  'groups',
  'schedule',
  'homework',
  'grades',
  'invoices',
  'money',
  'analytics',
  'at_risk',
  'activity_log',
  'ai_assistant',
  'portal_links',
  'notifications',
  'announcements',
  'personal_page',
  'booking_page',
  'export',
  'backup',
  'feedback',
  'support',
  'team_accounts',
  'multi_centre',
  'whatsapp_settings',
] as const

export type PageFeatureKey = (typeof PAGE_FEATURE_KEYS)[number]

/** مسودة حالات كاملة لمحرّر واحد — كل مفتاح سجل له حالة صريحة */
export type FeatureStateDraft = Record<PageFeatureKey, FeatureStateValue>

/** تعريف خطة كما يحرّره الأدمن (كتالوج — لا اشتراك فردي) */
export interface PlanDefinition {
  slug: string
  name: string
  isPilot: boolean
  isActive: boolean
  sortOrder: number
  limits: PlanLimits
  /** الحالات الصريحة في الخطة — غياب المفتاح = working (افتراضي السجل) */
  features: Partial<Record<PageFeatureKey, FeatureStateValue>>
  /** عدد المشتركين الحالي — null عندما يغيب مصدر العدّ فتعرض الواجهة «—» */
  subscribers: number | null
}

/** صف حالة عالمية واحد من feature_states */
export interface GlobalFeatureState {
  featureKey: string
  state: FeatureStateValue
  reason: string
  updatedAt: string
}

/** تغيير حالة عالمية واحد معلّق الحفظ */
export interface FeatureStateChange {
  featureKey: PageFeatureKey
  state: FeatureStateValue
}

// ---------------------------------------------------------------------------
// واجهة الوصول الضيّقة لعناصر 0100 (قبل توليد أنواعها — افتراض ٣)
// ---------------------------------------------------------------------------

interface DbErrorLike {
  code?: string
  message?: string
}

interface PlansSelectResult {
  data: unknown
  error: DbErrorLike | null
}

interface PlansSelectBuilder extends PromiseLike<PlansSelectResult> {
  select(columns: string): PlansSelectBuilder
  order(column: string, options: { ascending: boolean }): PlansSelectBuilder
}

interface PlansClient {
  from(table: 'plans' | 'feature_states'): PlansSelectBuilder
  rpc(
    fn: 'set_plan_features' | 'set_plan_limits' | 'set_feature_state',
    args: Record<string, unknown>,
  ): Promise<{ error: DbErrorLike | null }>
}

function plansClient(): PlansClient {
  return db() as unknown as PlansClient
}

/** هل الخطأ سببه غياب عنصر سكيما (مهاجرة 0100 لم تُطبَّق بعد)؟ */
function isMissingSchemaObject(error: DbErrorLike | null): boolean {
  if (!error) return false
  return (
    error.code === '42P01' ||
    error.code === '42703' ||
    error.code === 'PGRST205' ||
    error.code === 'PGRST202' ||
    (error.message ?? '').includes('does not exist') ||
    (error.message ?? '').includes('schema cache')
  )
}

// ---------------------------------------------------------------------------
// محلّلات آمنة + بنّاءات حمولة خالصة (قابلة للاختبار بلا تصيير)
// ---------------------------------------------------------------------------

function isFeatureStateValue(value: unknown): value is FeatureStateValue {
  return (
    typeof value === 'string' &&
    (FEATURE_STATE_VALUES as readonly string[]).includes(value)
  )
}

function isPageFeatureKey(key: string): key is PageFeatureKey {
  return (PAGE_FEATURE_KEYS as readonly string[]).includes(key)
}

/**
 * تحويل خريطة features الخام (jsonb) إلى حالات صريحة آمنة — مفتاح
 * مجهول أو قيمة غير حالة ثلاثية يُتجاهل بلا كسر (نمط parseFeatures).
 */
export function parsePlanFeatures(
  data: unknown,
): Partial<Record<PageFeatureKey, FeatureStateValue>> {
  const out: Partial<Record<PageFeatureKey, FeatureStateValue>> = {}
  if (typeof data !== 'object' || data === null) return out
  const row = data as Record<string, unknown>
  for (const key of PAGE_FEATURE_KEYS) {
    if (isFeatureStateValue(row[key])) out[key] = row[key]
  }
  return out
}

/** حالة مفتاح في خريطة صريحة — الغياب = افتراضي السجل (working) */
export function resolvePlanFeatureState(
  features: Partial<Record<PageFeatureKey, FeatureStateValue>>,
  key: PageFeatureKey,
): FeatureStateValue {
  return features[key] ?? 'working'
}

/** مسودة كاملة من خريطة صريحة: كل مفتاح سجل له حالة (الغياب working) */
export function featureStateDraft(
  features: Partial<Record<PageFeatureKey, FeatureStateValue>>,
): FeatureStateDraft {
  const out = {} as FeatureStateDraft
  for (const key of PAGE_FEATURE_KEYS) out[key] = features[key] ?? 'working'
  return out
}

/**
 * حمولة set_plan_features من المسودة: المفاتيح غير الافتراضية بس —
 * غياب المفتاح في الخطة = working أصلاً، فالخريطة تبقى أدنى ما
 * يمكن والدالة تستبدلها كاملة خادمياً.
 */
export function buildPlanFeaturesPayload(
  draft: FeatureStateDraft,
): Partial<Record<PageFeatureKey, FeatureStateValue>> {
  const out: Partial<Record<PageFeatureKey, FeatureStateValue>> = {}
  for (const key of PAGE_FEATURE_KEYS) {
    if (draft[key] !== 'working') out[key] = draft[key]
  }
  return out
}

/** حمولة set_plan_limits: حدود العميل (camelCase) إلى مفاتيح القاعدة */
export function buildPlanLimitsPayload(
  limits: PlanLimits,
): Record<string, number | null> {
  return {
    max_students: limits.maxStudents,
    max_messages_month: limits.maxMessagesMonth,
    max_storage_mb: limits.maxStorageMb,
    max_team_members: limits.maxTeamMembers,
    max_ai_messages_month: limits.maxAiMessagesMonth,
  }
}

/**
 * فروق الحالات العالمية بين المحفوظ والمسودة — ما يُرسل فعلاً عند
 * الحفظ (كل تغيير نداء RPC موثّق بسطر تدقيقه الخاص خادمياً).
 */
export function diffFeatureStates(
  saved: FeatureStateDraft,
  draft: FeatureStateDraft,
): FeatureStateChange[] {
  const out: FeatureStateChange[] = []
  for (const key of PAGE_FEATURE_KEYS) {
    if (draft[key] !== saved[key]) out.push({ featureKey: key, state: draft[key] })
  }
  return out
}

/** تحويل صف plans الخام إلى تعريف خطة — null عند غياب السلاج */
export function parsePlanDefinition(
  data: unknown,
  subscribers: number | null,
): PlanDefinition | null {
  if (typeof data !== 'object' || data === null) return null
  const row = data as Record<string, unknown>
  if (typeof row.slug !== 'string' || row.slug === '') return null
  return {
    slug: row.slug,
    name:
      typeof row.name === 'string' && row.name !== '' ? row.name : row.slug,
    isPilot: row.is_pilot === true,
    isActive: row.is_active !== false,
    sortOrder:
      typeof row.sort_order === 'number' && Number.isFinite(row.sort_order)
        ? row.sort_order
        : 0,
    limits: parsePlanLimits(row.limits) ?? {
      maxStudents: null,
      maxMessagesMonth: null,
      maxStorageMb: null,
      maxTeamMembers: null,
      maxAiMessagesMonth: null,
    },
    features: parsePlanFeatures(row.features),
    subscribers,
  }
}

/** تحويل صف feature_states الخام — null عند التشوّه أو مفتاح مجهول */
export function parseGlobalFeatureState(
  data: unknown,
): GlobalFeatureState | null {
  if (typeof data !== 'object' || data === null) return null
  const row = data as Record<string, unknown>
  if (typeof row.feature_key !== 'string' || !isPageFeatureKey(row.feature_key)) {
    return null
  }
  if (!isFeatureStateValue(row.state)) return null
  return {
    featureKey: row.feature_key,
    state: row.state,
    reason: typeof row.reason === 'string' ? row.reason : '',
    updatedAt: typeof row.updated_at === 'string' ? row.updated_at : '',
  }
}

// ---------------------------------------------------------------------------
// القراءات (سياسات أدمن فقط) والأفعال (RPCs 0100 الموثّقة)
// ---------------------------------------------------------------------------

/**
 * تعريفات الخطط الست + عدّ مشتركي كل خطة من مؤشرات المنصة (0061 —
 * subscriptions_by_plan). null عند غياب 0100 (قسم «قريباً»)؛ غياب
 * المؤشرات وحده لا يقتل الكتالوج: العدّ يسقط null فتعرض الواجهة «—».
 */
export async function fetchPlansAdmin(): Promise<PlanDefinition[] | null> {
  const { data, error } = await plansClient()
    .from('plans')
    .select('slug, name, limits, features, is_pilot, is_active, sort_order')
    .order('sort_order', { ascending: true })
  if (error) {
    if (isMissingSchemaObject(error)) return null
    throw error
  }
  let counts: Partial<Record<string, number>> | null = null
  try {
    const indicators = await fetchPlatformIndicators()
    if (indicators) counts = indicators.subscriptionsByPlan
  } catch {
    counts = null
  }
  const rows = Array.isArray(data) ? data : []
  return rows
    .map((row) => {
      const slug =
        typeof row === 'object' && row !== null
          ? (row as Record<string, unknown>).slug
          : null
      const subscribers =
        counts && typeof slug === 'string'
          ? (counts[slug] ?? null)
          : null
      return parsePlanDefinition(row, subscribers)
    })
    .filter((p): p is PlanDefinition => p !== null)
}

/**
 * صفوف الحالات العالمية الصريحة — غياب الصف لمفتاح = working.
 * null عند غياب جدول 0100 (قسم «قريباً»).
 */
export async function fetchGlobalFeatureStates(): Promise<
  GlobalFeatureState[] | null
> {
  const { data, error } = await plansClient()
    .from('feature_states')
    .select('feature_key, state, reason, updated_at')
    .order('feature_key', { ascending: true })
  if (error) {
    if (isMissingSchemaObject(error)) return null
    throw error
  }
  const rows = Array.isArray(data) ? data : []
  return rows
    .map(parseGlobalFeatureState)
    .filter((r): r is GlobalFeatureState => r !== null)
}

/** مسودة الحالات العالمية الكاملة من الصفوف الصريحة (الغياب working) */
export function globalFeatureStateDraft(
  rows: GlobalFeatureState[],
): FeatureStateDraft {
  const explicit: Partial<Record<PageFeatureKey, FeatureStateValue>> = {}
  for (const row of rows) {
    if (isPageFeatureKey(row.featureKey)) {
      explicit[row.featureKey] = row.state
    }
  }
  return featureStateDraft(explicit)
}

/** استبدال خريطة فيتشرز خطة كاملة (0100) — سطر تدقيق plan_features_set */
export async function setPlanFeatures(input: {
  planSlug: string
  features: Partial<Record<PageFeatureKey, FeatureStateValue>>
  reason: string
}): Promise<void> {
  const { error } = await plansClient().rpc('set_plan_features', {
    p_plan_slug: input.planSlug,
    p_features: input.features,
    p_reason: input.reason,
  })
  if (error) throw error
}

/** استبدال حدود خطة كاملة (0100) — بنفس نمط الفيتشرز وتدقيقها */
export async function setPlanLimits(input: {
  planSlug: string
  limits: PlanLimits
  reason: string
}): Promise<void> {
  const { error } = await plansClient().rpc('set_plan_limits', {
    p_plan_slug: input.planSlug,
    p_limits: buildPlanLimitsPayload(input.limits),
    p_reason: input.reason,
  })
  if (error) throw error
}

/** ضبط حالة عالمية لفيتشر (0100) — سطر تدقيق feature_state_set */
export async function setFeatureState(input: {
  featureKey: PageFeatureKey
  state: FeatureStateValue
  reason: string
}): Promise<void> {
  const { error } = await plansClient().rpc('set_feature_state', {
    p_feature_key: input.featureKey,
    p_state: input.state,
    p_reason: input.reason,
  })
  if (error) throw error
}
