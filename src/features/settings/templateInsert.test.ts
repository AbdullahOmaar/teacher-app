import { describe, expect, it } from 'vitest'
import { RECEIPT_TEMPLATE_KEYS } from '../invoices/apiReceipt'
import {
  TEMPLATE_KEY_ATTR,
  expandRangeToSpans,
  findTemplateSpans,
  insertTemplateKey,
  parseTemplateSegments,
  reconcileAtomicEdit,
  serializeEditorContent,
  serializeTemplateSegments,
  snapCaretOut,
} from './templateInsert'

describe('insertTemplateKey — إدراج مفتاح القالب عند المؤشر', () => {
  it('يدرج في موضع المؤشر ويضع المؤشر بعد المفتاح مباشرة', () => {
    const r = insertTemplateKey('أهلاً ، تم الدفع', '{name}', 6, 6)
    expect(r.value).toBe('أهلاً {name}، تم الدفع')
    expect(r.caret).toBe(6 + '{name}'.length)
  })

  it('يستبدل التحديد الحالي بالمفتاح', () => {
    const r = insertTemplateKey('المتبقي XXX جنيه', '{balance}', 8, 11)
    expect(r.value).toBe('المتبقي {balance} جنيه')
    expect(r.caret).toBe(8 + '{balance}'.length)
  })

  it('بلا تحديد (null) يلحق في آخر النص', () => {
    const r = insertTemplateKey('أهلاً ', '{guardian}', null, null)
    expect(r.value).toBe('أهلاً {guardian}')
    expect(r.caret).toBe(r.value.length)
  })

  it('تحديد فاسد (سالب أو معكوس) يسقط للإلحاق بدل الكسر', () => {
    expect(insertTemplateKey('نص', '{paid}', -1, 2).value).toBe('نص{paid}')
    expect(insertTemplateKey('نص', '{paid}', 2, 1).value).toBe('نص{paid}')
  })

  it('إدراج في أول النص وفي آخره', () => {
    expect(insertTemplateKey('تم', '{total}', 0, 0).value).toBe('{total}تم')
    expect(insertTemplateKey('تم', '{total}', 2, 2).value).toBe('تم{total}')
  })
})

describe('المتغيرات وحدات ذرّية (بند المالك 25)', () => {
  const TEXT = 'أهلاً {name}، المتبقي {balance} جنيه'

  it('findTemplateSpans بيلاقي كل المتغيرات بحدودها', () => {
    const spans = findTemplateSpans(TEXT)
    expect(spans.map((s) => s.key)).toEqual(['{name}', '{balance}'])
    expect(TEXT.slice(spans[0].start, spans[0].end)).toBe('{name}')
    expect(findTemplateSpans('نص بلا متغيرات')).toEqual([])
    expect(findTemplateSpans('قوس { ناقص')).toEqual([])
  })

  it('snapCaretOut بيطلع المؤشر من جوه المتغير لأقرب حافة ويسيب الحواف', () => {
    const spans = findTemplateSpans(TEXT)
    const mid = spans[0].start + 2
    const snapped = snapCaretOut(TEXT, mid)
    expect(snapped === spans[0].start || snapped === spans[0].end).toBe(true)
    expect(snapCaretOut(TEXT, spans[0].start)).toBe(spans[0].start)
    expect(snapCaretOut(TEXT, spans[0].end)).toBe(spans[0].end)
    expect(snapCaretOut(TEXT, 0)).toBe(0)
  })

  it('expandRangeToSpans بيتمدد للمتغير المقطوع جزئياً بس', () => {
    const spans = findTemplateSpans(TEXT)
    const exp = expandRangeToSpans(TEXT, spans[0].start + 1, spans[0].end + 2)
    expect(exp).toEqual({ start: spans[0].start, end: spans[0].end + 2 })
    // مدى برّه المتغيرات خالص = بلا تغيير
    expect(expandRangeToSpans(TEXT, 0, 3)).toEqual({ start: 0, end: 3 })
    // مدى بيحوي المتغير كله أصلاً = بلا تغيير
    expect(expandRangeToSpans(TEXT, spans[0].start, spans[0].end)).toEqual({
      start: spans[0].start,
      end: spans[0].end,
    })
  })

  it('reconcileAtomicEdit: مسح حرف من آخر متغير = مسح المتغير كله', () => {
    const broken = TEXT.slice(0, TEXT.indexOf('}') ) + TEXT.slice(TEXT.indexOf('}') + 1)
    const rec = reconcileAtomicEdit(TEXT, broken)
    expect(rec?.value).toBe('أهلاً ، المتبقي {balance} جنيه')
  })

  it('reconcileAtomicEdit: مسح حرف من أول متغير = مسح المتغير كله', () => {
    const i = TEXT.indexOf('{name}')
    const broken = TEXT.slice(0, i + 1) + TEXT.slice(i + 2)
    expect(reconcileAtomicEdit(TEXT, broken)?.value).toBe(
      'أهلاً ، المتبقي {balance} جنيه',
    )
  })

  it('reconcileAtomicEdit: تعديلات عادية برّه المتغيرات بتمر بلا تدخل (null)', () => {
    expect(reconcileAtomicEdit(TEXT, `${TEXT}!`)).toBeNull()
    expect(reconcileAtomicEdit(TEXT, TEXT.replace('أهلاً', 'مرحباً'))).toBeNull()
    expect(reconcileAtomicEdit(TEXT, TEXT)).toBeNull()
    // كتابة ملاصقة لحافة متغير (قبل {name} مباشرة) مش تعديل جوه المتغير
    const i = TEXT.indexOf('{name}')
    expect(reconcileAtomicEdit(TEXT, `${TEXT.slice(0, i)}x${TEXT.slice(i)}`)).toBeNull()
  })
})

