import { describe, expect, it } from 'vitest'
import type { GroupRow, InvoiceBalanceRow } from '../../types/database'
import {
  baseChargeFor,
  buildReceiptMessage,
  calendarSessionsInMonth,
  discountInputError,
  parseDiscountInput,
  DEFAULT_WA_TEMPLATE,
  filterInvoiceList,
  INVOICE_MONTH_ALL,
  invoiceMonthOptions,
  isUnpaid,
  payStateOf,
  periodLabel,
  periodYm,
  RECEIPT_TEMPLATE_KEYS,
  receiptWaUrl,
  resolveInvoiceMonthFilter,
  resolveMonthParam,
  splitArrears,
  summarizeStudentInvoices,
  summarizeUnpaidByStudent,
  type InvoiceListItem,
} from './api'

describe('isUnpaid — تعريف غير المسدد الموحد (PAT-4)', () => {
  it('رصيد موجب = غير مسدد، صفر أو سالب = مسدد', () => {
    expect(isUnpaid({ balance: 1 })).toBe(true)
    expect(isUnpaid({ balance: 0 })).toBe(false)
    expect(isUnpaid({ balance: -50 })).toBe(false)
  })
})

describe('payStateOf — حالة سداد الفاتورة', () => {
  it('رصيد صفر أو أقل = مسددة', () => {
    expect(payStateOf({ total: 300, paid: 300, balance: 0 })).toBe('paid')
    expect(payStateOf({ total: 0, paid: 0, balance: 0 })).toBe('paid')
  })
  it('رصيد مع دفع جزئي = جزئية، وبلا دفع = مستحقة', () => {
    expect(payStateOf({ total: 300, paid: 100, balance: 200 })).toBe('partial')
    expect(payStateOf({ total: 300, paid: 0, balance: 300 })).toBe('due')
  })
  it('ملغاة (0086) = حالة مستقلة — ولو رصيدها صفر في الـview', () => {
    expect(payStateOf({ total: 0, paid: 0, balance: 0, status: 'voided' })).toBe('voided')
    expect(payStateOf({ total: 300, paid: 0, balance: 300, status: 'voided' })).toBe('voided')
    expect(payStateOf({ total: 300, paid: 0, balance: 300, status: 'issued' })).toBe('due')
  })
})

describe('تسميات الفترة', () => {
  it('periodYm و periodLabel', () => {
    expect(periodYm('2026-11-01')).toBe('2026-11')
    expect(periodLabel('2026-11-01')).toBe('نوفمبر 2026')
    expect(periodLabel('2026-01-01')).toBe('يناير 2026')
  })
})

describe('calendarSessionsInMonth — البديل التقويمي', () => {
  const group: Pick<GroupRow, 'days'> = { days: [1, 3] } // اثنين + أربعاء
  it('يعدّ أيام الجدول داخل الشهر', () => {
    // نوفمبر 2026: الاثنين 2,9,16,23,30 (5) + الأربعاء 4,11,18,25 (4)
    expect(calendarSessionsInMonth(group, '2026-11-01')).toBe(9)
  })
  it('بلا أيام = صفر', () => {
    expect(calendarSessionsInMonth({ days: [] }, '2026-11-01')).toBe(0)
  })
})

describe('baseChargeFor — البند الأساسي للأنظمة الأربعة (§2.3)', () => {
  const ym = '2026-11'
  it('شهري ثابت: السعر كما هو', () => {
    expect(
      baseChargeFor({ billingType: 'monthly_fixed', price: 300, ym, prepaidQty: 0, attendedCount: 0 }),
    ).toEqual({ amount: 300, desc: 'اشتراك 2026-11' })
  })
  it('باقة أسبوعية: 4 × السعر', () => {
    expect(
      baseChargeFor({ billingType: 'weekly_package', price: 100, ym, prepaidQty: 0, attendedCount: 0 }),
    ).toEqual({ amount: 400, desc: 'باقة شهر 2026-11 (4 أسابيع)' })
  })
  it('مدفوعة مسبقاً: الكمية × السعر', () => {
    expect(
      baseChargeFor({ billingType: 'per_session_prepaid', price: 50, ym, prepaidQty: 8, attendedCount: 0 }),
    ).toEqual({ amount: 400, desc: '8 حصة مدفوعة مسبقاً' })
  })
  it('حسب الحضور: مرات الحضور × السعر — وصفر عند غياب الحضور', () => {
    expect(
      baseChargeFor({ billingType: 'per_session_attended', price: 40, ym, prepaidQty: 0, attendedCount: 5 }),
    ).toEqual({ amount: 200, desc: 'حصص حضرها (5)' })
    expect(
      baseChargeFor({ billingType: 'per_session_attended', price: 40, ym, prepaidQty: 0, attendedCount: 0 }),
    ).toEqual({ amount: 0, desc: 'حصص حضرها (0)' })
  })
})

