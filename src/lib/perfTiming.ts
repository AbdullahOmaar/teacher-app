/**
 * قياس زمن خفيف لنداءات RPC (OS-17): المدة + حجم الناتج، بلا أي طلب شبكة
 * إضافي وبلا جدول جديد. العينات في الذاكرة (آخر ٢٠٠) ومتاحة من
 * window.__perfSamples، فتُقرأ الأرقام من DevTools على /admin أو الرئيسية
 * بدل التخمين من برّه.
 */
export interface PerfSample {
  /** اسم النداء كما نسمّيه (home_payload / platform_dashboard) */
  name: string
  /** المدة بالمللي ثانية، بمنزلة عشرية واحدة */
  ms: number
  /** طول المصفوفة أو عدد مفاتيح الكائن — null لو الناتج مش قابلاً للعد */
  rows: number | null
  /** وقت العينة ISO */
  at: string
}

const MAX_SAMPLES = 200
const SAMPLES: PerfSample[] = []

function now(): number {
  return typeof performance !== 'undefined' && typeof performance.now === 'function'
    ? performance.now()
    : Date.now()
}

/** عدد الصفوف/المفاتيح في ناتج النداء — للتمييز بين «سريع وفاضي» و«سريع بمئات الصفوف» */
export function rowsOf(data: unknown): number | null {
  if (Array.isArray(data)) return data.length
  if (data && typeof data === 'object') return Object.keys(data as object).length
  return null
}

function record(name: string, started: number, rows: number | null, failed: boolean): void {
  const ms = Math.round((now() - started) * 10) / 10
  const sample: PerfSample = {
    name: failed ? `${name} (failed)` : name,
    ms,
    rows,
    at: new Date().toISOString(),
  }
  SAMPLES.push(sample)
  if (SAMPLES.length > MAX_SAMPLES) SAMPLES.shift()
  const w = globalThis as { __perfSamples?: PerfSample[] }
  w.__perfSamples = SAMPLES
  if (typeof console !== 'undefined' && typeof console.info === 'function') {
    console.info(
      `[perf] ${sample.name}: ${sample.ms}ms`,
      sample.rows === null ? '' : `rows=${sample.rows}`,
    )
  }
}

/** عينات حالية (نسخة) */
export function perfSamples(): PerfSample[] {
  return [...SAMPLES]
}

/** تصفير العينات — للاختبارات ولبداية قياس نظيف */
export function clearPerfSamples(): void {
  SAMPLES.length = 0
}

/** يقيس نداءً ويسجّل عيّنة، ويعيد رمي أي خطأ كما هو بعد التسجيل */
export async function timed<T>(name: string, fn: () => Promise<T>): Promise<T> {
  const started = now()
  try {
    const out = await fn()
    record(name, started, rowsOf(out), false)
    return out
  } catch (err) {
    record(name, started, null, true)
    throw err
  }
}
