import { beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { createPayment, paymentInputError, voidInvoice, voidPayment } from './apiPayments'
import type { PaymentRow } from '../../types/database'

/**
 * حارس الدفع الزائد (3A-910): ‏createPayment كان يقبل أي مبلغ موجب —
 * دفعة 500 على فاتورة رصيدها 400 كانت تمرّ وتترك الرصيد −100. هذه
 * الاختبارات تثبت العقد الجديد: القراءة الحية من invoice_balances قبل
 * حجز رقم الإيصال، والرفض برسالة عربية ودودة عند التجاوز، والسماح عند
 * المساواة التامة والدفع الجزئي.
 */

const h = vi.hoisted(() => ({
  /** رصيد الـview — ‏null يعني غياب الصف (فاتورة لا تخص المدرس) */
  balance: null as number | null,
  balanceError: null as unknown,
  rpcCalls: 0,
  rpcName: null as string | null,
  rpcArgs: null as unknown,
  rpcError: null as unknown,
  insertCalls: 0,
  insertedPayload: null as Record<string, unknown> | null,
  /** صف يرجعه بحث مفتاح عدم التكرار في أول استدعاء — null يعني لا صف */
  lookupRow: null as Record<string, unknown> | null,
  /** صف يرجعه البحث في الاستدعاءات التالية (إعادة إرسال/سباق) */
  lookupRowSecond: null as Record<string, unknown> | null,
  lookupCalls: 0,
  lookupError: null as unknown,
  /** خطأ يُرجعه الإدراج (مثلاً {code: '23505'} لمحاكاة سباق المفتاح) */
  insertError: null as unknown,
}))

vi.mock('../../lib/supabase', () => {
  function balancesChain() {
    const chain: Record<string, unknown> = {}
    chain.select = () => chain
    chain.eq = () => chain
    chain.maybeSingle = async () => ({
      data: h.balance === null ? null : { balance: h.balance },
      error: h.balanceError,
    })
    return chain
  }
  function paymentsChain() {
    const chain: Record<string, unknown> = {}
    chain.insert = (payload: Record<string, unknown>) => {
      h.insertCalls++
      h.insertedPayload = payload
      return chain
    }
    chain.update = () => chain
    chain.select = () => chain
    chain.eq = () => chain
    chain.maybeSingle = async () => ({
      data: h.lookupCalls++ === 0 ? h.lookupRow : h.lookupRowSecond,
      error: h.lookupError,
    })
    chain.single = async () => {
      if (h.insertError) return { data: null, error: h.insertError }
      const p = h.insertedPayload ?? {}
      return {
        data: {
          id: 'pay-1',
          teacher_id: 't1',
          invoice_id: 'inv1',
          amount: (p.amount as number) ?? 0,
          method: 'cash',
          paid_on: (p.paid_on as string) ?? '2026-11-27',
          receipt_no: '2026-0001',
          reverses_payment_id: (p.reverses_payment_id as string | null) ?? null,
          voided: false,
          created_at: '2026-11-27T00:00:00Z',
          idempotency_key: (p.idempotency_key as string | null) ?? null,
        },
        error: null,
      }
    }
    return chain
  }
  return {
    db: () => ({
      from: (table: string) => (table === 'invoice_balances' ? balancesChain() : paymentsChain()),
      rpc: async (name: string, args: unknown) => {
        h.rpcCalls++
        h.rpcName = name
        h.rpcArgs = args
        return { data: h.rpcError ? null : '2026-0001', error: h.rpcError }
      },
    }),
    supabase: {},
  }
})

vi.mock('../activity/api', () => ({ logActivity: async () => {} }))
vi.mock('../home/api', () => ({ todayStr: () => '2026-11-27' }))

async function catchErr(p: Promise<unknown>): Promise<unknown> {
  try {
    await p
  } catch (e) {
    return e
  }
  throw new Error('expected the promise to reject')
}

const INPUT = { amount: 500, method: 'cash' as const, paid_on: '2026-11-27' }

beforeEach(() => {
  h.balance = null
  h.balanceError = null
  h.rpcCalls = 0
  h.rpcName = null
  h.rpcArgs = null
  h.rpcError = null
  h.insertCalls = 0
  h.insertedPayload = null
  h.lookupRow = null
  h.lookupRowSecond = null
  h.lookupCalls = 0
  h.lookupError = null
  h.insertError = null
})

describe('createPayment — حارس الدفع الزائد (3A-910)', () => {
  it('مبلغ أكبر من الرصيد يُرفض بالرسالة الودّية — بلا حجز رقم وبلا إدراج', async () => {
    h.balance = 400
    const err = await catchErr(createPayment('t1', 'inv1', INPUT))
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentExceedsBalance', { balance: 400 }))
    expect(h.rpcCalls).toBe(0)
    expect(h.insertCalls).toBe(0)
  })

  it('مبلغ يساوي الرصيد تماماً يمرّ ويُدرج', async () => {
    h.balance = 400
    const payment = await createPayment('t1', 'inv1', { ...INPUT, amount: 400 })
    expect(payment.receipt_no).toBe('2026-0001')
    expect(payment.amount).toBe(400)
    expect(h.insertCalls).toBe(1)
  })

  it('دفع جزئي أصغر من الرصيد يمرّ ويُدرج', async () => {
    h.balance = 400
    const payment = await createPayment('t1', 'inv1', { ...INPUT, amount: 150 })
    expect(payment.amount).toBe(150)
    expect(h.insertCalls).toBe(1)
  })

  it('فاتورة مسددة (رصيد صفر) ترفض أي دفعة جديدة', async () => {
    h.balance = 0
    const err = await catchErr(createPayment('t1', 'inv1', { ...INPUT, amount: 50 }))
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentExceedsBalance', { balance: 0 }))
    expect(h.insertCalls).toBe(0)
  })

  it('غياب صف الرصيد (فاتورة لا تخص المدرس) = رفض مغلق الاتجاه', async () => {
    h.balance = null
    const err = await catchErr(createPayment('t1', 'inv1', { ...INPUT, amount: 50 }))
    expect(err).toBeInstanceOf(Error)
    expect(h.insertCalls).toBe(0)
  })

  it('مبلغ صفر أو سالب ما زال يُرفض بالرسالة الأصلية قبل قراءة الرصيد', async () => {
    h.balance = 400
    const err = await catchErr(createPayment('t1', 'inv1', { ...INPUT, amount: 0 }))
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentAmount'))
    expect(h.rpcCalls).toBe(0)
    expect(h.insertCalls).toBe(0)
  })

  it('خطأ قراءة الرصيد يمرّ كما هو (مصير صريح — لا ابتلاع)', async () => {
    const dbErr = { message: 'boom', code: 'XX000' }
    h.balanceError = dbErr
    const err = await catchErr(createPayment('t1', 'inv1', { ...INPUT, amount: 50 }))
    expect(err).toBe(dbErr)
    expect(h.insertCalls).toBe(0)
  })
})

/**
 * مفتاح عدم التكرار (MR-D12 — دفعة زين ٥): ٣ ضغطات سريعة أنشأت ٣ دفعات
 * بجنيه. العقد: إعادة الإرسال بنفس المفتاح تعيد الدفعة القائمة بلا حجز
 * رقم وبلا إدراج، وسباق إدراجين متزامنين ينتهي بدفعة واحدة، وصف مُعكَس
 * لا يُعاد بمفتاحه القديم.
 */
describe('createPayment — مفتاح عدم التكرار (MR-D12)', () => {
  const KEY = 'a'.repeat(32)
  const existingRow = {
    id: 'pay-1',
    teacher_id: 't1',
    invoice_id: 'inv1',
    amount: 500,
    method: 'cash',
    paid_on: '2026-11-27',
    receipt_no: '2026-0001',
    reverses_payment_id: null,
    voided: false,
    created_at: '2026-11-27T00:00:00Z',
    idempotency_key: KEY,
  }

  it('إعادة الإرسال بنفس المفتاح تعيد الدفعة القائمة — بلا حجز رقم وبلا إدراج ثانٍ', async () => {
    h.balance = 1000
    h.lookupRowSecond = existingRow
    const first = await createPayment('t1', 'inv1', { ...INPUT, idempotencyKey: KEY })
    expect(first.receipt_no).toBe('2026-0001')
    expect(h.rpcCalls).toBe(1)
    expect(h.insertCalls).toBe(1)
    const replay = await createPayment('t1', 'inv1', { ...INPUT, idempotencyKey: KEY })
    expect(replay.id).toBe('pay-1')
    expect(replay.receipt_no).toBe('2026-0001')
    expect(h.rpcCalls).toBe(1)
    expect(h.insertCalls).toBe(1)
  })

  it('سباق إدراجين: رفض 23505 على الثاني يُعيد الدفعة الفائزة بدل خطأ خام', async () => {
    h.balance = 1000
    h.insertError = { code: '23505', message: 'duplicate key value violates unique constraint' }
    h.lookupRowSecond = existingRow
    const payment = await createPayment('t1', 'inv1', { ...INPUT, idempotencyKey: KEY })
    expect(payment.id).toBe('pay-1')
    expect(payment.receipt_no).toBe('2026-0001')
  })

  it('صف مُعكَس بنفس المفتاح لا يُعاد — الإدراج الجديد يأخذ مفتاحاً جديداً', async () => {
    h.balance = 1000
    h.lookupRow = { ...existingRow, voided: true }
    h.lookupRowSecond = { ...existingRow, voided: true }
    await createPayment('t1', 'inv1', { ...INPUT, idempotencyKey: KEY })
    expect(h.insertCalls).toBe(1)
    const sentKey = h.insertedPayload?.idempotency_key as string | null
    expect(sentKey).not.toBeNull()
    expect(sentKey).not.toBe(KEY)
    expect(sentKey?.length).toBe(32)
  })

  it('بلا مفتاح: السلوك القديم حرفياً — إدراج بمفتاح null', async () => {
    h.balance = 1000
    const payment = await createPayment('t1', 'inv1', INPUT)
    expect(payment.receipt_no).toBe('2026-0001')
    expect(h.insertCalls).toBe(1)
    expect(h.insertedPayload?.idempotency_key).toBeNull()
    expect(h.lookupCalls).toBe(0)
  })
})

/**
 * تاريخ الدفعة (MR-D13 — دفعة زين ٥): تاريخ 31/12/2099 كان يُقبل.
 * العقد: أي تاريخ بعد اليوم يُرفض برسالة عربية قبل قراءة الرصيد
 * (بلا حجز رقم وبلا إدراج)؛ تاريخ اليوم نفسه يمرّ.
 */
describe('createPayment — تاريخ الدفعة (MR-D13)', () => {
  it('تاريخ بعيد في المستقبل (2099) يُرفض بالرسالة العربية — بلا حجز رقم وبلا إدراج', async () => {
    h.balance = 1000
    const err = await catchErr(
      createPayment('t1', 'inv1', { ...INPUT, amount: 100, paid_on: '2099-12-31' }),
    )
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentDateFuture'))
    expect(h.rpcCalls).toBe(0)
    expect(h.insertCalls).toBe(0)
  })

  it('تاريخ الغد يُرفض أيضاً — الحدّ هو تاريخ اليوم نفسه', async () => {
    h.balance = 1000
    const err = await catchErr(
      createPayment('t1', 'inv1', { ...INPUT, amount: 100, paid_on: '2026-11-28' }),
    )
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentDateFuture'))
    expect(h.insertCalls).toBe(0)
  })

  it('تاريخ فارغ يُرفض بنفس الرسالة — لا إدراج بتاريخ افتراضي صامت', async () => {
    h.balance = 1000
    const err = await catchErr(
      createPayment('t1', 'inv1', { ...INPUT, amount: 100, paid_on: '' }),
    )
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentDateFuture'))
    expect(h.insertCalls).toBe(0)
  })
})

/** تحقق مدخلات الدفعة — القاعدة الواحدة للشيت وcreatePayment (MR-D13/D14). */
describe('paymentInputError — تحقق مدخلات الدفعة', () => {
  const TODAY = '2026-11-27'
  it('مبلغ صفر يرجع رسالة المبلغ — قبل فحص التاريخ', () => {
    expect(paymentInputError(0, '2099-12-31', TODAY)).toBe(t('invoices.apiErrorPaymentAmount'))
  })
  it('مبلغ سالب يرجع رسالة المبلغ', () => {
    expect(paymentInputError(-50, TODAY, TODAY)).toBe(t('invoices.apiErrorPaymentAmount'))
  })
  it('تاريخ مستقبلي يرجع رسالة التاريخ', () => {
    expect(paymentInputError(100, '2099-12-31', TODAY)).toBe(t('invoices.apiErrorPaymentDateFuture'))
  })
  it('مدخلات سليمة ترجع null', () => {
    expect(paymentInputError(100, TODAY, TODAY)).toBeNull()
    expect(paymentInputError(100, '2026-11-01', TODAY)).toBeNull()
  })
  it('مبلغ أصغر من قرش يرجع رسالة الحد الأدنى — MR-D75', () => {
    expect(paymentInputError(0.001, TODAY, TODAY)).toBe(t('invoices.apiErrorPaymentAmountTooSmall'))
    expect(paymentInputError(0.004, TODAY, TODAY)).toBe(t('invoices.apiErrorPaymentAmountTooSmall'))
  })
  it('قرش واحد بالضبط (0.01) مقبول — أصغر مبلغ قابل للحفظ', () => {
    expect(paymentInputError(0.01, TODAY, TODAY)).toBeNull()
  })
})

describe('createPayment — الحد الأدنى للمبلغ (MR-D75)', () => {
  it('مبلغ 0.001 يُرفض من تحقق العميل قبل حجز الرقم والإدراج', async () => {
    h.balance = 450
    const err = await catchErr(createPayment('t1', 'inv1', { ...INPUT, amount: 0.001 }))
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentAmountTooSmall'))
    expect(h.rpcCalls).toBe(0)
    expect(h.insertCalls).toBe(0)
  })

  it('رفض إدراج خادمي 23514 (قيد amount <> 0) يُترجم لرسالة الحد الأدنى لا العامة', async () => {
    h.balance = 450
    h.insertError = {
      code: '23514',
      message: 'new row for relation "payments" violates check constraint "payments_amount_check"',
    }
    const err = await catchErr(createPayment('t1', 'inv1', { ...INPUT, amount: 100 }))
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toBe(t('invoices.apiErrorPaymentAmountTooSmall'))
    expect(h.insertCalls).toBe(1)
  })
})

/**
 * تاريخ العكس (MR-D18 — دفعة زين ٥): عكس دفعة بتاريخ مستقبلي كان
 * يُسجَّل بتاريخ اليوم فيجعل «المحصّل النهاردة» سالباً. العقد: العكس
 * يحمل تاريخ الدفعة الأصلية (للحجز والإدراج معاً) ويبقى مبلغه سالباً.
 */
describe('voidPayment — تاريخ العكس يحمل تاريخ الأصلية (MR-D18)', () => {
  const ORIGINAL: PaymentRow = {
    id: 'pay-9',
    teacher_id: 't1',
    invoice_id: 'inv1',
    amount: 250,
    method: 'cash',
    paid_on: '2026-11-20',
    receipt_no: '2026-0007',
    reverses_payment_id: null,
    voided: false,
    created_at: '2026-11-20T00:00:00Z',
    idempotency_key: null,
  }

  it('العكس يُدرج بتاريخ الأصلية ويحجز رقم الإيصال بسنة الأصلية', async () => {
    const reversal = await voidPayment('t1', ORIGINAL)
    expect((h.rpcArgs as { p_date?: string } | null)?.p_date).toBe('2026-11-20')
    expect(h.insertedPayload?.paid_on).toBe('2026-11-20')
    expect(h.insertedPayload?.amount).toBe(-250)
    expect(h.insertedPayload?.reverses_payment_id).toBe('pay-9')
    expect(reversal.amount).toBe(-250)
    expect(reversal.paid_on).toBe('2026-11-20')
  })

  it('عكس دفعة بتاريخ مستقبلي يحمل التاريخ المستقبلي نفسه — لا تاريخ اليوم', async () => {
    const future = { ...ORIGINAL, paid_on: '2099-12-31' }
    const reversal = await voidPayment('t1', future)
    expect(h.insertedPayload?.paid_on).toBe('2099-12-31')
    expect(reversal.paid_on).toBe('2099-12-31')
  })
})

describe('voidInvoice — إلغاء فاتورة صادرة (MR-D29 — مهاجرة 0086)', () => {
  it('ينادي void_invoice بالفاتورة والسبب، وينجح بلا إدراج دفعات', async () => {
    await voidInvoice('t1', 'inv1', 'أُصدرت بالخطأ')
    expect(h.rpcCalls).toBe(1)
    expect(h.rpcName).toBe('void_invoice')
    expect(h.rpcArgs).toEqual({ p_invoice_id: 'inv1', p_reason: 'أُصدرت بالخطأ' })
    expect(h.insertCalls).toBe(0)
  })

  it('فاتورة عليها دفعات تُرفض بالرسالة المحددة (اعكس الدفعات أولاً)', async () => {
    h.rpcError = { message: 'invoice_has_payments' }
    const err = await catchErr(voidInvoice('t1', 'inv1', 'سبب'))
    expect((err as Error).message).toBe(t('invoices.apiVoidHasPayments'))
  })

  it('فاتورة ملغاة أصلاً تُرفض برسالتها', async () => {
    h.rpcError = { message: 'invoice_already_voided' }
    const err = await catchErr(voidInvoice('t1', 'inv1', 'سبب'))
    expect((err as Error).message).toBe(t('invoices.apiVoidAlreadyVoided'))
  })

  it('سبب فارغ يُرفض برسالة إلزامية السبب', async () => {
    h.rpcError = { message: 'void_reason_required' }
    const err = await catchErr(voidInvoice('t1', 'inv1', '   '))
    expect((err as Error).message).toBe(t('invoices.apiVoidReasonRequired'))
  })

  it('فاتورة غائبة تُرفض برسالة عدم الوجود', async () => {
    h.rpcError = { message: 'invoice_not_found' }
    const err = await catchErr(voidInvoice('t1', 'inv1', 'سبب'))
    expect((err as Error).message).toBe(t('invoices.apiVoidInvoiceNotFound'))
  })

  it('رفض غير معروف (منها غياب الدالة قبل 0086) = رسالة ودودة لا نص خام', async () => {
    h.rpcError = { message: 'PGRST202: Could not find the function public.void_invoice' }
    const err = await catchErr(voidInvoice('t1', 'inv1', 'سبب'))
    expect((err as Error).message).toBe(t('invoices.detailVoidInvoiceErrorToast'))
  })
})
