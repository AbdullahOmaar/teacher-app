import { AlertTriangle, ReceiptText, X } from 'lucide-react'

import { Button } from '../../components/ui/Button'
import { t } from '../../i18n'

/**
 * رابط فواتير شهر الحصة (OS-2017): التنبيه بيقول «طبّق التسوية من صفحة
 * الفاتورة» — وده الرابط اللي بيوديك هناك على نفس الشهر. صفحة الفواتير
 * بتفهم `?month=` بصيغة أول يوم الشهر `YYYY-MM-DD` (نفس `period_month`)،
 * فبناخد الشهر من تاريخ الحصة نفسها.
 */
export function invoicesHrefForSession(sessionDate: string): string {
  return `/invoices?month=${sessionDate.slice(0, 7)}-01`
}

/**
 * تنبيه «فواتير الشهر صادرة» على شاشة الحضور. التنبيه نفسه موجود من قبل
 * (نص + إغلاق)، والناقص كان مسار تنفيذ: الزر بيفتح فواتير شهر الحصة.
 * مكوّن مستقل عشان الزر والربط بالشهر يبقوا قابلين للاختبار لوحدهم.
 */
export function InvoicesNotice({
  sessionDate,
  onDismiss,
  onOpenInvoices,
}: {
  sessionDate: string
  onDismiss: () => void
  onOpenInvoices: () => void
}) {
  return (
    <div className="border border-warn/50 bg-warn/10 rounded-xl px-3 py-1.5 mb-3 text-[13.5px]">
      <div className="flex items-center gap-2">
        <AlertTriangle size={16} className="shrink-0 text-warn-text" />
        <span className="flex-1">{t('attendance.invoicesNotice')}</span>
        <button
          type="button"
          onClick={onDismiss}
          aria-label={t('attendance.invoicesNoticeCloseAria')}
          className="shrink-0 w-9 h-9 -my-1 flex items-center justify-center bg-transparent border-0 cursor-pointer text-warn-text"
        >
          <X size={16} />
        </button>
      </div>
      <Button
        variant="soft"
        size="sm"
        className="mt-1.5"
        data-testid="invoices-notice-action"
        aria-label={`${t('attendance.invoicesNoticeAction')} — ${sessionDate.slice(0, 7)}`}
        onClick={onOpenInvoices}
      >
        <ReceiptText size={16} />
        {t('attendance.invoicesNoticeAction')}
      </Button>
    </div>
  )
}
