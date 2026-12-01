// ===========================================================================
// إدراج مفتاح متغير في نص قالب رسالة الإيصال عند المؤشر (ملاحظات المالك
// 2026-11-28 — بند ٣): دالة صافية بلا أي اعتماد على الـDOM — بتاخد النص
// وموضع التحديد الحالي وترجع النص الجديد وموضع المؤشر بعد الإدراج،
// والمكوّن مسؤول عن تطبيقها على الـtextarea وإرجاع التركيز والمؤشر.
// غياب تحديد صالح (المستخدم لم يلمس النص بعد) = إلحاق في الآخر.
// ===========================================================================

export function insertTemplateKey(
  text: string,
  key: string,
  selStart: number | null,
  selEnd: number | null,
): { value: string; caret: number } {
  const valid =
    selStart !== null &&
    selEnd !== null &&
    selStart >= 0 &&
    selEnd >= selStart &&
    selStart <= text.length
  if (!valid) {
    const value = text + key
    return { value, caret: value.length }
  }
  const end = Math.min(selEnd, text.length)
  const value = text.slice(0, selStart) + key + text.slice(end)
  return { value, caret: selStart + key.length }
}

// ===========================================================================
// المتغيرات وحدات ذرّية (بند مالك 2026-12-01 رقم 25): المتغير جوا نص
// القالب عنصر واحد — بيتحط كوحدة (insertTemplateKey فوق)، والمؤشر ما
// يقفش جواه أبداً، ومسحه بيتم كله مرة واحدة مش حرف حرف، وأي تعديل
// يلمس جزء منه بيتحول تلقائياً لتعديل على الوحدة كلها. دوال صافية
// هنا والمكوّن بيوصّلها بأحداث الـtextarea.
// ===========================================================================

export interface TemplateSpan {
  start: number
  /** نهاية حصرية (بعد } مباشرة) */
  end: number
  key: string
}

const TEMPLATE_SPAN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/g

/** كل مقاطع المتغيرات {key} في النص بترتيب ظهورها */
export function findTemplateSpans(text: string): TemplateSpan[] {
  const spans: TemplateSpan[] = []
  for (const m of text.matchAll(TEMPLATE_SPAN_RE)) {
    spans.push({ start: m.index, end: m.index + m[0].length, key: m[0] })
  }
  return spans
}

/**
 * إخراج مؤشر مطوي من جوه متغير: لو الموضع داخل مقطع بصرامة
 * (start < pos < end) بيتنقل لأقرب حافة؛ على الحواف نفسها بيبقى.
 */
export function snapCaretOut(text: string, pos: number): number {
  for (const s of findTemplateSpans(text)) {
    if (pos > s.start && pos < s.end) {
      return pos - s.start <= s.end - pos ? s.start : s.end
    }
  }
  return pos
}

/**
 * توسيع مدى [start, end) بحيث لا يقطع أي متغير من النص: أي مقطع
 * متقاطع جزئياً مع المدى بيتمدد المدى لحدوده الكاملة. مقطع محتوى
 * بالكامل أو خارج المدى لا يغيّر شيئاً.
 */
export function expandRangeToSpans(
  text: string,
  start: number,
  end: number,
): { start: number; end: number } {
  let s = start
  let e = end
  for (const span of findTemplateSpans(text)) {
    if (span.start < e && span.end > s && (span.start < s || span.end > e)) {
      s = Math.min(s, span.start)
      e = Math.max(e, span.end)
    }
  }
  return { start: s, end: e }
}

/**
 * تسوية تعديل خام على النص مع ذرّية المتغيرات: لو المنطقة المستبدلة
 * بين النص القديم والجديد بتقطع متغيراً جزئياً، التعديل بيُعاد
 * تطبيقه على حدود المتغير الكاملة (مسح حرف من آخر متغير = مسح
 * المتغير كله). لا مساس بأي متغير ⇒ null (التعديل يمر كما هو).
 */
export function reconcileAtomicEdit(
  oldText: string,
  newText: string,
): { value: string; caret: number } | null {
  if (oldText === newText) return null
  let p = 0
  const maxP = Math.min(oldText.length, newText.length)
  while (p < maxP && oldText[p] === newText[p]) p++
  let s = 0
  while (
    s < Math.min(oldText.length - p, newText.length - p) &&
    oldText[oldText.length - 1 - s] === newText[newText.length - 1 - s]
  ) {
    s++
  }
  const oldEnd = oldText.length - s
  const newEnd = newText.length - s
  const expanded = expandRangeToSpans(oldText, p, oldEnd)
  if (expanded.start === p && expanded.end === oldEnd) return null
  const inserted = newText.slice(p, newEnd)
  const value = oldText.slice(0, expanded.start) + inserted + oldText.slice(expanded.end)
  return { value, caret: expanded.start + inserted.length }
}
