import { describe, expect, it } from 'vitest'
import { classifyRows, planLimitWarning, type ParsedStudentRow } from './logic'
import { t } from '../../../i18n'

const row = (over: Partial<ParsedStudentRow> & { rowNumber: number }): ParsedStudentRow => ({
  name: '',
  code: null,
  grade: null,
  school: null,
  phone: null,
  guardian_name: null,
  guardian_phone: null,
  group_name: null,
  level_note: null,
  price_raw: null,
  ...over,
})

const existing = [
  { name: 'أحمد محمد علي', public_code: 'K7X2P9QW', phone: '01001234567' },
  { name: 'سارة علي', public_code: 'AB12CD34', phone: null },
]

describe('classifyRows — كشف التكرار (3A-913)', () => {
  it('كود مطابق لطالب حالي ⇒ duplicate', () => {
    const [c] = classifyRows([row({ rowNumber: 1, name: 'غيره', code: 'k7x2p9qw' })], existing)
    expect(c.status).toBe('duplicate')
    expect(c.reason).toBe(t('students.impReasonCodeExists', { code: 'k7x2p9qw' }))
  })
  it('موبايل مطابق لطالب حالي ⇒ duplicate', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'غيره', phone: '01001234567' })],
      existing,
    )
    expect(c.status).toBe('duplicate')
  })
  it('مكرر داخل الملف بنفس الكود/الموبايل ⇒ duplicate للثاني فقط', () => {
    const out = classifyRows(
      [
        row({ rowNumber: 1, name: 'أ', phone: '01112223334' }),
        row({ rowNumber: 2, name: 'ب', phone: '01112223334' }),
      ],
      [],
    )
    expect(out.map((c) => c.status)).toEqual(['ready', 'duplicate'])
    expect(out[1].reason).toBe(t('students.impReasonDupPhoneInFile', { row: 1 }))
  })
  it('قاعدة 4: صف بلا كود ولا موبايل بنفس اسم طالب حالي ⇒ duplicate', () => {
    const [c] = classifyRows([row({ rowNumber: 1, name: 'أحمد محمد علي' })], existing)
    expect(c.status).toBe('duplicate')
    expect(c.reason).toBe(t('students.impReasonNameExists', { name: 'أحمد محمد علي' }))
  })
  it('قاعدة 4: صفان بلا مفتاح بنفس الاسم داخل الملف ⇒ الثاني duplicate', () => {
    const out = classifyRows(
      [
        row({ rowNumber: 1, name: 'مريم حسن' }),
        row({ rowNumber: 2, name: 'مريم  حسن' }),
      ],
      [],
    )
    expect(out.map((c) => c.status)).toEqual(['ready', 'duplicate'])
    expect(out[1].reason).toBe(t('students.impReasonDupNameInFile', { row: 1 }))
  })
  it('قاعدة 4: اسم بلا مفتاح غير موجود ⇒ ready', () => {
    const [c] = classifyRows([row({ rowNumber: 1, name: 'عمر خالد' })], existing)
    expect(c.status).toBe('ready')
  })
  it('قاعدة 4: صف بمفتاح بنفس اسم طالب حالي لا يُعلَّم بالاسم', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد محمد علي', code: 'ZZ99ZZ99', phone: '01599998888' })],
      existing,
    )
    expect(c.status).toBe('ready')
  })
  it('قاعدة 4: صف بلا مفتاح بنفس اسم صف سابق بمفتاح لا يُعلَّم', () => {
    const out = classifyRows(
      [
        row({ rowNumber: 1, name: 'أحمد محمد علي', phone: '01112223334' }),
        row({ rowNumber: 2, name: 'أحمد محمد علي' }),
      ],
      [],
    )
    expect(out.map((c) => c.status)).toEqual(['ready', 'ready'])
  })
})

