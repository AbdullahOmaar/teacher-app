// ===========================================================================
// الفواتير — الدفعات: إنشاء دفعة برقم إيصال ذرّي وعكسها بدفعة سالبة.
// (فُصل من api.ts — برنامج الكود النظيف 2026-11-27، نمط COD-2)
// ===========================================================================

import { db } from '../../lib/supabase'
import { t } from '../../i18n'
import { friendlyDbError } from '../../lib/supabaseErrors'
import type { PaymentMethod, PaymentRow } from '../../types/database'
import { todayStr } from '../home/api'
import { logActivity } from '../activity/api'
import { PAYMENT_METHOD_LABELS } from './apiHelpers'
import { PAY_COLS } from './apiShared'

// ---------------------------------------------------------------------------
// الدفعات والإيصالات — دفتر مستقل: لا حذف ولا تعديل للمبلغ أبداً،
// والتصحيح بدفعة عكسية سالبة فقط (المرجع §5.3).
// رقم الإيصال يأتي حصراً من دالة المخطط الذرّية public.next_receipt_no
// (عدّاد receipt_counters لكل مدرس وسنة، صيغة YYYY-NNNN) — لا ترقيم يدوي.
// إن فشل إدراج الدفعة بعد حجز الرقم يبقى الرقم محروقاً (فجوة مقبولة في
// التسلسل مقابل ضمان عدم التكرار أبداً).
// ---------------------------------------------------------------------------