describe('discountInputError — حارس خصم الإصدار (MR-D43)', () => {
  it('خصم سالب القيمة مرفوض صراحة برسالة عربية — لا يُبتلع بصمت', () => {
    expect(discountInputError(-50)).toBe('قيمة الخصم لا يمكن أن تكون سالبة')
    expect(discountInputError(-50, 300)).toBe('قيمة الخصم لا يمكن أن تكون سالبة')
  })
  it('خصم أكبر من البند الأساسي مرفوض برسالة الحارس، والمساوي له مسموح (إعفاء كامل)', () => {
    expect(discountInputError(400, 300)).toBe('الخصم أكبر من إجمالي الفاتورة')
    expect(discountInputError(300, 300)).toBeNull()
  })
  it('خصم صالح أو غائب يمر بلا خطأ', () => {
    expect(discountInputError(100, 300)).toBeNull()
    expect(discountInputError(0, 300)).toBeNull()
    expect(discountInputError(100)).toBeNull()
  })
})

describe('parseDiscountInput — قراءة حقل الخصم (MR-D110)', () => {
  it('الفراغ = بلا خصم، والرقم الصالح يمر بقيمته', () => {
    expect(parseDiscountInput('')).toEqual({ value: 0 })
    expect(parseDiscountInput('   ')).toEqual({ value: 0 })
    expect(parseDiscountInput('50')).toEqual({ value: 50 })
    expect(parseDiscountInput('-5')).toEqual({ value: -5 })
  })
  it('الأرقام العربية تُطبَّع وتُقرأ', () => {
    expect(parseDiscountInput('٥٠')).toEqual({ value: 50 })
  })
  it('نص غير رقمي خطأ صريح — لا يتحول لصفر بصمت', () => {
    expect(parseDiscountInput('abc')).toEqual({
      error: 'قيمة الخصم غير صالحة — اكتب رقمًا فقط',
    })
    expect(parseDiscountInput('50ج')).toEqual({
      error: 'قيمة الخصم غير صالحة — اكتب رقمًا فقط',
    })
  })
})

describe('رسالة الإيصال (§5.6)', () => {
  it('buildReceiptMessage يعوّض كل المتغيرات', () => {
    const msg = buildReceiptMessage(DEFAULT_WA_TEMPLATE, {
      guardian: 'أم أحمد',
      name: 'أحمد',
      periodMonth: '2026-11-01',
      paid: 200,
      total: 300,
      balance: 100,
    })
    expect(msg).toBe(
      'أهلاً أم أحمد، إيصال الطالب أحمد عن 2026-11: المدفوع 200\u00A0ج من 300\u00A0ج، والمتبقي 100\u00A0ج. شكراً لك.',
    )
  })
  it('قائمة RECEIPT_TEMPLATE_KEYS هي نفسها مفاتيح المحرك (مصدر وحيد للحقيقة)', () => {
    // منتقي المفاتيح في محرر القالب بيعرض القائمة دي — أي مفتاح فيها
    // لازم المحرك يعوّضه فعلاً، وأي مفتاح في القالب الافتراضي لازم
    // يكون فيها.
    const tpl = RECEIPT_TEMPLATE_KEYS.map((k) => k.key).join(' ')
    const msg = buildReceiptMessage(tpl, {
      guardian: 'ولي',
      name: 'طالب',
      periodMonth: '2026-11-01',
      paid: 1,
      total: 2,
      balance: 1,
    })
    expect(msg).not.toContain('{')
    for (const { key } of RECEIPT_TEMPLATE_KEYS) {
      expect(DEFAULT_WA_TEMPLATE).toContain(key)
    }
  })
  it('receiptWaUrl يفضّل رقم ولي الأمر ثم رقم الطالب', () => {
    expect(receiptWaUrl({ guardian_phone: '01012345678', phone: '01112345678' }, 'x')).toContain(
      'https://wa.me/201012345678',
    )
    expect(receiptWaUrl({ guardian_phone: null, phone: '01112345678' }, 'x')).toContain(
      'https://wa.me/201112345678',
    )
    expect(receiptWaUrl({ guardian_phone: null, phone: null }, 'x')).toBeNull()
  })
})

