import { useEffect, useMemo, useRef, useState } from 'react'
import { Sheet } from '../../components/ui/Sheet'
import { MessageCircle, Printer, ReceiptText } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { Logo } from '../../components/brand/Logo'
import { Mascot } from '../../components/mascot/Mascot'
import { useMascotVisible } from '../../components/mascot/useMascotVisible'
import { useBrandIdentity } from '../../hooks/useBrandIdentity'
import { usePrintFont } from '../../hooks/usePrintFont'
import { printFontStyle } from '../../lib/printFonts'
import { PrintBrandHeader } from '../../components/brand/PrintBrandHeader'
import { Chip, ChipRow, Field, FormError, Select, TextArea, TextInput } from '../../components/ui/form'
import { formatMoney, formatTime12 } from '../../lib/format'
import { errText } from '../../lib/supabaseErrors'
import type { AttendanceStatus, PaymentMethod, PaymentRow } from '../../types/database'
import { todayStr } from '../home/api'
import { clearPendingOp, markPendingOp } from '../../lib/pendingOp'
import { normalizeArabicNumberText } from '../../lib/digits'
import { parseMonthInput } from './monthInput'
import { isReceiptVoided } from './receiptState'
import { ATTENDANCE_STATUSES, STATUS_LABELS } from '../attendance/api'
import { useStudent } from '../students/hooks'
import {
  DEFAULT_WA_TEMPLATE,
  PAYMENT_METHODS,
  buildReceiptMessage,
  overpaidOf,
  payStateOf,
  periodLabel,
  periodYm,
  receiptWaUrl,
  newIdempotencyKey,
  paymentInputError,
  discountInputError,
  parseDiscountInput,
  type InvoiceListItem,
  type IssueResult,
} from './api'
import {
  useAddInvoiceDiscount,
  useApplyAdjustment,
  useCreatePayment,
  useInvoiceLines,
  useInvoiceMonthAttendance,
  useIssueInvoices,
  useTeacherDisplayName,
  useVoidInvoice,
  useWhatsappTemplate,
} from './hooks'
import { t } from '../../i18n'

// ---------------------------------------------------------------------------
// إصدار فواتير شهر — المرجع §4 مودال issueModal + §5.1:
// شهر مختار + خصم عام اختياري وسببه، والتوليد idempotent (إعادة الإصدار
// لنفس الشهر لا تنشئ أي فاتورة مكررة — قيد المخطط الفريد + فحص العميل).
// ---------------------------------------------------------------------------

