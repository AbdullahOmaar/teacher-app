import { describe, expect, it } from 'vitest'
import { classifyRows, matchGroupByName, planLimitWarning, rowsToStudents, type ParsedStudentRow } from './logic'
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

describe('classifyRows — أرقام عربية في الموبايل تُقبَل وتُطبَّع (دفعة 11 — 140)', () => {
  it('موبايل طالب بأرقام عربية مشرقية ⇒ جاهز (التطبيع للقيمة عند التحليل)', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد', phone: '٠١٠٠١٢٣٤٥٦٧' })],
      [],
    )
    expect(c.status).toBe('ready')
  })
  it('موبايل طالب بأرقام عربية ممتدة (۰-۹) ⇒ جاهز', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'أحمد', phone: '۰۱۰۰۱۲۳۴۵۶۷' })],
      [],
    )
    expect(c.status).toBe('ready')
  })
  it('موبايل ولي أمر بأرقام عربية ⇒ جاهز لا «جاهز» كاذباً ثم فشل عند الحفظ', () => {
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
    expect(c.status).toBe('ready')
  })
  it('سعر خاص بأرقام عربية ⇒ error برسالة السعر (السعر بلا تطبيع أرقام)', () => {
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

describe('rowsToStudents — تطبيع دفعة 11 عند التحليل (140/177/143)', () => {
  const mapping = ['name', 'phone', 'guardian_phone', 'school'] as const
  it('اسم بمسافات زيادة ⇒ مقصوص ومدمج، وموبايل عربي ⇒ لاتيني موحّد', () => {
    const [s] = rowsToStudents(
      [['  أحمد   محمد  ', '٠١٠١٢٣٤٥٦٧٨', '٠١١١٢٢٢٣٣٣٤', '  مدرسة   النور  ']],
      [...mapping],
    )
    expect(s.name).toBe('أحمد محمد')
    expect(s.phone).toBe('01012345678')
    expect(s.guardian_phone).toBe('+201112223334')
    expect(s.school).toBe('مدرسة النور')
  })
  it('موبايل بلا صفر أول ⇒ يُستعاد صفره', () => {
    const [s] = rowsToStudents([['أحمد', '1000000098', null, null]], [...mapping])
    expect(s.phone).toBe('01000000098')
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

describe('classifyRows — سطور اللصق المش مفهومة (OS-2020)', () => {
  it('صف في forceErrorRows يبقى error ويستبعد حتى لو الاسم مقبول', () => {
    const [c] = classifyRows([row({ rowNumber: 1, name: 'سطر غلط' })], existing, new Set([1]))
    expect(c.status).toBe('error')
    expect(c.reason).toBe(t('students.impReasonUnclearLine'))
  })
  it('الصفوف التانية في نفس الدفعة مش بتتأثر', () => {
    const out = classifyRows(
      [
        row({ rowNumber: 1, name: 'سطر غلط' }),
        row({ rowNumber: 2, name: 'عمر خالد', phone: '01099887766' }),
      ],
      existing,
      new Set([1]),
    )
    expect(out.map((c) => c.status)).toEqual(['error', 'ready'])
  })
})

describe('(QA-2) عمود «المجموعات» في الاستيراد', () => {
  const groups = [
    { id: 'g1', name: 'فيزياء 3 ثانوي', archived_at: null },
    { id: 'g2', name: 'كيمياء قديمة', archived_at: '2026-01-01T00:00:00Z' },
  ]

  it('مطابقة الاسم بعد التطبيع (مسافات/حالة)', () => {
    expect(matchGroupByName('  فيزياء   3 ثانوي ', groups)?.id).toBe('g1')
    expect(matchGroupByName('كيمياء قديمة', groups)?.id).toBe('g2')
    expect(matchGroupByName('مش موجودة', groups)).toBeNull()
    expect(matchGroupByName(null, groups)).toBeNull()
  })

  it('اسم مجموعة مش موجودة ⇒ الصف خطأ صريح لا استيراد بلا تسجيل', () => {
    const [c] = classifyRows(
      [row({ rowNumber: 1, name: 'طالب', group_name: 'مجموعة وهمية' })],
      existing,
      undefined,
      { groups },
    )
    expect(c.status).toBe('error')
    expect(c.reason).toContain('مجموعة وهمية')
  })

  it('اسم موجود ⇒ جاهز، ولما المدرس يختار مجموعة للكل الفحص يتخطى', () => {
    const [ok] = classifyRows(
      [row({ rowNumber: 1, name: 'طالب', group_name: 'فيزياء 3 ثانوي' })],
      existing,
      undefined,
      { groups },
    )
    expect(ok.status).toBe('ready')
    const [skipped] = classifyRows(
      [row({ rowNumber: 1, name: 'طالب', group_name: 'مجموعة وهمية' })],
      existing,
      undefined,
      null,
    )
    expect(skipped.status).toBe('ready')
  })
})

describe('(QA-2) حدود الاستيراد', () => {
  it('اسم أطول من ٢٠٠ حرف ⇒ خطأ بحد الاسم نفسه، مش «الاسم إلزامي»', () => {
    const [c] = classifyRows([row({ rowNumber: 1, name: 'ا'.repeat(201) })], existing)
    expect(c.status).toBe('error')
    expect(c.reason).toBe(t('students.formNameTooLong'))
  })

  it('رسالة الموبايل غير الصالح بتعرض النص اللي كتبه المدرس لا المطبَّع', () => {
    const rows = rowsToStudents([['طالب', '0100 12']], ['name', 'phone'])
    const [c] = classifyRows(rows.map((r) => ({ ...r, rowNumber: 1 })), existing)
    expect(c.status).toBe('error')
    expect(c.reason).toContain('0100 12')
  })
})