describe('splitArrears — تقسيم متأخرات الرئيسية (M4 — 3A-361)', () => {
  const row = (period_month: string, balance: number): InvoiceBalanceRow => ({
    invoice_id: `inv-${period_month}-${balance}`,
    teacher_id: 't1',
    student_id: 's1',
    group_id: 'g1',
    period_month,
    total: 300,
    paid: 300 - balance,
    balance,
    is_paid: balance <= 0,
    status: 'issued',
    voided_at: null,
    void_reason: null,
  })

  it('يقسّم على حدّ الشهر: فترة الشهر الحالي مستحقة، والأقدم متأخرة', () => {
    const rows = [
      row('2026-11-01', 300), // مستحق هذا الشهر
      row('2026-11-01', 150), // مستحق هذا الشهر
      row('2026-10-01', 200), // متأخر
      row('2026-09-01', 100), // متأخر
    ]
    expect(splitArrears(rows, '2026-11-01')).toEqual({
      unpaidCount: 4,
      arrearsTotal: 750,
      dueThisMonthCount: 2,
      dueThisMonthTotal: 450,
      overdueCount: 2,
      overdueTotal: 300,
    })
  })

  it('فواتير أشهر قادمة غير مسددة تدخل الإجمالي فقط — لا المستحق ولا المتأخر', () => {
    const rows = [row('2026-12-01', 300), row('2026-11-01', 100)]
    const split = splitArrears(rows, '2026-11-01')
    expect(split.unpaidCount).toBe(2)
    expect(split.arrearsTotal).toBe(400)
    expect(split.dueThisMonthCount).toBe(1)
    expect(split.overdueCount).toBe(0)
  })

  it('صفوف فارغة = أصفار كلها', () => {
    expect(splitArrears([], '2026-11-01')).toEqual({
      unpaidCount: 0,
      arrearsTotal: 0,
      dueThisMonthCount: 0,
      dueThisMonthTotal: 0,
      overdueCount: 0,
      overdueTotal: 0,
    })
  })

  it('مسدد بالكامل = أصفار حتى مع فواتير في الشهر الحالي وشهور أقدم', () => {
    const rows = [row('2026-11-01', 0), row('2026-10-01', 0), row('2026-09-01', -50)]
    expect(splitArrears(rows, '2026-11-01')).toEqual({
      unpaidCount: 0,
      arrearsTotal: 0,
      dueThisMonthCount: 0,
      dueThisMonthTotal: 0,
      overdueCount: 0,
      overdueTotal: 0,
    })
  })
})

// ---------------------------------------------------------------------------
// استخراج PAT-4 (دفعة #10): اختبارات توصيف للدالتين المستخرجتين حرفياً من
// InvoicesPage وStudentPaymentsTab — تثبت السلوك القائم قبل/بعد النقل.
// ---------------------------------------------------------------------------

const invItem = (over: Partial<InvoiceListItem>): InvoiceListItem => ({
  invoice_id: 'inv-1',
  teacher_id: 't1',
  student_id: 's1',
  group_id: 'g1',
  period_month: '2026-11-01',
  total: 300,
  paid: 0,
  balance: 300,
  is_paid: false,
  status: 'issued',
  voided_at: null,
  void_reason: null,
  created_at: '2026-11-01T00:00:00Z',
  student_name: 'أحمد سمير',
  student_code: 'ST-1',
  group_name: 'السبت',
  ...over,
})

describe('summarizeUnpaidByStudent — تجميع غير المسدد لكل طالب', () => {
  const CM = '2026-11'
  it('قائمة فارغة: مجموعتان فارغتان بأصفار', () => {
    expect(summarizeUnpaidByStudent([], CM)).toEqual({
      overdue: { rows: [], total: 0, count: 0 },
      currentDue: { rows: [], total: 0, count: 0 },
    })
  })
  it('يجمّع فواتير الطالب الواحد ويرتّب تنازلياً بالمبلغ', () => {
    const out = summarizeUnpaidByStudent(
      [
        invItem({ invoice_id: 'a', student_id: 's1', balance: 300 }),
        invItem({ invoice_id: 'b', student_id: 's1', balance: 100, period_month: '2026-11-01' }),
        invItem({ invoice_id: 'c', student_id: 's2', student_name: 'خالد', balance: 500 }),
      ],
      CM,
    )
    expect(out.currentDue.rows).toEqual([
      { studentId: 's2', name: 'خالد', total: 500 },
      { studentId: 's1', name: 'أحمد سمير', total: 400 },
    ])
    expect(out.currentDue.total).toBe(900)
    expect(out.currentDue.count).toBe(2)
    expect(out.overdue).toEqual({ rows: [], total: 0, count: 0 })
  })
  it('الحد الفاصل: فترة أقدم = متأخر، والشهر الحالي والأحدث = مستحق حالي', () => {
    const out = summarizeUnpaidByStudent(
      [
        invItem({ invoice_id: 'old', period_month: '2026-10-01', balance: 200 }),
        invItem({ invoice_id: 'cur', period_month: '2026-11-01', balance: 300 }),
        invItem({ invoice_id: 'fut', period_month: '2026-12-01', balance: 400 }),
      ],
      CM,
    )
    expect(out.overdue.rows).toEqual([{ studentId: 's1', name: 'أحمد سمير', total: 200 }])
    expect(out.currentDue.total).toBe(700)
  })
  it('المسددة (رصيد صفر) تُستبعد من المجموعتين', () => {
    const out = summarizeUnpaidByStudent(
      [invItem({ balance: 0, paid: 300, is_paid: true })],
      CM,
    )
    expect(out.currentDue.count).toBe(0)
    expect(out.overdue.count).toBe(0)
  })
})

