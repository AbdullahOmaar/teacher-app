import type { I18nKey } from '../../i18n'

/**
 * سجل الفيتشرز (0100 — خطة إعداد الخطط وحالات الفيتشرز، خطوة 2):
 * مصدر العميل الوحيد لمفاتيح الصفحات/الأسطح القابلة للقفل أو الإخفاء.
 * كل مفتاح يُعلَن هنا مرة واحدة: تسميته من القاموس + مساراته المحروسة
 * + مفاتيح تنقّله في navModel + هل يقبل القفل بعلامة خطة.
 *
 * قاعدة «مفتاح واحد لكل سطح» (خطة §9 — خطر 3): حيث توجد قدرة قائمة
 * في طبقة الاستحقاقات (entitlements.ts) فمفتاح الصفحة هو مفتاح القدرة
 * نفسه — الصفحة الشخصية = `personal_page`، الفريق = `team_accounts`،
 * المساعد = `ai_assistant` — ومفاتيح جديدة للأسطح بلا قدرة قائمة فقط.
 * قائمة المفاتيح دي هي نفسها قائمة قيد مفاتيح `account_overrides`
 * الموسّع في مهاجرة 0100 (مسار البيانات) — أي تغيير هنا يلزمه تغيير
 * المرآة الخادمية معه.
 *
 * المحتوى (أنهي مفتاح في أنهي حالة لأي باقة) قرار مالك منفصل يُضبط
 * من واجهة الأدمن كبيانات — السجل هنا آلية فقط: الافتراضي لكل مفتاح
 * `working`، وغياب أي إعداد يعني صفر تغيير سلوك عن اليوم.
 */

/** حالة فيتشر محسومة لحساب بعينه — كما ترجع في حقل states من effective_entitlements() */
export type FeatureState = 'working' | 'plan_locked' | 'hidden'

/** خريطة الحالات المحسومة لكل مفاتيح السجل */
export type FeatureStateMap = Record<PageFeatureKey, FeatureState>

/** الباقة التي تفتح الفيتشر لكل مفتاح مقفول — عند إتاحتها من الخادم */
export type UnlockPlanMap = Partial<Record<PageFeatureKey, string>>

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

export interface FeatureDef {
  key: PageFeatureKey
  /** مفتاح تسمية العرض في القاموس — تسميات قائمة معاد استخدامها، لا نصوص جديدة */
  labelKey: I18nKey
  /** بادئات مسارات مساحة المدرّس التي يحرسها FeatureGate بهذا المفتاح */
  paths: string[]
  /** مفاتيح عناصر التنقّل في navModel (الشريط الجانبي) وتبويبات القشرة السفلية */
  navKeys: string[]
  /** يقبل القفل بعلامة خطة (false = أساسي: شغالة/مخفية فقط، لا تُقفل بباقة) */
  lockable: boolean
}

/**
 * جدول التعريفات: [مفتاح التسمية، المسارات المحروسة، مفاتيح التنقّل]
 * — بصيغة صفوف مضغوطة عمداً (حجم الحزمة محكوم بحارس test:bundle).
 * كل الصفحات قابلة للقفل بباقة ما عدا الرئيسية (lockable=false لها
 * وحدها). الأسطح العامة لنفس الفيتشر (الصفحة العامة ‎/t/:slug
 * والحجز ‎/book و‎/centre) لا يحرسها العميل — حارسها RPCاتها
 * المقيدة خادمياً أصلاً.
 */
const FEATURE_DEFS: Record<PageFeatureKey, [I18nKey, string[], string[]]> = {
  home: ['shell.nav.home', ['/'], ['home']],
  attendance: ['shell.title.att', ['/attendance'], ['attendance']],
  students: ['shell.nav.students', ['/students'], ['students']],
  groups: ['settings.moreGroups', ['/groups'], ['groups']],
  schedule: ['settings.moreSchedule', ['/schedule'], ['schedule']],
  homework: ['settings.moreHomework', ['/homework'], ['homework']],
  grades: ['settings.moreGrades', ['/grades', '/assessments'], ['grades']],
  invoices: ['common.invoices', ['/invoices'], ['invoices']],
  money: ['settings.moreMoney', ['/money'], ['money']],
  analytics: ['settings.moreAnalytics', ['/analytics'], ['analytics']],
  at_risk: ['shell.title.atrisk', ['/at-risk'], []],
  activity_log: ['settings.moreActivity', ['/activity-log'], ['activity']],
  ai_assistant: ['settings.moreAssistant', ['/assistant'], ['assistant']],
  portal_links: ['settings.morePortal', ['/portal-links'], ['portal-links']],
  notifications: [
    'shell.title.notifications',
    ['/notifications'],
    ['notifications'],
  ],
  announcements: [
    'settings.moreAnnouncements',
    ['/announcements'],
    ['announcements'],
  ],
  personal_page: ['profile.cardTitle', ['/profile-page'], []],
  booking_page: ['settings.sectionEnrol', ['/settings/booking-link'], []],
  export: ['settings.moreExport', ['/export'], ['export']],
  backup: ['settings.backup', ['/backup'], ['backup']],
  feedback: ['settings.moreFeedback', ['/feedback'], ['feedback']],
  support: ['settings.moreSupport', ['/support'], ['support']],
  team_accounts: ['settings.sectionTeam', ['/settings/team'], []],
  multi_centre: ['settings.sectionCentres', ['/settings/centres'], []],
  whatsapp_settings: ['settings.waTitle', ['/settings/whatsapp'], []],
}

const registry = {} as Record<PageFeatureKey, FeatureDef>
for (const key of PAGE_FEATURE_KEYS) {
  const [labelKey, paths, navKeys] = FEATURE_DEFS[key]
  registry[key] = { key, labelKey, paths, navKeys, lockable: key !== 'home' }
}
export const FEATURE_REGISTRY: Record<PageFeatureKey, FeatureDef> = registry

/** كل تعريفات السجل بترتيب الإعلان الثابت */
export const FEATURE_LIST: FeatureDef[] = PAGE_FEATURE_KEYS.map(
  (key) => FEATURE_REGISTRY[key],
)

export function isPageFeatureKey(value: string): value is PageFeatureKey {
  return (PAGE_FEATURE_KEYS as readonly string[]).includes(value)
}

/** مفتاح الفيتشر المقابل لمفتاح عنصر تنقّل (navModel/التبويبات) — null لعنصر بلا فيتشر (مثل «المزيد»/الإعدادات) */
export function featureKeyForNavKey(navKey: string): PageFeatureKey | null {
  for (const def of FEATURE_LIST) {
    if (def.navKeys.includes(navKey)) return def.key
  }
  return null
}

/**
 * مفتاح الفيتشر الحارس لمسار — أطول بادئة مطابقة تفوز (فـ /settings/team
 * لفريق العمل لا لصفحة الحجز)، والجذر «/» يطابق الرئيسية وحدها حرفياً.
 * null لمسار بلا حارس فيتشر (المزيد/الإعدادات الأساسية/الأدمن…).
 */
export function featureKeyForPath(pathname: string): PageFeatureKey | null {
  let best: FeatureDef | null = null
  let bestLen = -1
  for (const def of FEATURE_LIST) {
    for (const prefix of def.paths) {
      const matches =
        prefix === '/'
          ? pathname === '/'
          : pathname === prefix || pathname.startsWith(`${prefix}/`)
      if (matches && prefix.length > bestLen) {
        best = def
        bestLen = prefix.length
      }
    }
  }
  return best?.key ?? null
}
