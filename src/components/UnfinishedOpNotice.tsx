import { useEffect, useState } from 'react'
import { AlertTriangle, X } from 'lucide-react'
import { t } from '../i18n'
import { consumePendingOp, type PendingOpKind } from '../lib/pendingOp'

/**
 * تنبيه «العملية ما تمتش» (QA-3): يظهر مرة واحدة بعد إعادة تحميل الصفحة
 * وسط عملية إرسال (تسجيل دفعة / إصدار فواتير شهر). العلامة تُستهلك في
 * أول عرض، والتنبيه قابل للإغلاق يدوياً.
 */
export function UnfinishedOpNotice({ kind }: { kind: PendingOpKind }) {
  const [show, setShow] = useState(false)

  useEffect(() => {
    if (consumePendingOp(kind)) setShow(true)
  }, [kind])

  if (!show) return null

  return (
    <div
      role="status"
      className="mb-3 flex items-start gap-2 rounded-xl bg-soft px-3 py-2 text-[13.5px]"
    >
      <AlertTriangle size={18} className="mt-0.5 shrink-0 text-warn-text" />
      <span className="flex-1">{t('invoices.opNotFinished')}</span>
      <button
        type="button"
        aria-label={t('invoices.opNotFinishedDismiss')}
        className="shrink-0 text-muted hover:text-text"
        onClick={() => setShow(false)}
      >
        <X size={16} />
      </button>
    </div>
  )
}
