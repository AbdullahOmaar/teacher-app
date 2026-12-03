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

// ===========================================================================
// عرض المتغيرات شرائحَ موسومة بالعربية (إصلاح مالك 2026-12-03 من
// معاينته الحية): المتغير جوه نص القالب كان بيظهر خاماً بأقواسه واسمه
// الإنجليزي ({guardian}…) فبقى بيظهر بشريحة بلون الشرائح وكلمته
// العربية بس — بلا أقواس ولا أسماء إنجليزية في أي موضع مرئي. ده
// تغيير طبقة عرض فقط: النص المخزَّن وخط التعويض بيضلوا بالمفاتيح
// الخام، والمحرر الجديد (TemplateTextEditor) بيبني محتواه من المقاطع
// تحت وبيسلسل محتواه راجعاً بنفس الصيغة بالظبط (ذهاب وعودة متطابقان).
// ===========================================================================

export type TemplateSegment =
  | { kind: 'text'; text: string }
  | { kind: 'var'; key: string }

/**
 * تقطيع نص القالب لمقاطع عرض: كل متغير معروف (ضمن knownKeys) مقطع
 * مستقل، وكل ما عداه نص — بما فيه أي {…} غير معروف (بيفضل نصاً
 * حرفياً زي ما هو في التخزين وفي التعويض). النصوص المتجاورة مدموجة.
 */
export function parseTemplateSegments(
  text: string,
  knownKeys: ReadonlySet<string>,
): TemplateSegment[] {
  const segments: TemplateSegment[] = []
  const pushText = (chunk: string) => {
    if (!chunk) return
    const last = segments[segments.length - 1]
    if (last?.kind === 'text') last.text += chunk
    else segments.push({ kind: 'text', text: chunk })
  }
  let cursor = 0
  for (const span of findTemplateSpans(text)) {
    if (!knownKeys.has(span.key)) continue
    pushText(text.slice(cursor, span.start))
    segments.push({ kind: 'var', key: span.key })
    cursor = span.end
  }
  pushText(text.slice(cursor))
  return segments
}

/** عكس parseTemplateSegments: إعادة بناء النص المخزَّن من المقاطع */
export function serializeTemplateSegments(
  segments: readonly TemplateSegment[],
): string {
  return segments.map((s) => (s.kind === 'text' ? s.text : s.key)).join('')
}

/** اسم خاصية البيانات الحاملة للمفتاح الخام على عنصر شريحة المتغير */
export const TEMPLATE_KEY_ATTR = 'data-template-key'

/**
 * تسلسل محتوى محرر القالب (DOM) راجعاً للنص المخزَّن: عقدة نصية =
 * نصها، وعنصر شريحة (حامل TEMPLATE_KEY_ATTR) = مفتاحه الخام كاملاً،
 * و<br> = سطر جديد، وأي عنصر آخر = تسلسل أولاده بالترتيب.
 */
export function serializeEditorContent(root: Node): string {
  let out = ''
  const walk = (node: Node) => {
    if (node.nodeType === Node.TEXT_NODE) {
      out += node.textContent ?? ''
      return
    }
    if (node.nodeType !== Node.ELEMENT_NODE) return
    const el = node as HTMLElement
    const key = el.getAttribute(TEMPLATE_KEY_ATTR)
    if (key) {
      out += key
      return
    }
    if (el.tagName === 'BR') {
      out += '\n'
      return
    }
    node.childNodes.forEach(walk)
  }
  root.childNodes.forEach(walk)
  return out
}