describe('مقاطع العرض الموسومة (إصلاح المالك 2026-12-03)', () => {
  const KNOWN: ReadonlySet<string> = new Set(RECEIPT_TEMPLATE_KEYS.map(({ key }) => key))
  const ALL_TOKENS =
    'أهلاً {guardian}، إيصال الطالب {name} عن {period}: المدفوع {paid} من {total}، والمتبقي {balance}. شكراً لك.'

  it('parseTemplateSegments بيقطع كل متغير معروف مقطعاً مستقلاً بالترتيب', () => {
    const segs = parseTemplateSegments(ALL_TOKENS, KNOWN)
    expect(segs.filter((s) => s.kind === 'var').map((s) => s.key)).toEqual([
      '{guardian}',
      '{name}',
      '{period}',
      '{paid}',
      '{total}',
      '{balance}',
    ])
    // النصوص بين المتغيرات محفوظة حرفياً
    expect(segs[0]).toEqual({ kind: 'text', text: 'أهلاً ' })
    expect(segs[segs.length - 1]).toEqual({ kind: 'text', text: '. شكراً لك.' })
  })

  it('الذهاب والعودة متطابقان: serialize(parse(x)) === x لأي نص', () => {
    const cases = [
      ALL_TOKENS,
      'نص عادي بلا أي متغير',
      '',
      '{name}',
      '{name}{paid}',
      'سطر أول {name}\nسطر تانٍ {total}',
      'قوس { مش متغير ولا {unknown} معروف',
    ]
    for (const c of cases) {
      expect(serializeTemplateSegments(parseTemplateSegments(c, KNOWN))).toBe(c)
    }
  })

  it('متغير غير معروف {unknown} بيفضل نصاً حرفياً مش مقطع متغير', () => {
    const segs = parseTemplateSegments('أهلاً {unknown} و{name}', KNOWN)
    expect(segs).toEqual([
      { kind: 'text', text: 'أهلاً {unknown} و' },
      { kind: 'var', key: '{name}' },
    ])
  })

  it('serializeEditorContent بيرجع النص الخام من DOM فيه شرائح وأسطر', () => {
    const root = document.createElement('div')
    root.appendChild(document.createTextNode('أهلاً '))
    const chip = document.createElement('span')
    chip.setAttribute(TEMPLATE_KEY_ATTR, '{guardian}')
    chip.textContent = 'ولي الأمر' // التسمية المعروضة لا تدخل التسلسل أبداً
    root.appendChild(chip)
    root.appendChild(document.createTextNode('، الإجمالي '))
    const chip2 = document.createElement('span')
    chip2.setAttribute(TEMPLATE_KEY_ATTR, '{total}')
    chip2.textContent = 'الإجمالي'
    root.appendChild(chip2)
    root.appendChild(document.createElement('br'))
    root.appendChild(document.createTextNode('شكراً'))
    expect(serializeEditorContent(root)).toBe('أهلاً {guardian}، الإجمالي {total}\nشكراً')
  })

  it('serializeEditorContent بيتجاهل تسميات الشرائح تماماً وبياخد المفاتيح من الخاصية بس', () => {
    const root = document.createElement('div')
    const chip = document.createElement('span')
    chip.setAttribute(TEMPLATE_KEY_ATTR, '{paid}')
    chip.textContent = '{paid}' // حتى لو التسمية اتلخبطت، التسلسل من الخاصية
    root.appendChild(chip)
    expect(serializeEditorContent(root)).toBe('{paid}')
  })
})
