import { t } from '../../../i18n'
import type { ParsedFile } from './parseFile'
import { TEMPLATE_HEADERS } from './logic'

/**
 * لصق قائمة أسماء وأرقام مرة واحدة (OS-2020).
 *
 * المدرس عنده القائمة في واتساب أو ورقة: «اسم — رقم» في كل سطر. بدل ما
 * يدخل واحد واحد، بيلزق النص هنا وبنحوّله لنفس شكل `ParsedFile` اللي
 * بيقراه الاستيراد من الملفات — فالمعاينة والتصنيف والحفظ كلهم نفس
 * المسار بالحرف، ومفيش مسار إدخال تاني بيتفرّع.
 *
 * قواعد الفصل: تاب، أو فاصلة (`,` `،`)، أو شرطة (`-` `–`)، أو نقطتين،
 * أو مسافتين وأكثر. سطر بخانة واحدة = صف بلا رقم، والتصنيف بيحطه
 * «خطأ» ويستبعده تلقائياً بدل ما يتضاف ناقصاً.
 */

/**
 * ترويسات افتراضية لما النص الملزوق يبدأ بالبيانات على طول (بلا ترويسة):
 * نفس ترويسات القالب المستخدمة في الملفات (الاسم + موبايل الطالب) عشان
 * `autoMapHeaders` تعرف تربطهم بالحقول من غير قاموس تاني.
 */
export const PASTE_HEADERS: string[] = [TEMPLATE_HEADERS[1], TEMPLATE_HEADERS[4]]

const SPLIT = /\t|,|،|\s{2,}|\s+[-–—]\s+|:/

/** أرقام عربية-هندية (٠١٢…) → لاتينية، وأرقام فارسية كمان */
export function normalizeDigits(s: string): string {
  return s
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0))
}

/** خلايا سطر واحد بعد التطبيع والتشذيب */
export function splitPasteLine(line: string): string[] {
  const cells = normalizeDigits(line)
    .split(SPLIT)
    .map((c) => c.trim())
    .filter((c) => c.length > 0)
  if (cells.length > 1) return cells
  // سطر بمسافة واحدة بين الاسم والرقم («أحمد محمد 01000000001»): بنفصل عند
  // أول رقم طويل في آخر السطر — الاسم ممكن يكون كذا كلمة فالقطع على المسافة
  // الأولى غلط. أقل من ٧ أرقام = مش رقم موبايل، فالسطر يفضل خانة واحدة.
  const m = /^(.*\S)\s+(\d{7,})$/.exec(cells[0] ?? '')
  if (m) return [m[1].trim(), m[2]]
  return cells
}

/** هل السطر الأول ترويسة؟ (فيه «اسم» و«رقم/موبايل/تليفون» ومافيش أرقام) */
export function looksLikeHeader(cells: string[]): boolean {
  const joined = cells.join(' ')
  if (/\d{6,}/.test(joined)) return false
  return /اسم|name/i.test(joined) && /رقم|موبايل|هاتف|تليفون|phone|mobile/i.test(joined)
}

/**
 * نص ملزوق → `ParsedFile` جاهز للمعاينة. اسم الملف بيتسجل «لصق» عشان
 * رسائل الخطأ تعرف تقول مصدر الصف.
 */
/** نتيجة اللصق: الملف بنفس شكل الملفات + أرقام السطور اللي مش مفهومة */
export interface ParsedPaste extends ParsedFile {
  /** أرقام صفوف (١-based) مش مفهومة — بتتعلّم «خطأ» في المعاينة ومش بتتضاف */
  unclearRows: number[]
}

export function parsePastedText(text: string): ParsedPaste {
  const lines = text
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0)
  if (lines.length === 0) throw new Error(t('students.impPasteEmpty'))

  const firstCells = splitPasteLine(lines[0])
  const hasHeader = looksLikeHeader(firstCells)
  const headers = hasHeader ? firstCells : [...PASTE_HEADERS]
  const body = hasHeader ? lines.slice(1) : lines

  const unclearRows: number[] = []
  const rawRows = body.map((line, i) => {
    const cells = splitPasteLine(line)
    // صف بخانة واحدة = سطر مش مفهوم (اسم بلا رقم) — بيتعلّم «خطأ» ومش
    // بيتضاف لوحده، زي أي سطر اتقسم غلط.
    if (cells.length < 2) unclearRows.push(i + 1)
    return cells.length > 0 ? cells : [line]
  })
  if (rawRows.length === 0) throw new Error(t('students.impPasteEmpty'))

  return { fileName: t('students.impPasteSource'), headers, rawRows, unclearRows }
}