describe('classifyRows — أرقام عربية مرفوضة (MR-D19)', () => {
  it('موبايل طالب بأرقام عربية مشرقية ⇒ error برسالة الأرقام العربية', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد', phone: '٠١٠٠١٢٣٤٥٦٧' })],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(t('students.impReasonPhoneArabicDigits', { phone: '٠١٠٠١٢٣٤٥٦٧' }))
  })
  it('موبايل طالب بأرقام عربية ممتدة (۰-۹) ⇒ error برسالة الأرقام العربية', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد', phone: '۰۱۰۰۱۲۳۴۵۶۷' })],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(t('students.impReasonPhoneArabicDigits', { phone: '۰۱۰۰۱۲۳۴۵۶۷' }))
  })
  it('موبايل ولي أمر بأرقام عربية ⇒ error برسالة ولي الأمر لا «جاهز»', () => {
    const [c] = classifyRows(
      [
        row({
          rowNumber: 1,
          name: 'أحمد',
          phone: '01001234567',
          guardian_phone: '٠١١١٢٢٢٣٣٣٤',
        }),
      ],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(
      t('students.impReasonGuardianPhoneArabicDigits', { phone: '٠١١١٢٢٢٣٣٣٤' }),
    )
  })
  it('سعر خاص بأرقام عربية ⇒ error برسالة السعر', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد', phone: '01001234567', price_raw: '١٠٠' })],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(t('students.impReasonPriceArabicDigits', { price: '١٠٠' }))
  })
  it('موبايل ولي أمر ASCII غير صالح ⇒ error برسالة ولي الأمر (لا «جاهز» ثم فشل عند الحفظ)', () => {
    const [c] = classifyRows(
      [
        row({
          rowNumber: 1,
          name: 'أحمد',
          phone: '01001234567',
          guardian_phone: '123',
        }),
      ],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(t('students.impReasonGuardianPhoneInvalid', { phone: '123' }))
  })
  it('موبايل ولي أمر صالح ⇒ ready', () => {
    const [c] = classifyRows(
      [
        row({
          rowNumber: 1,
          name: 'أحمد',
          phone: '01001234567',
          guardian_phone: '01112223334',
        }),
      ],
      [],
    )
    expect(c.status).toBe('ready')
  })
})

describe('classifyRows — خلايا الصيغ (MR-D19)', () => {
  it('اسم =HYPERLINK ⇒ error لا «جاهز»', () => {
    const [c] = classifyRows(
      [
        row({
          rowNumber: 1,
          name: '=HYPERLINK("http://x","أحمد")',
          phone: '01001234567',
        }),
      ],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(
      t('students.impReasonFormulaCell', {
        field: t('students.impFieldName'),
        value: '=HYPERLINK("http://x","أحمد")',
      }),
    )
  })
  it('صيغة في أي حقل (ولي الأمر/السعر) ⇒ error تسمّي الحقل', () => {
    const [c] = classifyRows(
      [
        row({
          rowNumber: 1,
          name: 'أحمد',
          phone: '01001234567',
          guardian_name: '=SUM(A1:A2)',
        }),
      ],
      [],
    )
    expect(c.status).toBe('error')
    expect(c.reason).toBe(
      t('students.impReasonFormulaCell', {
        field: t('students.impFieldGuardianName'),
        value: '=SUM(A1:A2)',
      }),
    )
  })
  it('علامة يساوي داخل النص (لا في أوله) ⇒ ready', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد = محمد', phone: '01001234567' })],
      [],
    )
    expect(c.status).toBe('ready')
  })
})

describe('planLimitWarning — تحذير حد الخطة في المعاينة (MR-D19)', () => {
  it('بلا حد (null) ⇒ بلا تحذير', () => {
    expect(planLimitWarning(null, 40, 20)).toBeNull()
  })
  it('الاستيراد ضمن المتبقي ⇒ بلا تحذير', () => {
    expect(planLimitWarning(50, 42, 5)).toBeNull()
  })
  it('الاستيراد يساوي المتبقي تماماً ⇒ بلا تحذير', () => {
    expect(planLimitWarning(50, 42, 8)).toBeNull()
  })
  it('تجاوز الحد ⇒ exceeds بعدد القابل للحفظ', () => {
    expect(planLimitWarning(50, 42, 10)).toEqual({
      kind: 'exceeds',
      used: 42,
      limit: 50,
      importCount: 10,
      saveable: 8,
    })
  })
  it('عند الحد أصلاً ⇒ reached', () => {
    expect(planLimitWarning(50, 50, 3)).toEqual({ kind: 'reached', used: 50, limit: 50 })
  })
  it('فوق الحد أصلاً ⇒ reached', () => {
    expect(planLimitWarning(50, 53, 3)).toEqual({ kind: 'reached', used: 53, limit: 50 })
  })
  it('صفر صفوف للاستيراد ⇒ بلا تحذير', () => {
    expect(planLimitWarning(50, 50, 0)).toBeNull()
  })
})