export function IssueInvoicesSheet({
  teacherId,
  onClose,
  studentId,
  studentName,
}: {
  teacherId: string
  onClose: () => void
  studentId?: string
  studentName?: string
}) {
  const [month, setMonth] = useState(() => todayStr().slice(0, 7))
  const [discount, setDiscount] = useState('')
  const [note, setNote] = useState('')
  const [formError, setFormError] = useState<string | null>(null)
  const [result, setResult] = useState<IssueResult | null>(null)
  const issue = useIssueInvoices(teacherId)
  // (QA-3) إصدار فواتير الشهر وسط الإرسال: نفس حارس شيت الدفعة —
  // إعادة التحميل كانت بتلغي الطلب بلا أي تحذير.
  useEffect(() => {
    if (!issue.isPending) return
    const guard = (e: BeforeUnloadEvent) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', guard)
    return () => window.removeEventListener('beforeunload', guard)
  }, [issue.isPending])
  // حارس الإرسال المزدوج (MR-D33 — نفس نمط PaySheet في MR-D12):
  // نقرة ثانية سريعة (أو Enter مزدوج) قبل إعادة رسم الزر معطّلاً كانت
  // ترسل generateInvoices مرتين؛ الثانية تجد الفاتورة صادرة وتعدّها
  // «اتتخطى»، فتظهر نتيجة الثانية فوق نتيجة الأولى ويبدو أن النقرة
  // نفسها لم تنشئ شيئاً.
  const submittingRef = useRef(false)

  const monthLabel = month
    ? periodLabel(`${month}-01`)
    : ''

  return (
    <Sheet
      open
      title={studentId ? t('invoices.sheetIssueTitleStudent', { month: monthLabel, name: studentName ?? t('invoices.sheetStudentFallback') }) : t('invoices.sheetIssueTitle', { month: monthLabel })}
      onClose={onClose}
      footer={
        result ? undefined : (
          <>
            <Button full type="submit" form="issue-form" disabled={issue.isPending || !month}>
              {issue.isPending ? t('invoices.sheetIssuing') : t('invoices.sheetIssueTitle', { month: monthLabel })}
            </Button>
            <Button full variant="ghost" type="button" onClick={onClose} className="mt-2">
              {t('invoices.cancel')}
            </Button>
          </>
        )
      }
    >
      {result ? (
        <div>
          <div className="text-center py-4">
            <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
              <ReceiptText size={28} />
            </div>
            <div className="font-extrabold text-[16px]">
              {result.created > 0
                ? t('invoices.sheetIssueCreated', { count: result.created, month: monthLabel })
                : studentId
                  ? t('invoices.sheetIssueNoneCreatedStudent', {
                      name: studentName ?? t('invoices.sheetStudentFallback'),
                      month: monthLabel,
                    })
                  : t('invoices.sheetIssueNoneCreated')}
            </div>
            <p className="text-muted text-[13.5px] mt-1 mb-0">
              {result.skipped > 0
                ? t('invoices.sheetIssueSkipped', { count: result.skipped })
                : ''}
              {t('invoices.sheetIssueSafeNote')}
            </p>
          </div>
          <Button full onClick={onClose}>
            {t('invoices.sheetOk')}
          </Button>
        </div>
      ) : (
        <form noValidate
          id="issue-form"
          onSubmit={(e) => {
            e.preventDefault()
            if (submittingRef.current || issue.isPending) return
            // حارس الخصم قبل الإرسال (MR-D43): قيمة سالبة تُرفض هنا
            // برسالة صريحة في مكانها — كانت Math.max تبتلعها بصمت
            // فتختفي بلا أي أثر (Zain P6-2). تجاوز الخصم لقيمة فاتورة
            // ما يرفضه generateInvoices نفسه قبل أي كتابة ويظهر هنا
            // كخطأ إصدار بنفس الرسالة.
            // قراءة الخصم عبر parseDiscountInput (MR-D110): نص غير
            // رقمي خطأ صريح هنا — كان parseFloat يبتلعه إلى صفر
            // فتخرج الفاتورة كاملة بصمت.
            // حارس الشهر (D142): المتصفح لوحده كان بيتحقق، وform noValidate
            // معناه أي قيمة زي 2026-13 بتوصل للإصدار كشهر غير موجود.
            const parsedMonth = parseMonthInput(month)
            if ('error' in parsedMonth) {
              setFormError(t('invoices.sheetMonthInvalid'))
              return
            }
            const parsed = parseDiscountInput(discount)
            if ('error' in parsed) {
              setFormError(parsed.error)
              return
            }
            const parsedDiscount = parsed.value
            const discountError = discountInputError(parsedDiscount)
            if (discountError) {
              setFormError(discountError)
              return
            }
            setFormError(null)
            submittingRef.current = true
            markPendingOp('issueInvoices')
            issue.mutate(
              {
                periodMonth: `${parsedMonth.ym}-01`,
                discount: parsedDiscount,
                discountNote: note.trim() ? note.trim() : null,
                studentId,
              },
              {
                onSuccess: (r) => {
                  clearPendingOp()
                  setResult(r)
                },
                onSettled: () => {
                  submittingRef.current = false
                },
              },
            )
          }}
        >
          <Field label={t('invoices.sheetMonthLabel')}>
            <TextInput
              type="month"
              required
              value={month}
              onChange={(e) => setMonth(e.target.value)}
            />
          </Field>
          <Field label={t('invoices.sheetDiscountLabel')}>
            <TextInput type="text"
              
              min="0"
              step="0.01"
              inputMode="decimal"
              placeholder="0"
              value={discount}
              onChange={(e) => {
                setDiscount(e.target.value)
                setFormError(null)
              }}
            />
          </Field>
          <Field label={t('invoices.sheetDiscountReasonLabel')}>
            <TextInput
              placeholder={t('invoices.sheetDiscountPlaceholder')}
              value={note}
              onChange={(e) => setNote(e.target.value)}
            />
          </Field>
          <p className="text-muted text-[13.5px] mt-0">
            {studentId
              ? t('invoices.sheetIssueHintStudent')
              : t('invoices.sheetIssueHintAll')}{' '}
            {t('invoices.sheetIssueHintAttended')}
          </p>
          {formError && <FormError message={formError} />}
          {issue.isError && <FormError message={errText(issue.error)} />}
        </form>
      )}
    </Sheet>
  )
}

