import { TriangleAlert } from 'lucide-react'
import { Sheet } from './Sheet'
import { Button } from './Button'
import { FormError } from './form'
import { t } from '../../i18n'

interface DangerConfirmSheetProps {
  open: boolean
  title: string
  /** اسم العنصر (طالب/مجموعة/منشور) — يُعرض بخط عريض في صندوق الشرح */
  entityName: string
  /** شرح دقيق بالعربية: ما سيحدث بالضبط لهذا العنصر ولماذا */
  lines: string[]
  mode: 'archive' | 'delete'
  confirmLabel: string
  pending?: boolean
  error?: string | null
  onConfirm: () => void
  onClose: () => void
}

/**
 * تأكيد صريح لأفعال منطقة الخطر: شرح كامل قبل أي تنفيذ، ثم تأكيد/
 * إلغاء فقط — لا خطوة إضافية. نمط «اكتب اسم العنصر للتأكيد» اتلغى
 * نهائياً بأمر المالك (2026-12-01 — بند 22: الحذف = مجرد حوار
 * تأكيد/إلغاء، وممنوع نمط كتابة جملة للتأكيد في أي تدفق حذف)؛
 * الحذف النهائي والأرشفة بقيا بنفس الحوار الموحّد ده في كل الأسطح.
 */
export function DangerConfirmSheet({
  open,
  title,
  entityName,
  lines,
  mode,
  confirmLabel,
  pending = false,
  error,
  onConfirm,
  onClose,
}: DangerConfirmSheetProps) {
  return (
    <Sheet open={open} title={title} onClose={onClose}>
      <div className="flex gap-2 items-start bg-bad/10 border border-bad/40 rounded-xl px-3 py-2.5 mb-3">
        <TriangleAlert size={20} className="text-bad-text shrink-0 mt-0.5" />
        <div className="text-[14.5px] leading-relaxed">
          {entityName.trim() !== '' && <p className="mt-0 font-bold">{entityName}</p>}
          {lines.map((line, i) => (
            <p key={i} className={i === 0 && entityName.trim() === '' ? 'mt-0' : ''}>
              {line}
            </p>
          ))}
        </div>
      </div>

      {error && <FormError message={error} />}

      <Button
        variant={mode === 'delete' ? 'danger' : 'primary'}
        full
        disabled={pending}
        onClick={onConfirm}
      >
        {pending ? t('components.dangerExecuting') : confirmLabel}
      </Button>
      <Button variant="ghost" full className="mt-2" onClick={onClose} disabled={pending}>
        {t('components.dangerCancel')}
      </Button>
    </Sheet>
  )
}
