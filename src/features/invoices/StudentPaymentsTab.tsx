import { summarizeStudentInvoices } from './api'
import { useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { Banknote, Check, ReceiptText } from 'lucide-react'
import { EmptyState } from '../../components/ui/EmptyState'
import { ErrorState, LoadingState } from '../../components/ui/states'
import { formatMoney } from '../../lib/format'
import { PAYMENT_METHOD_LABELS, overpaidOf, payStateOf, periodLabel, periodYm } from './api'
import { useStudentInvoices, useStudentPayments } from './hooks'
import { IssueInvoicesSheet } from './sheets'
import { monthStartStr, todayStr } from '../home/api'
import { t } from '../../i18n'
import { UnfinishedOpNotice } from '../../components/UnfinishedOpNotice'

/**
 * تبويب المدفوعات في ملف الطالب (المرجع §3.4): ملخص الرصيد المستحق، زر
 * إصدار فواتير الشهر الحالي لهذا الطالب تحديداً، بطاقات فواتيره (تفتح
 * تفاصيل الفاتورة)، وسجل دفعاته عبر كل الفواتير بأرقام الإيصالات.
 * يُعرض للمالك فقط (المالية محجوبة عن المساعد بـ RLS والواجهة).
 */
export function StudentPaymentsTab({
  teacherId,
  studentId,
  studentName,
}: {
  teacherId: string
  studentId: string
  studentName: string
}) {
  const [issueOpen, setIssueOpen] = useState(false)
  const invoicesQ = useStudentInvoices(teacherId, studentId, true)
  const paymentsQ = useStudentPayments(teacherId, studentId, true)

  const invoices = useMemo(() => invoicesQ.data ?? [], [invoicesQ.data])
  const payments = useMemo(() => paymentsQ.data ?? [], [paymentsQ.data])
  const summary = useMemo(() => summarizeStudentInvoices(invoices), [invoices])

  if (invoicesQ.isPending || paymentsQ.isPending)
    return <LoadingState label={t('invoices.studentPayLoading')} />
  const error = invoicesQ.error ?? paymentsQ.error
  if (error)
    return <ErrorState message={error instanceof Error ? error.message : t('common.unknownError')} />

  const currentMonthLabel = periodLabel(monthStartStr(todayStr()))

  return (
    <div>
      <UnfinishedOpNotice kind="payment" />
      <Card className="rise-in">
        <div className="flex items-center justify-between gap-2">
          <div>
            <div className="font-extrabold text-[15px]">
              {summary.dueTotal > 0 ? (
                <>
                  {t('invoices.studentPayDueLabel')} <span className="text-warn-text" dir="ltr">{formatMoney(summary.dueTotal)}</span>
                </>
              ) : (
                <span className="text-ok-text inline-flex items-center gap-1">{t('invoices.studentPayNoDues')} <Check size={18} /></span>
              )}
            </div>
            <div className="text-muted text-[13.5px] mt-0.5">
              {summary.dueCount > 0
                ? t('invoices.studentPayDueCountLine', { count: summary.dueCount })
                : ''}
              {t('invoices.studentPayTotalPaid', { amount: formatMoney(summary.totalPaid) })}
            </div>
          </div>
        </div>
        <Button full className="mt-3" onClick={() => setIssueOpen(true)}>
          <ReceiptText size={20} />
          {t('invoices.studentPayIssue', { month: currentMonthLabel })}
        </Button>
        <p className="text-muted text-[12px] mt-2 mb-0">
          {t('invoices.studentPayIssueNote')}
        </p>
      </Card>

      <h3 className="text-[16px] font-extrabold mb-2 mt-1">{t('invoices.studentPayInvoicesTitle')}</h3>
      {invoices.length === 0 ? (
        <Card className="rise-in" style={{ animationDelay: '50ms' }}>
          <EmptyState
            icon={ReceiptText}
            title={t('invoices.studentPayNoInvoicesTitle')}
            hint={t('invoices.studentPayNoInvoicesHint')}
          />
        </Card>
      ) : (
        invoices.map((inv, i) => {
          const state = payStateOf(inv)
          const overpaid = overpaidOf(inv)
          return (
            <Link
              key={inv.invoice_id}
              to={`/invoices/${inv.invoice_id}`}
              className="block no-underline text-text"
            >
              <Card
                className="rise-in"
                style={{ animationDelay: `${50 + Math.min(i, 8) * 35}ms` }}
              >
                <div className="flex items-start justify-between gap-2">
                  <div className="font-bold text-[16px]">
                    {periodLabel(inv.period_month)}{' '}
                    <span className="text-muted font-semibold" dir="ltr">
                      {periodYm(inv.period_month)}
                    </span>
                  </div>
                  {overpaid > 0 ? (
                    <span className="shrink-0 text-[12px] font-bold bg-warn-soft text-warn-text border border-warn/40 rounded-full px-2 py-0.5">
                      {t('invoices.overpaidBy', { amount: formatMoney(overpaid) })}
                    </span>
                  ) : state === 'paid' ? (
                    <span className="shrink-0 text-[12px] font-bold bg-ok/10 text-ok-text border border-ok/30 rounded-full px-2 py-0.5">
                      {t('common.paid')}
                    </span>
                  ) : state === 'partial' ? (
                    <span className="shrink-0 text-[12px] font-bold bg-primary/10 text-primary border border-primary/30 rounded-full px-2 py-0.5">
                      {t('invoices.badgePartial', { amount: formatMoney(inv.balance) })}
                    </span>
                  ) : (
                    <span className="shrink-0 text-[12px] font-bold bg-warn/15 text-warn-text border border-warn/40 rounded-full px-2 py-0.5">
                      {t('common.remaining', { amount: formatMoney(inv.balance) })}
                    </span>
                  )}
                </div>
                <div className="text-muted text-[13.5px] mt-0.5">
                  {inv.group_name} · {t('invoices.rowTotal', { amount: formatMoney(inv.total) })}
                  {inv.paid > 0 ? ` · ${t('invoices.rowPaidPart', { amount: formatMoney(inv.paid) })}` : ''}
                </div>
              </Card>
            </Link>
          )
        })
      )}

      <h3 className="text-[16px] font-extrabold mb-2 mt-4">{t('invoices.studentPayPaymentsTitle')}</h3>
      {payments.length === 0 ? (
        <Card className="rise-in" style={{ animationDelay: '90ms' }}>
          <EmptyState
            icon={Banknote}
            title={t('invoices.studentPayNoPaymentsTitle')}
            hint={t('invoices.studentPayNoPaymentsHint')}
          />
        </Card>
      ) : (
        <Card className="rise-in p-0 overflow-hidden" style={{ animationDelay: '90ms' }}>
          {payments.map((p, i) => (
            <Link
              key={p.id}
              to={`/invoices/${p.invoice_id}`}
              className={`block px-[14px] py-3 no-underline text-text ${i > 0 ? 'border-t border-border' : ''}`}
            >
              <div className="flex items-center justify-between gap-2">
                <span
                  className={`font-extrabold text-[16px] ${p.amount < 0 ? 'text-bad-text' : 'text-ok-text'}`}
                  dir="ltr"
                >
                  {formatMoney(p.amount)}
                </span>
                <span className="text-muted text-[13.5px]">
                  {p.period_month ? `${periodLabel(p.period_month)} · ` : ''}
                  {p.group_name}
                </span>
              </div>
              <div className="text-muted text-[13.5px] mt-0.5">
                {p.paid_on} · {PAYMENT_METHOD_LABELS[p.method]} · {t('invoices.receiptWord')}{' '}
                <span dir="ltr" className="font-semibold">{p.receipt_no}</span>
                {p.voided ? ` · ${t('invoices.detailVoidedBadge')}` : ''}
                {p.reverses_payment_id ? ` · ${t('invoices.detailReversalBadge')}` : ''}
              </div>
            </Link>
          ))}
        </Card>
      )}

      {issueOpen && (
        <IssueInvoicesSheet
          teacherId={teacherId}
          studentId={studentId}
          studentName={studentName}
          onClose={() => setIssueOpen(false)}
        />
      )}
    </div>
  )
}