// ---------------------------------------------------------------------------
// إلغاء فاتورة صادرة — المرجع §5.1 + مهاجرة 0086 (MR-D29): لا حذف ولا
// تعديل — الفاتورة تبقى في الدفتر بحالة 'voided' ورصيد صفر، والسبب
// إلزامي ومسجَّل في سجل النشاط. فاتورة عليها دفعات يرفضها الخادم
// برسالة عربية محددة (اعكس الدفعات أولاً).
// ---------------------------------------------------------------------------

export function VoidInvoiceSheet({
  teacherId,
  invoice,
  onClose,
  onDone,
}: {
  teacherId: string
  invoice: InvoiceListItem
  onClose: () => void
  onDone: (msg: string) => void
}) {
  const [reason, setReason] = useState('')
  const voidInv = useVoidInvoice(teacherId)

  return (
    <Sheet
      open
      title={t('invoices.detailVoidInvoiceSheetTitle')}
      onClose={onClose}
      footer={
        <>
          <Button
            full
            type="submit"
            form="void-invoice-form"
            disabled={voidInv.isPending || !reason.trim()}
          >
            {voidInv.isPending ? t('invoices.detailVoidInvoiceVoiding') : t('invoices.detailVoidInvoiceConfirm')}
          </Button>
          <Button full variant="ghost" type="button" onClick={onClose} className="mt-2">
            {t('invoices.cancel')}
          </Button>
        </>
      }
    >
      <p className="text-muted text-[13.5px] mt-0">{t('invoices.detailVoidInvoiceSheetHint')}</p>
      <form
        noValidate
        id="void-invoice-form"
        onSubmit={(e) => {
          e.preventDefault()
          if (!reason.trim()) return
          voidInv.mutate(
            { invoiceId: invoice.invoice_id, reason: reason.trim() },
            { onSuccess: () => onDone(t('invoices.detailVoidInvoiceSuccessToast')) },
          )
        }}
      >
        <Field label={t('invoices.detailVoidInvoiceReasonLabel')}>
          <TextArea
            placeholder={t('invoices.detailVoidInvoiceReasonPlaceholder')}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
          />
        </Field>
        {voidInv.isError && <FormError message={errText(voidInv.error)} />}
      </form>
    </Sheet>
  )
}

// ---------------------------------------------------------------------------
// تسجيل دفعة — المرجع §4 مودال pay: عرض المتبقي + سداد سريع (كامل/النصف)
// + مبلغ وتاريخ وطريقة دفع. الرقم التسلسلي للإيصال من دالة المخطط.
// ---------------------------------------------------------------------------