export async function createPayment(
  teacherId: string,
  invoiceId: string,
  input: { amount: number; method: PaymentMethod; paid_on: string; idempotencyKey?: string },
): Promise<PaymentRow> {
  // مفتاح عدم التكرار (MR-D12): إعادة الإرسال بنفس المفتاح تعيد الدفعة
  // القائمة نفسها — بلا حجز رقم إيصال جديد وبلا إدراج مكرر. صف مُعكَس
  // (voided) بنفس المفتاح لا يُعاد: محاولته كانت تعويضاً أُلغي، فتولّد
  // محاولة جديدة بمفتاح جديد (مسار اعتماد الإثبات بعد فشل الشبكة).
  let effectiveKey = input.idempotencyKey ?? null
  if (effectiveKey) {
    const existing = await findPaymentByIdempotencyKey(teacherId, effectiveKey)
    if (existing) {
      if (!existing.voided) return existing
      effectiveKey = newIdempotencyKey()
    }
  }
  const inputError = paymentInputError(input.amount, input.paid_on, todayStr())
  if (inputError) throw new Error(inputError)
  // حارس الدفع الزائد (3A-910): المبلغ لا يتجاوز الرصيد الحي للفاتورة من
  // view ‏invoice_balances — يُفحص قبل حجز رقم الإيصال حتى لا يحترق رقم
  // على رفض تحقق. المقارنة بالقرش (تقريب لرقمين عشريين) تفادياً لضوضاء
  // الفاصلة العائمة عند المساواة التامة. غياب صف الـview (فاتورة لا تخص
  // هذا المدرس) = رصيد صفر = رفض مغلق الاتجاه.
  // حدّ موثّق: هذا فحص من جهة العميل — دفعتان متزامنتان على نفس الفاتورة
  // قد تقرآن نفس الرصيد وتتجاوزانه معاً؛ الضمان الصلب يحتاج قيداً
  // خادمياً (مهاجرة) وهو متابعة موثقة منفصلة، لا جزء من هذا الإصلاح.
  const { data: balRow, error: balErr } = await db()
    .from('invoice_balances')
    .select('balance')
    .eq('teacher_id', teacherId)
    .eq('invoice_id', invoiceId)
    .maybeSingle()
  if (balErr) throw balErr
  const balance = balRow ? Number(balRow.balance) || 0 : 0
  if (Math.round(input.amount * 100) > Math.round(balance * 100)) {
    throw new Error(t('invoices.apiErrorPaymentExceedsBalance', { balance }))
  }
  const { data: receiptNo, error: rpcErr } = await db().rpc('next_receipt_no', {
    p_teacher_id: teacherId,
    p_date: input.paid_on,
  })
  if (rpcErr) throw rpcErr

  const { data, error } = await db()
    .from('payments')
    .insert({
      teacher_id: teacherId,
      invoice_id: invoiceId,
      amount: input.amount,
      method: input.method,
      paid_on: input.paid_on,
      receipt_no: receiptNo as string,
      idempotency_key: effectiveKey,
    })
    .select(PAY_COLS)
    .single()
  if (error) {
    // سباق إدراجين متزامنين بنفس المفتاح: القيد الفريد (0080) رفض
    // الثاني — أعد قراءة الدفعة الفائزة وأعدها بدل خطأ خام (MR-D12).
    if (effectiveKey && (error as { code?: string }).code === '23505') {
      const raced = await findPaymentByIdempotencyKey(teacherId, effectiveKey)
      if (raced && !raced.voided) return raced
    }
    // مبلغ يُقرَّب لصفر عند الحفظ برقمين عشريين (MR-D75): قيد القاعدة
    // (amount <> 0) يرفضه بـ23514 — رسالة الحد الأدنى الصريحة بدل
    // الرسالة العامة، لأي مسار وصل للإدراج متجاوزاً تحقق العميل.
    if ((error as { code?: string }).code === '23514') {
      throw new Error(t('invoices.apiErrorPaymentAmountTooSmall'))
    }
    throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
  const row = data
  const payment = { ...row, amount: Number(row.amount) || 0 }
  // سجل النشاط: إنشاء دفعة (يشمل الدفعة التي ينشئها اعتماد إثبات دفع —
  // حدث الاعتماد نفسه يُسجَّل منفصلاً من وحدة الإثباتات)
  void logActivity(teacherId, {
    event_type: 'payment_created',
    entity_type: 'payment',
    entity_id: payment.id,
    entity_label: t('invoices.apiReceiptLabel', { receiptNo: payment.receipt_no }),
    details: {
      amount: payment.amount,
      method: payment.method,
      method_label: PAYMENT_METHOD_LABELS[payment.method] ?? payment.method,
      paid_on: payment.paid_on,
      receipt_no: payment.receipt_no,
      invoice_id: invoiceId,
    },
  })
  return payment
}

/**
 * عكس دفعة (المرجع §5.3): الأصلية تبقى وتُعلَّم voided، وتُنشأ دفعة سالبة
 * بنفس المبلغ والطريقة وبتاريخ الأصلية نفسها، مرتبطة بـ reverses_payment_id.
 * تاريخ الأصلية لا تاريخ اليوم (MR-D18): العكس يلغي الأصلية في الفترة
 * نفسها التي احتُسبت فيها، فـ«المحصّل النهاردة» لا يصبح سالباً عند عكس
 * دفعة بتاريخ مستقبلي — وتريجر 0080 يُعفي صفوف العكس من حدّ التاريخ
 * لهذا السبب نفسه.
 * انحراف موثّق عن المرجع: رقم إيصال العكس في المرجع كان نص «عكس {الأصلي}»،
 * أما هنا فيأخذ رقماً تسلسلياً جديداً من next_receipt_no التزاماً بقاعدة
 * «لا ترقيم يدوي» وبقيد فرادة (teacher_id, receipt_no) في المخطط،
 * والربط بالأصلية محفوظ في reverses_payment_id. سنة الإيصال من تاريخ
 * الأصلية (p_date) فيبقى العكس في سنة الأصلية.
 */
export async function voidPayment(teacherId: string, payment: PaymentRow): Promise<PaymentRow> {
  const reversalDate = payment.paid_on
  const { data: receiptNo, error: rpcErr } = await db().rpc('next_receipt_no', {
    p_teacher_id: teacherId,
    p_date: reversalDate,
  })
  if (rpcErr) throw rpcErr

  const { data, error } = await db()
    .from('payments')
    .insert({
      teacher_id: teacherId,
      invoice_id: payment.invoice_id,
      amount: -payment.amount,
      method: payment.method,
      paid_on: reversalDate,
      receipt_no: receiptNo as string,
      reverses_payment_id: payment.id,
    })
    .select(PAY_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))

  const { error: markErr } = await db()
    .from('payments')
    .update({ voided: true })
    .eq('teacher_id', teacherId)
    .eq('id', payment.id)
  if (markErr) throw markErr

  const row = data
  const reversal = { ...row, amount: Number(row.amount) || 0 }
  // سجل النشاط: عكس الدفعة هو «حذف/إبطال» الدفعات في هذا النظام (لا حذف
  // فعلي للدفتر أبداً) — يُسجَّل باسم الأصلية المعكوسة ومبلغها الأصلي.
  void logActivity(teacherId, {
    event_type: 'payment_voided',
    entity_type: 'payment',
    entity_id: payment.id,
    entity_label: t('invoices.apiReceiptLabel', { receiptNo: payment.receipt_no }),
    details: {
      amount: payment.amount,
      method: payment.method,
      method_label: PAYMENT_METHOD_LABELS[payment.method] ?? payment.method,
      paid_on: reversal.paid_on,
      receipt_no: payment.receipt_no,
      reversal_receipt_no: reversal.receipt_no,
      invoice_id: payment.invoice_id,
    },
  })
  return reversal
}

