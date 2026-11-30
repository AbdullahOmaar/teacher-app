import { ar } from './ar'
import type { Dict, I18nKey, Msg, Params } from './dict'
import { getLocale, type Locale } from './locale'

const pluralRulesByLocale: Record<Locale, Intl.PluralRules> = {
  ar: new Intl.PluralRules('ar-EG'),
  en: new Intl.PluralRules('en'),
}

/**
 * قاموس الإنجليزية يُحمَّل كسولاً (chunk مستقل — MR-D65): الحزمة
 * الأولية تحمل العربية فقط كما كانت، والإنجليزية تُجلب عند أول
 * إقلاع بلغة إنجليزية عبر ensureEnDict من main.tsx قبل أول تصيير.
 * حتى يُحمَّل تسقط t() للعربية — وهو ما لا يحدث بعد إقلاع مكتمل.
 */
let enDict: Dict | null = null
let enLoad: Promise<void> | null = null

export function ensureEnDict(): Promise<void> {
  enLoad ??= import('./en')
    .then((m) => {
      enDict = m.en
    })
    .catch((err: unknown) => {
      // فشل جلب chunk الإنجليزية (شبكة/نسخة قديمة): يبقى التطبيق
      // بالعربية بدل شاشة بيضاء، ويُعاد رمي الخطأ لمن يريد تسجيله —
      // الإقلاع في main.tsx يبتلع الرفض بتعليل موثّق هناك.
      enLoad = null
      throw err
    })
  return enLoad
}

/** للاختبارات فقط: حقن قاموس الإنجليزية تزامنياً دون جلب كسول */
export function setEnDictForTest(dict: Dict | null) {
  enDict = dict
}

function lookup(key: string, dict: unknown): Msg | undefined {
  let node: unknown = dict
  for (const part of key.split('.')) {
    if (typeof node !== 'object' || node === null) return undefined
    // اجتياز بالخصائص الذاتية فقط (تصليب 3A-302 — نتيجة Semgrep
    // ‏prototype-pollution-loop على سطر الاجتياز): بلا hasOwn كان جزء مثل
    // «__proto__» أو «constructor» يُقرأ من سلسلة البروتوتايب لا من القاموس
    // نفسه. المفاتيح ثوابت مكتوبة في الكود أصلاً فلا مسار استغلال فعلياً،
    // لكن الاجتياز الذاتي أصحّ دلالياً — وبلا أي تغيير سلوك لأي مفتاح
    // حقيقي في القاموس.
    if (!Object.hasOwn(node, part)) return undefined
    // كتم موضعي مبرر (لا إضعاف للبوابة): قاعدة Semgrep نمطية وتظل تُطلق
    // على أي فهرسة داخل حلقة رغم الحارس. الإيجابية كاذبة هنا بالإثبات:
    // الدالة قراءة فقط (لا إسناد لأي خاصية في أي مسار)، الاجتياز مقيد
    // بالخصائص الذاتية بالحارس أعلاه، والمفاتيح ثوابت I18nKey من الكود
    // لا مدخلات مستخدم. الاختبار «أجزاء بروتوتايب لا تتسرب» يثبّت ذلك.
    // nosemgrep: javascript.lang.security.audit.prototype-pollution.prototype-pollution-loop.prototype-pollution-loop
    node = (node as Record<string, unknown>)[part]
  }
  return typeof node === 'string' || (typeof node === 'object' && node !== null)
    ? (node as Msg)
    : undefined
}

/**
 * ترجمة مفتاح من قاموس اللغة النشطة (W7 — R-5؛ لغتان منذ MR-D65):
 * استيفاء {name} من الوسائط، واختيار صيغة الجمع بفئة CLDR عند وجود
 * count رقمي وقيمة جمعية — بقواعد جمع لغة القاموس المستخدم فعلاً.
 * مفتاح مفقود يعيد نفسه (يظهر في التطوير بدل فراغ صامت).
 */
export function t(key: I18nKey, params?: Params): string {
  const locale = getLocale()
  const useEn = locale === 'en' && enDict !== null
  const raw = lookup(key, useEn ? enDict : ar)
  if (raw === undefined) return key
  let str: string
  if (typeof raw === 'string') {
    str = raw
  } else {
    const count = params?.count
    const category =
      typeof count === 'number'
        ? pluralRulesByLocale[useEn ? 'en' : 'ar'].select(count)
        : 'other'
    str = raw[category] ?? raw.other
  }
  if (params) {
    str = str.replace(/\{(\w+)\}/g, (match, name: string) =>
      params[name] !== undefined ? String(params[name]) : match,
    )
  }
  return str
}

/**
 * خطاف المكوّنات (R-5): يعيد t نفسها — اللغة تُقرأ لحظياً من مخزن
 * locale عند كل استدعاء، والتبديل يعيد تحميل التطبيق (انظر
 * hooks/useLocale) فلا تحتاج المكوّنات اشتراكاً خاصاً.
 */
export function useT(): typeof t {
  return t
}