export function PaySheet({
  teacherId,
  invoice,
  onClose,
  onPaid,
}: {
  teacherId: string
  invoice: InvoiceListItem
  onClose: () => void
  onPaid: (payment: PaymentRow) => void
}) {
  const balance = Math.max(0, invoice.balance)
  const [amount, setAmount] = useState(() => String(balance || ''))
  const [method, setMethod] = useState<PaymentMethod>('cash')
  const [paidOn, setPaidOn] = useState(() => todayStr())
  const pay = useCreatePayment(teacherId)
  // مفتاح عدم تكرار واحد لكل فتح الشيت (MR-D12): إعادة الإرسال بعد
  // انقطاع الشبكة تعيد الدفعة نفسها بدل مكرر؛ وإغلاق الشيت وإعادة فتحه
  // محاولة جديدة بمفتاح جديد.
  const [idempotencyKey] = useState(() => newIdempotencyKey())
  const [formError, setFormError] = useState<string | null>(null)
  // (QA-3) الدفعة وسط الإرسال: تحذير المتصفح قبل الخروج/إعادة التحميل —
  // إعادة التحميل كانت بتلغي الطلب وتسيب الدفعة مش مسجّلة بلا أي تحذير.
  useEffect(() => {
    if (!pay.isPending) return
    const guard = (e: BeforeUnloadEvent) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', guard)
    return () => window.removeEventListener('beforeunload', guard)
  }, [pay.isPending])
  // حارس إرسال ثانٍ (MR-D12): تعطيل الزر وحده لا يكفي — إرسال النموذج
  // بمفتاح Enter أثناء حفظ معلّق يصل لـ onSubmit قبل إعادة التصيير.
  const submittingRef = useRef(false)

  // (QA-3 #6) أرقام عربية في مبلغ الدفعة/التسوية كانت بترجع NaN ⇒ صفر ⇒
  // رسالة «المبلغ مطلوب» وهي مضللة — التطبيع قبل التحليل (نفس نمط lib/digits)
  const amt = parseFloat(normalizeArabicNumberText(amount)) || 0

  return (
    <Sheet
      open
      title={t('invoices.recordPayment')}
      onClose={onClose}
      footer={
        <>
          {/* (D135) الزر كان بيتقفل بصمت عند مبلغ صفر/فاضي — بقى يتفعّل
              والضغط بيطلّع رسالة المبلغ في مكانها (paymentInputError). */}
          <Button full type="submit" form="pay-form" disabled={pay.isPending}>
            {pay.isPending ? t('invoices.sheetPaying') : t('invoices.sheetPaySubmit')}
          </Button>
          <Button full variant="ghost" type="button" onClick={onClose} className="mt-2">
            {t('invoices.cancel')}
          </Button>
        </>
      }
    >
      <div className="bg-soft rounded-xl px-3 py-2 mb-3 text-[13.5px]">
        <div className="font-bold">{invoice.student_name}</div>
        <div className="text-muted">
          {invoice.group_name} · {periodLabel(invoice.period_month)} · {t('invoices.remaining')}{' '}
          <b className="text-text">{formatMoney(invoice.balance)}</b> {t('invoices.sheetPayOfTotal', { amount: formatMoney(invoice.total) })}
        </div>
      </div>
      <form noValidate
        id="pay-form"
        onSubmit={(e) => {
          e.preventDefault()
          // الحارس قبل أي استدعاء: إرسال معلّق، أو مبلغ صفر/سالب، أو
          // تاريخ مستقبلي — كلها برسالة عربية في مكانها (MR-D12/D13/D14).
          if (pay.isPending || submittingRef.current) return
          // (MR-D127) الزيادة على المتبقي مرفوضة والسيرفر يرفضها فعلاً —
          // الرسالة القديمة كانت توعد برصيد، والحارس هنا بنفس رسالة الخادم
          // حتى لا يشوف المدرس وعداً ثم خطأ.
          const overError =
            balance > 0 && Math.round(amt * 100) > Math.round(balance * 100)
              // (D138) النص بيضيف «ج» بنفسه — formatMoney بيضيفها كمان،
              // فكانت تطلع «200 ج ج». الفواصل تبقى، والعملة من النص وحده.
              ? t('invoices.apiErrorPaymentExceedsBalance', {
                  balance: balance.toLocaleString('en-US'),
                })
              : null
          const validationError = overError ?? paymentInputError(amt, paidOn, todayStr())
          if (validationError) {
            setFormError(validationError)
            return
          }
          setFormError(null)
          submittingRef.current = true
          markPendingOp('payment')
          pay.mutate(
            {
              invoiceId: invoice.invoice_id,
              input: { amount: amt, method, paid_on: paidOn, idempotencyKey },
            },
            {
              onSuccess: (p) => {
                clearPendingOp()
                onPaid(p)
              },
              onSettled: () => {
                submittingRef.current = false
              },
            },
          )
        }}
      >
        <div className="flex gap-2 mb-3">
          <Button
            type="button"
            variant="soft"
            className="flex-1"
            onClick={() => setAmount(String(balance))}
          >
            {t('invoices.sheetPayFull')}
          </Button>
          {balance >= 100 && (
            <Button
              type="button"
              variant="soft"
              className="flex-1"
              onClick={() => setAmount(String(balance / 2))}
            >
              {t('invoices.sheetPayHalf', { amount: formatMoney(balance / 2) })}
            </Button>
          )}
        </div>
        <Field label={t('invoices.sheetAmountLabel')}>
          <TextInput type="text"
            
            min="0"
            step="0.01"
            inputMode="decimal"
            required
            value={amount}
            // (QA-2/٥) مسح رسالة المحاولة السابقة أول ما المبلغ يتغيّر
            onChange={(e) => {
              setAmount(e.target.value)
              setFormError(null)
            }}
          />
        </Field>
        <Field label={t('invoices.sheetMethodLabel')}>
          <Select value={method} onChange={(e) => setMethod(e.target.value as PaymentMethod)}>
            {PAYMENT_METHODS.map((m) => (
              <option key={m.code} value={m.code}>
                {m.label}
              </option>
            ))}
          </Select>
        </Field>
        <Field label={t('invoices.sheetPaidOnLabel')}>
          <TextInput
            type="date"
            required
            max={todayStr()}
            value={paidOn}
            onChange={(e) => setPaidOn(e.target.value)}
          />
        </Field>
        {balance > 0 && Math.round(amt * 100) > Math.round(balance * 100) && (
          <p className="text-bad-text text-[13.5px] font-semibold">
            {t('invoices.sheetPayOverWarn', { balance: formatMoney(balance) })}
          </p>
        )}
        {formError && <FormError message={formError} />}
        {pay.isError && <FormError message={errText(pay.error)} />}
      </form>
    </Sheet>
  )
}