describe('summarizeStudentInvoices — ملخص فواتير طالب واحد', () => {
  it('المستحق من غير المسدد فقط، والمدفوع من الكل', () => {
    expect(
      summarizeStudentInvoices([
        invItem({ balance: 300, paid: 0 }),
        invItem({ balance: 0, paid: 250, is_paid: true }),
        invItem({ balance: 100, paid: 50 }),
      ]),
    ).toEqual({ dueTotal: 400, dueCount: 2, totalPaid: 300 })
  })
  it('قائمة فارغة: أصفار', () => {
    expect(summarizeStudentInvoices([])).toEqual({ dueTotal: 0, dueCount: 0, totalPaid: 0 })
  })
})

describe('invoiceMonthOptions — شهور البيانات الفعلية', () => {
  it('شهور مميزة بلا تكرار، الأحدث أولاً', () => {
    const out = invoiceMonthOptions([
      invItem({ invoice_id: 'a', period_month: '2026-09-01' }),
      invItem({ invoice_id: 'b', period_month: '2026-11-01' }),
      invItem({ invoice_id: 'c', period_month: '2026-11-01' }),
      invItem({ invoice_id: 'd', period_month: '2026-10-01' }),
    ])
    expect(out).toEqual(['2026-11-01', '2026-10-01', '2026-09-01'])
  })
  it('شهر واحد فقط: خيار واحد (شرط إخفاء المنتقي في الصفحة)', () => {
    const out = invoiceMonthOptions([
      invItem({ invoice_id: 'a' }),
      invItem({ invoice_id: 'b' }),
    ])
    expect(out).toEqual(['2026-11-01'])
  })
  it('قائمة فارغة: لا شهور', () => {
    expect(invoiceMonthOptions([])).toEqual([])
  })
})

describe('resolveInvoiceMonthFilter — القيمة الفعّالة لفلتر الشهر', () => {
  const months = ['2026-11-01', '2026-10-01', '2026-09-01']
  it('بلا اختيار والشهر الحالي موجود: الافتراضي هو الشهر الحالي', () => {
    expect(resolveInvoiceMonthFilter(null, months, '2026-11-01')).toBe('2026-11-01')
  })
  it('بلا اختيار والشهر الحالي غائب من البيانات: «كل الشهور» حتى لا تفتح الصفحة فارغة', () => {
    expect(resolveInvoiceMonthFilter(null, months, '2026-12-01')).toBe(INVOICE_MONTH_ALL)
  })
  it('اختيار صريح «كل الشهور» يُحترم دائماً', () => {
    expect(resolveInvoiceMonthFilter(INVOICE_MONTH_ALL, months, '2026-11-01')).toBe(
      INVOICE_MONTH_ALL,
    )
  })
  it('اختيار صريح لشهر موجود يُحترم', () => {
    expect(resolveInvoiceMonthFilter('2026-09-01', months, '2026-11-01')).toBe('2026-09-01')
  })
  it('اختيار لشهر اختفى من البيانات: رجوع للافتراضي (الحالي إن وُجد وإلا الكل)', () => {
    expect(resolveInvoiceMonthFilter('2026-08-01', months, '2026-11-01')).toBe('2026-11-01')
    expect(resolveInvoiceMonthFilter('2026-08-01', months, '2026-12-01')).toBe(INVOICE_MONTH_ALL)
  })
  it('لا بيانات أصلاً: «كل الشهور»', () => {
    expect(resolveInvoiceMonthFilter(null, [], '2026-11-01')).toBe(INVOICE_MONTH_ALL)
  })
})