// ---------------------------------------------------------------------------
// تحقق مدخلات الدفعة — قاعدة واحدة للشيت وcreatePayment معاً (MR-D13/D14):
// المبلغ موجب وفوق الحد الأدنى القابل للحفظ (MR-D75)، والتاريخ موجود
// وليس في المستقبل (مقارنة سلاسل YYYY-MM-DD صالحة لأن الصيغة معجمية).
// يُرجع رسالة عربية جاهزة للعرض أو null.
// ---------------------------------------------------------------------------
export function paymentInputError(amount: number, paidOn: string, today: string): string | null {
  if (!(amount > 0)) return t('invoices.apiErrorPaymentAmount')
  // الحد الأدنى الفعلي (MR-D75): المبلغ يُحفظ برقمين عشريين
  // (numeric(12,2)) فقيمة أصغر من قرش تُقرَّب لصفر ويرفضها قيد القاعدة
  // (amount <> 0) بخطأ 400 — تُرفض هنا برسالة الحد الأدنى الصريحة بدل
  // أن تصل للخادم وترجع بالرسالة العامة. المقارنة بالقرش — نفس اصطلاح
  // حارس الدفع الزائد في createPayment.
  if (Math.round(amount * 100) < 1) return t('invoices.apiErrorPaymentAmountTooSmall')
  if (!paidOn || paidOn > today) return t('invoices.apiErrorPaymentDateFuture')
  return null
}

/** مفتاح عدم تكرار جديد لكل محاولة تسجيل (16 بايت عشوائية آمنة). */
export function newIdempotencyKey(): string {
  const bytes = new Uint8Array(16)
  crypto.getRandomValues(bytes)
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('')
}

async function findPaymentByIdempotencyKey(
  teacherId: string,
  key: string,
): Promise<PaymentRow | null> {
  const { data, error } = await db()
    .from('payments')
    .select(PAY_COLS)
    .eq('teacher_id', teacherId)
    .eq('idempotency_key', key)
    .maybeSingle()
  if (error) throw error
  if (!data) return null
  return { ...data, amount: Number(data.amount) || 0 }
}

/**
 * إلغاء فاتورة صادرة (MR-D29 — مهاجرة 0086): لا حذف ولا تعديل — الفاتورة
 * تبقى في الدفتر بحالة 'voided' ورصيد صفر، والسبب إلزامي ومسجَّل.
 * الخادم يرفض: فاتورة غائبة، فاتورة ملغاة أصلاً، فاتورة عليها دفعات
 * (المدفوع > 0 — اعكس الدفعات أولاً)، سبب فارغ. رموز الرفض الخادمية
 * تُترجم هنا لرسائل عربية محددة — لا خطأ عام أبداً.
 */
export async function voidInvoice(
  teacherId: string,
  invoiceId: string,
  reason: string,
): Promise<void> {
  const { error } = await db().rpc('void_invoice', {
    p_invoice_id: invoiceId,
    p_reason: reason,
  })
  if (error) throw mapVoidInvoiceError(error)
  void logActivity(teacherId, {
    event_type: 'invoice_voided',
    entity_type: 'invoice',
    entity_id: invoiceId,
    entity_label: null,
    details: { reason },
  })
}

function mapVoidInvoiceError(error: { message: string }): Error {
  const msg = error.message ?? ''
  if (msg.includes('invoice_has_payments')) return new Error(t('invoices.apiVoidHasPayments'))
  if (msg.includes('invoice_already_voided')) return new Error(t('invoices.apiVoidAlreadyVoided'))
  if (msg.includes('void_reason_required')) return new Error(t('invoices.apiVoidReasonRequired'))
  if (msg.includes('invoice_not_found')) return new Error(t('invoices.apiVoidInvoiceNotFound'))
  // أي رفض آخر (منها PGRST202 = الدالة غائبة لأن 0086 لم تُطبَّق بعد)
  // يظهر كرسالة عربية ودودة — لا نص خادم خام أبداً.
  return new Error(t('invoices.detailVoidInvoiceErrorToast'))
}