// ---------------------------------------------------------------------------
// الإيصال — المرجع §4 مودال receipt + §6.8: مبدّل ورق A4 / حراري 80mm،
// منطقة طباعة .print-area (CSS print في index.css)، ورسالة واتساب من قالب
// الإعدادات قابلة للتحرير والرابط يتحدث حياً.
// ---------------------------------------------------------------------------

export function ReceiptSheet({
  teacherId,
  invoice,
  payment,
  onClose,
}: {
  teacherId: string
  invoice: InvoiceListItem
  payment: PaymentRow
  onClose: () => void
}) {
  const [paper, setPaper] = useState<'a4' | 'thermal'>('a4')
  const [editedMessage, setEditedMessage] = useState<string | null>(null)
  const linesQ = useInvoiceLines(teacherId, invoice.invoice_id, true)
  const studentQ = useStudent(teacherId, invoice.student_id)
  const teacherNameQ = useTeacherDisplayName(teacherId, true)
  const templateQ = useWhatsappTemplate(teacherId, true)
  // الهوية البيضاء (Phase 3 خطوة 1): اسم السنتر وشعاره ولهجته على ترويسة
  // الإيصال إن وُجدت — الاسم التجاري يتقدم اسم المدرس، وغيابها = الشكل
  // الحالي حرفياً (شعار التطبيق + اسم المدرس).
  const { brand } = useBrandIdentity(teacherId, true)
  // خط طباعة المستندات المختار (مهمة 12 — ج16-1): الافتراضي بلا ستايل
  const { printFont } = usePrintFont(teacherId, true)
  // احتفال الدفعة (دُفّي + جملته) نقطة ظهور ماسكوت: مفتاح الإظهار يحكم
  // الشريط كله — صورةً ونصاً — كما في باقي النقاط (MASCOT-PLAN §٧)
  const mascotVisible = useMascotVisible()
  // D145: إيصال فاتورة ملغاة أو دفعة معكوسة ما يقولش «اتسجلت» ولا يعرض
  // مبلغ محصّل — الفاتورة الملغاة بتتصفّر والدفعة بتتعكس.
  const receiptVoided = isReceiptVoided(invoice, payment)

  const student = studentQ.data ?? null
  const guardian = student?.guardian_name?.trim() ? student.guardian_name : t('invoices.guardianFallback')

  // رسالة الواتساب تُبنى من قالب الإعدادات عند اكتمال البيانات، وتحرير
  // المستخدم اليدوي يتغلب عليها (كما في المرجع: النص قابل للتحرير والرابط حي)
  const builtMessage = useMemo(() => {
    if (templateQ.isPending || studentQ.isPending) return null
    return buildReceiptMessage(templateQ.data ?? DEFAULT_WA_TEMPLATE, {
      guardian,
      name: invoice.student_name,
      periodMonth: invoice.period_month,
      paid: invoice.paid,
      total: invoice.total,
      balance: invoice.balance,
    })
  }, [
    templateQ.isPending,
    templateQ.data,
    studentQ.isPending,
    guardian,
    invoice.student_name,
    invoice.period_month,
    invoice.paid,
    invoice.total,
    invoice.balance,
  ])
  const message = editedMessage ?? builtMessage

  const waUrl = useMemo(() => {
    if (!student || message == null) return null
    return receiptWaUrl(student, message)
  }, [student, message])

  const lines = linesQ.data ?? []
  const state = payStateOf(invoice)
  const overpaid = overpaidOf(invoice)

  return (
    <Sheet
      open
      // العنوان: الرقم عنصر LTR لا ينكسر ولا يُقصّ أبداً (3A-925 بند ٧)
      title={
        <>
          {t('invoices.sheetReceiptTitleWord')}{' '}
          <span dir="ltr" className="whitespace-nowrap">
            {payment.receipt_no}
          </span>
        </>
      }
      onClose={onClose}
      // شريط إجراءات مثبت أسفل النافذة (3A-925 بند ٨): الطباعة/واتساب/الإغلاق
      // ظاهرة دائماً ولا تنزلق تحت شريط التنقل السفلي مهما طال المحتوى
      footer={
        <div className="flex gap-2">
          <Button className="flex-1" onClick={() => window.print()}>
            <Printer size={20} />
            {t('invoices.sheetReceiptPrint')}
          </Button>
          {waUrl && (
            <a href={waUrl} target="_blank" rel="noreferrer" className="flex-1 no-underline">
              <Button variant="soft" className="w-full" type="button">
                <MessageCircle size={20} />
                {t('invoices.sheetReceiptSendWa')}
              </Button>
            </a>
          )}
          <Button variant="ghost" onClick={onClose}>
            {t('common.close')}
          </Button>
        </div>
      }
    >
      {/* احتفال دُفّي بنجاح تسجيل الدفعة (MASCOT-PLAN §٤/§٦ — الورقة دي
          لا تُفتح إلا من مسار نجاح الدفع مباشرة). خارج منطقة الطباعة
          (print-area) تماماً فلا يصل للإيصال الورقي أبداً. جملة النجاح
          من §٨ حرفياً (خطة الهوية P-8) — الاحتفال بصري + صوتي */}
      {mascotVisible && !receiptVoided && (
        <div className="flex flex-col items-center gap-1.5 mb-1">
          <Mascot state="celebrate" size={64} />
          <div className="font-bold text-[14.5px] text-center">{t('mascot.paymentSuccess')}</div>
        </div>
      )}
      <ChipRow>
        <Chip active={paper === 'a4'} onClick={() => setPaper('a4')}>
          {t('invoices.sheetPaperA4')}
        </Chip>
        <Chip active={paper === 'thermal'} onClick={() => setPaper('thermal')}>
          {t('invoices.sheetPaperThermal')}
        </Chip>
      </ChipRow>

      {/* منطقة المعاينة تتبع مظهر التطبيق كباقي النافذة (3A-925 بند ١٠):
          لا كتلة بيضاء داخل نافذة غامقة — والطباعة نفسها تُجبَر على ورق
          أبيض ونص داكن بقواعد @media print في index.css */}
      <div
        className={`print-area ${paper === 'thermal' ? 'paper-thermal' : ''} bg-card text-text border border-dashed border-border rounded-xl p-4 mb-3`}
        style={printFontStyle(printFont)}
      >
        <PrintBrandHeader
          brand={brand}
          fallbackTitle={teacherNameQ.data ? teacherNameQ.data : t('invoices.sheetReceiptFallbackTitle')}
          logoAlt={t('invoices.sheetCentreLogoAlt')}
          fallbackLogo={<Logo size={44} />}
          className="mb-2"
        >
          <div className="text-[12px] text-muted flex flex-wrap gap-x-1.5">
            <span>
              {t('invoices.sheetReceiptNoLabel')}{' '}
              <span dir="ltr" className="font-bold whitespace-nowrap">
                {payment.receipt_no}
              </span>
            </span>
            <span>· {payment.paid_on}</span>
          </div>
        </PrintBrandHeader>
        {receiptVoided && (
          <div className="text-[12.5px] font-extrabold text-bad-text border border-bad/40 rounded-lg px-2 py-1 mb-2 text-center">
            {t('invoices.sheetReceiptVoided')}
          </div>
        )}
        <div className="text-[13.5px] space-y-1">
          <div>
            {t('invoices.sheetReceiptStudent')} <b>{invoice.student_name}</b>
            {invoice.student_code ? (
              <>
                {' '}
                (<span dir="ltr">{invoice.student_code}</span>)
              </>
            ) : null}
          </div>
          <div>
            {t('invoices.sheetReceiptGroup')} <b>{invoice.group_name}</b>
          </div>
          <div>
            {t('invoices.sheetReceiptMonth')} <b>{periodLabel(invoice.period_month)}</b> (<span dir="ltr">{periodYm(invoice.period_month)}</span>)
          </div>
        </div>
        <table className="w-full text-[13.5px] mt-3 border-t border-border">
          <tbody>
            {lines.map((l) => (
              <tr key={l.id} className="border-b border-border">
                <td className="py-1.5">
                  {l.description}
                  {l.reason && <div className="text-[12px] text-muted">{l.reason}</div>}
                </td>
                <td
                  className={`py-1.5 text-left font-bold ${l.amount < 0 ? 'text-bad-text' : ''}`}
                  dir="ltr"
                >
                  {formatMoney(l.amount)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        <div className="text-[13.5px] mt-2 space-y-1">
          <div className="flex justify-between">
            <span>{t('invoices.sheetReceiptThisPayment')}</span>
            <b dir="ltr">{formatMoney(receiptVoided ? 0 : payment.amount)}</b>
          </div>
          <div className="flex justify-between">
            <span>{t('invoices.sheetReceiptInvoiceTotal')}</span>
            <span dir="ltr">{formatMoney(invoice.total)}</span>
          </div>
          <div className="flex justify-between">
            <span>{t('invoices.sheetReceiptTotalPaid')}</span>
            <span dir="ltr">{formatMoney(invoice.paid)}</span>
          </div>
          <div className="flex justify-between border-t border-border pt-1.5 font-extrabold">
            <span>{t('invoices.remaining')}</span>
            <span dir="ltr">
              {overpaid > 0
                ? t('invoices.overpaidBy', { amount: formatMoney(overpaid) })
                : state === 'paid'
                  ? t('invoices.paidInFull')
                  : formatMoney(invoice.balance)}
            </span>
          </div>
        </div>
        <div className="text-center text-[12px] text-muted mt-3">{t('invoices.sheetReceiptThanks')}</div>
      </div>

      <Field label={t('invoices.sheetReceiptWaLabel')}>
        <TextArea
          rows={3}
          value={message ?? ''}
          onChange={(e) => setEditedMessage(e.target.value)}
          placeholder={t('invoices.sheetReceiptWaPlaceholder')}
        />
      </Field>
    </Sheet>
  )
}

// ---------------------------------------------------------------------------
// تسوية حضور — المرجع §4 مودال adjust + §5.3 (لفواتير حسب الحضور فقط)
// ---------------------------------------------------------------------------

export function AdjustSheet({
  teacherId,
  invoice,
  onClose,
  onDone,
}: {
  teacherId: string
  invoice: InvoiceListItem
  onClose: () => void
  onDone: (msg: string) => void
}) {
  const sessionsQ = useInvoiceMonthAttendance(teacherId, invoice, true)
  const [sessionId, setSessionId] = useState('')
  const [statusChoice, setStatusChoice] = useState<AttendanceStatus | null>(null)
  const [reason, setReason] = useState('')
  const adjust = useApplyAdjustment(teacherId)

  const sessions = useMemo(() => sessionsQ.data ?? [], [sessionsQ.data])
  const selected = sessions.find((s) => s.session_id === sessionId) ?? sessions[0] ?? null
  // الحالة الجديدة تبدأ من حالة الحصة الحالية ما لم يغيّرها المستخدم
  const newStatus: AttendanceStatus = statusChoice ?? selected?.status ?? 'p'

  return (
    <Sheet
      open
      title={t('invoices.sheetAdjustTitle')}
      onClose={onClose}
      footer={
        sessions.length > 0 && !sessionsQ.isPending && !sessionsQ.isError ? (
          <>
            <Button
              full
              type="submit"
              form="adjust-form"
              disabled={adjust.isPending || !selected || !reason.trim()}
            >
              {adjust.isPending ? t('invoices.sheetAdjusting') : t('invoices.sheetAdjustSave')}
            </Button>
            <Button full variant="ghost" type="button" onClick={onClose} className="mt-2">
              {t('invoices.cancel')}
            </Button>
          </>
        ) : undefined
      }
    >
      {sessionsQ.isPending ? (
        <p className="text-muted text-[13.5px]">{t('invoices.sheetAdjustLoading')}</p>
      ) : sessionsQ.isError ? (
        <p className="text-bad-text text-[13.5px] font-semibold">{errText(sessionsQ.error)}</p>
      ) : sessions.length === 0 ? (
        <p className="text-muted text-[13.5px]">
          {t('invoices.sheetAdjustEmpty')}
        </p>
      ) : (
        <form noValidate
          id="adjust-form"
          onSubmit={(e) => {
            e.preventDefault()
            if (!selected) return
            adjust.mutate(
              { invoice, session: selected, newStatus, reason },
              {
                onSuccess: ({ delta }) =>
                  onDone(
                    delta === 0
                      ? t('invoices.sheetAdjustDoneNoDelta')
                      : t('invoices.sheetAdjustDoneDelta', { delta: `${delta > 0 ? '+' : ''}${formatMoney(delta)}` }),
                  ),
              },
            )
          }}
        >
          <Field label={t('invoices.sheetAdjustSessionLabel')}>
            <Select
              value={selected?.session_id ?? ''}
              onChange={(e) => {
                setSessionId(e.target.value)
                setStatusChoice(null)
              }}
            >
              {sessions.map((s) => (
                <option key={s.session_id} value={s.session_id}>
                  {s.session_date} · {formatTime12(s.start_time)} — {t('invoices.sheetAdjustCurrently')}{' '}
                  {s.status ? STATUS_LABELS[s.status] : t('invoices.sheetAdjustNoStatus')}
                </option>
              ))}
            </Select>
          </Field>
          <Field label={t('invoices.sheetAdjustNewStatusLabel')}>
            <Select
              value={newStatus}
              onChange={(e) => setStatusChoice(e.target.value as AttendanceStatus)}
            >
              {ATTENDANCE_STATUSES.map((s) => (
                <option key={s.code} value={s.code}>
                  {s.label}
                </option>
              ))}
            </Select>
          </Field>
          <Field label={t('invoices.sheetAdjustReasonLabel')}>
            <TextInput
              required
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              placeholder={t('invoices.sheetAdjustReasonPlaceholder')}
            />
          </Field>
          <p className="text-muted text-[13.5px] mt-0">
            {t('invoices.sheetAdjustNote')}
          </p>
          {adjust.isError && <FormError message={errText(adjust.error)} />}
        </form>
      )}
    </Sheet>
  )
}

// ---------------------------------------------------------------------------
// خصم / تسوية يدوية على فاتورة صادرة (MR-D128): كان الخصم متاحاً وقت
// الإصدار فقط. البند السالب مدعوم في المخطط (line_type='discount')،
// والإجماليات من مجموع البنود — فالإصلاح واجهة بلا أي مساس بالماليات.
// ---------------------------------------------------------------------------

export function DiscountSheet({
  teacherId,
  invoice,
  onClose,
  onDone,
}: {
  teacherId: string
  invoice: InvoiceListItem
  onClose: () => void
  onDone: () => void
}) {
  const [amount, setAmount] = useState('')
  const [reason, setReason] = useState('')
  const [formError, setFormError] = useState<string | null>(null)
  const add = useAddInvoiceDiscount(teacherId)
  // (QA-3 #6) أرقام عربية في مبلغ الدفعة/التسوية كانت بترجع NaN ⇒ صفر ⇒
  // رسالة «المبلغ مطلوب» وهي مضللة — التطبيع قبل التحليل (نفس نمط lib/digits)
  const amt = parseFloat(normalizeArabicNumberText(amount)) || 0
  // (MR-D135) خصم بيخلّي المدفوع أكبر من الإجمالي = زيادة مدفوعة حقيقية.
  // مسموح (المدرس قرر يديله خصم بعد السداد) بس برسالة صريحة قبل التنفيذ،
  // وبعدها الزيادة تظهر رقماً على الفاتورة — مش «مسدد بالكامل».
  const overpayAfter = Math.round((invoice.paid - (invoice.total - amt)) * 100) / 100
  const [overpayOk, setOverpayOk] = useState(false)

  return (
    <Sheet
      open
      title={t('invoices.discountSheetTitle')}
      onClose={onClose}
      footer={
        <>
          <Button
            full
            type="submit"
            form="discount-form"
            disabled={add.isPending || !(amt > 0) || !reason.trim()}
          >
            {add.isPending
              ? t('invoices.discountSubmitting')
              : overpayOk
                ? t('invoices.discountOverpayConfirmAction')
                : t('invoices.discountSubmit')}
          </Button>
          <Button full variant="ghost" type="button" onClick={onClose} className="mt-2">
            {t('invoices.cancel')}
          </Button>
        </>
      }
    >
      <p className="text-muted text-[13.5px] mt-0 mb-3">
        {t('invoices.discountSheetHint', { total: formatMoney(invoice.total) })}
      </p>
      <form
        noValidate
        id="discount-form"
        onSubmit={(e) => {
          e.preventDefault()
          if (add.isPending) return
          if (!(amt > 0)) {
            setFormError(t('invoices.apiErrorDiscountNegative'))
            return
          }
          if (!reason.trim()) {
            setFormError(t('invoices.apiErrorDiscountReason'))
            return
          }
          if (overpayAfter > 0 && !overpayOk) {
            setOverpayOk(true)
            setFormError(
              t('invoices.discountOverpayConfirm', { amount: formatMoney(overpayAfter) }),
            )
            return
          }
          setFormError(null)
          add.mutate(
            { invoiceId: invoice.invoice_id, amount: amt, reason: reason.trim() },
            { onSuccess: onDone },
          )
        }}
      >
        <Field label={t('invoices.discountAmountLabel')}>
          <TextInput type="text"
            
            min="0"
            step="0.01"
            inputMode="decimal"
            required
            value={amount}
            onChange={(e) => {
              setAmount(e.target.value)
              setOverpayOk(false)
            }}
          />
        </Field>
        <Field label={t('invoices.discountReasonLabel')}>
          <TextArea
            placeholder={t('invoices.discountReasonPlaceholder')}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
          />
        </Field>
        {formError && <FormError message={formError} />}
        {add.isError && <FormError message={errText(add.error)} />}
      </form>
    </Sheet>
  )
}