describe('filterInvoiceList — شهر ∩ حالة ∩ بحث', () => {
  const rows = [
    invItem({ invoice_id: 'nov-due', period_month: '2026-11-01', balance: 300, paid: 0 }),
    invItem({
      invoice_id: 'nov-paid',
      period_month: '2026-11-01',
      student_name: 'خالد',
      balance: 0,
      paid: 300,
      is_paid: true,
    }),
    invItem({ invoice_id: 'oct-partial', period_month: '2026-10-01', balance: 100, paid: 200 }),
    invItem({ invoice_id: 'sep-due', period_month: '2026-09-01', balance: 250, paid: 0 }),
    invItem({
      invoice_id: 'nov-voided',
      period_month: '2026-11-01',
      total: 0,
      balance: 0,
      paid: 0,
      is_paid: true,
      status: 'voided',
      void_reason: 'أُصدرت بالخطأ',
    }),
  ]
  const ids = (list: InvoiceListItem[]) => list.map((i) => i.invoice_id)
  it('شهر محدد: فواتيره فقط', () => {
    expect(
      ids(filterInvoiceList(rows, { month: '2026-11-01', status: 'all', query: '' })),
    ).toEqual(['nov-due', 'nov-paid', 'nov-voided'])
  })
  it('«كل الشهور»: لا قيد على الفترة', () => {
    expect(
      ids(filterInvoiceList(rows, { month: INVOICE_MONTH_ALL, status: 'all', query: '' })),
    ).toEqual(['nov-due', 'nov-paid', 'oct-partial', 'sep-due', 'nov-voided'])
  })
  it('شهر ∩ حالة: مسددة نوفمبر فقط', () => {
    expect(
      ids(filterInvoiceList(rows, { month: '2026-11-01', status: 'paid', query: '' })),
    ).toEqual(['nov-paid'])
    expect(
      ids(filterInvoiceList(rows, { month: INVOICE_MONTH_ALL, status: 'partial', query: '' })),
    ).toEqual(['oct-partial'])
    expect(
      ids(filterInvoiceList(rows, { month: '2026-10-01', status: 'due', query: '' })),
    ).toEqual(['oct-partial'])
  })
  it('شهر ∩ بحث: الاسم داخل الشهر المختار فقط', () => {
    expect(
      ids(filterInvoiceList(rows, { month: INVOICE_MONTH_ALL, status: 'all', query: 'خالد' })),
    ).toEqual(['nov-paid'])
    expect(
      ids(filterInvoiceList(rows, { month: '2026-10-01', status: 'all', query: 'خالد' })),
    ).toEqual([])
  })
  it('البحث باسم الشهر يعمل مع «كل الشهور» كما كان', () => {
    expect(
      ids(filterInvoiceList(rows, { month: INVOICE_MONTH_ALL, status: 'all', query: 'أكتوبر' })),
    ).toEqual(['oct-partial'])
  })
  it('ملغاة (0086): رقيقتها تعزلها، ورصيدها الصفر لا يحسبها مسددة', () => {
    expect(
      ids(filterInvoiceList(rows, { month: INVOICE_MONTH_ALL, status: 'voided', query: '' })),
    ).toEqual(['nov-voided'])
    expect(
      ids(filterInvoiceList(rows, { month: INVOICE_MONTH_ALL, status: 'paid', query: '' })),
    ).toEqual(['nov-paid'])
  })
})

describe('resolveMonthParam — شهر الفواتير من رابط الصفحة (OS-2017)', () => {
  it('يقبل YYYY-MM ويطبّعه لأول يوم الشهر', () => {
    expect(resolveMonthParam('2026-11')).toBe('2026-11-01')
  })
  it('يقبل أول يوم الشهر بصيغة كاملة', () => {
    expect(resolveMonthParam('2026-11-01')).toBe('2026-11-01')
  })
  it('يرفض الغياب والقيم غير الصالحة', () => {
    expect(resolveMonthParam(null)).toBeNull()
    expect(resolveMonthParam('')).toBeNull()
    expect(resolveMonthParam('نوفمبر')).toBeNull()
    expect(resolveMonthParam('2026-13')).toBeNull()
    expect(resolveMonthParam('2026-00')).toBeNull()
    // يوم مش أول الشهر: الفلتر بيقارن بأول يوم، فالقيمة دي مش شهر
    expect(resolveMonthParam('2026-11-15')).toBeNull()
    // لاحقة وقت أو أي زيادة مش صالحة
    expect(resolveMonthParam('2026-11-01T00:00:00')).toBeNull()
  })
  it('يقبل مسافات حوالين القيمة', () => {
    expect(resolveMonthParam(' 2026-09 ')).toBe('2026-09-01')
  })
})
