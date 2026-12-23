// ============================================================================
// قياسات أداء الويب الحية (Web Vitals) — PR-08 / P-21 من خطة الأداء
// ----------------------------------------------------------------------------
// قبل هذا الملف: صفر قياس أداء تشغيلي — بطء المدرسين الحقيقيين كان
// يُكتشف بالشكوى لا بالبيانات. القناة داخلية بالكامل (قرار 0053 نفسه:
// لا خدمة خارجية، البيانات لا تغادر المنصة) وتصميمها يطابق errorReporter:
//
// • PerformanceObserver خام — بلا اعتماد جديد (سياسة الاعتماديات).
// • كل مقياس يُبلَّغ مرة واحدة لكل تحميل صفحة، عند أول إخفاء للصفحة
//   (visibilitychange → hidden) أو pagehide — القيم النهائية لا الجزئية.
// • المُرسِل لا يرمي أبداً: الفشل (بما فيه غياب جدول 0098 قبل تطبيقه)
//   مصيره أثر وحدة تحكم فقط، ولا إعادة محاولة ولا إزعاج للمستخدم.
// • الخصوصية بالتصميم: المسار pathname فقط، لا مدخلات ولا معرّفات جهاز.
// ============================================================================

import { db, isSupabaseConfigured } from './supabase'

export type WebVitalMetric = 'LCP' | 'CLS' | 'INP' | 'FCP' | 'TTFB'
export type WebVitalRating = 'good' | 'needs-improvement' | 'poor'

/** عتبات التقييم القياسية (web.dev) — [جيد حتى، يحتاج تحسين حتى] */
const THRESHOLDS: Record<WebVitalMetric, [number, number]> = {
  LCP: [2500, 4000],
  CLS: [0.1, 0.25],
  INP: [200, 500],
  FCP: [1800, 3000],
  TTFB: [800, 1800],
}

export function rateWebVital(metric: WebVitalMetric, value: number): WebVitalRating {
  const [good, poor] = THRESHOLDS[metric]
  if (value <= good) return 'good'
  if (value <= poor) return 'needs-improvement'
  return 'poor'
}

let teacherContext: string | null = null

/** جسر السياق — يُضبط من نفس جسر errorReporter في App.tsx */
export function setWebVitalsTeacher(teacherId: string | null): void {
  teacherContext = teacherId
}

function currentRoute(): string | null {
  try {
    return window.location.pathname.slice(0, 300)
  } catch {
    return null
  }
}

function currentAppVersion(): string | null {
  try {
    return typeof __APP_VERSION__ !== 'undefined' ? __APP_VERSION__ : null
  } catch {
    return null
  }
}

const reported = new Set<WebVitalMetric>()

// مقياس واحد لكل تحميل صفحة (بدل حتى ٥ نداءات RPC لكل تحميل).
// التبديل اليومي يضمن إن كل المقاييس بتتجمع عبر التحميلات، مش مقياس واحد بس.
const METRIC_ROTATION: WebVitalMetric[] = ['LCP', 'CLS', 'INP', 'FCP', 'TTFB']

function pickMetricForThisLoad(): WebVitalMetric {
  try {
    return METRIC_ROTATION[new Date().getDate() % METRIC_ROTATION.length]
  } catch {
    return 'LCP'
  }
}

const chosenMetric = pickMetricForThisLoad()

/** إرسال قياس واحد — لا يرمي أبداً (نفس عقد reportClientError) */
export function reportWebVital(metric: WebVitalMetric, value: number): void {
  if (!isSupabaseConfigured) return
  if (metric !== chosenMetric) return
  if (reported.has(metric)) return
  if (!Number.isFinite(value) || value < 0) return
  reported.add(metric)
  try {
    void Promise.resolve(
      db().rpc('report_web_vital', {
        p_teacher_id: teacherContext,
        p_metric: metric,
        p_value: Math.round(value * 1000) / 1000,
        p_rating: rateWebVital(metric, value),
        p_route: currentRoute(),
        p_app_version: currentAppVersion(),
      }),
    ).then(
      ({ error: rpcError }) => {
        if (rpcError) {
          console.warn('[web-vitals] report dropped:', rpcError.message)
        }
      },
      () => {
        console.warn('[web-vitals] report dropped: network')
      },
    )
  } catch {
    console.warn('[web-vitals] report dropped: db not ready')
  }
}

interface VitalEntry {
  entryType: string
  startTime: number
  value?: number
  hadRecentInput?: boolean
  interactionId?: number
  duration?: number
  name?: string
}

let started = false

/** بدء المراقبة — يُستدعى مرة واحدة من main.tsx بجانب معالجات الأخطاء */
export function startWebVitals(): void {
  if (started) return
  started = true
  if (typeof PerformanceObserver === 'undefined') return

  let lcpValue = 0
  let clsValue = 0
  let inpValue = 0

  const observe = (type: string, handle: (entry: VitalEntry) => void) => {
    try {
      const po = new PerformanceObserver((list) => {
        for (const entry of list.getEntries() as VitalEntry[]) handle(entry)
      })
      po.observe({ type, buffered: true })
    } catch {
      // نوع قياس غير مدعوم في هذا المتصفح — يُتخطى بصمت (قياس غائب
      // خير من خطأ خام؛ قاعدة الفيتشر النائم)
    }
  }

  observe('largest-contentful-paint', (entry) => {
    lcpValue = entry.startTime
  })
  observe('layout-shift', (entry) => {
    if (!entry.hadRecentInput && typeof entry.value === 'number') {
      clsValue += entry.value
    }
  })
  observe('event', (entry) => {
    // تقريب INP القياسي: أطول زمن حدث تفاعلي (interactionId ≠ 0)
    if (entry.interactionId && typeof entry.duration === 'number') {
      inpValue = Math.max(inpValue, entry.duration)
    }
  })
  observe('paint', (entry) => {
    if (entry.name === 'first-contentful-paint') {
      reportWebVital('FCP', entry.startTime)
    }
  })

  try {
    const nav = performance.getEntriesByType('navigation')[0] as
      | { responseStart?: number }
      | undefined
    if (nav && typeof nav.responseStart === 'number') {
      reportWebVital('TTFB', nav.responseStart)
    }
  } catch {
    // لا تنقّل مقاس في هذه البيئة — يُتخطى
  }

  let flushed = false
  const flush = () => {
    if (flushed) return
    flushed = true
    if (lcpValue > 0) reportWebVital('LCP', lcpValue)
    if (clsValue > 0) reportWebVital('CLS', clsValue)
    if (inpValue > 0) reportWebVital('INP', inpValue)
  }
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') flush()
  })
  window.addEventListener('pagehide', flush)
}
