import { useState } from 'react'
import { Check } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { copyText } from '../../lib/clipboard'
import { t } from '../../i18n'

/**
 * بطاقة «معرّف حسابي» في الصفحة الشخصية — بند مالك 2026-12-01:
 * المعرّف الذي يشاركه المدرّس عشان مدرّس تاني يضيفه كمساعد في فريقه
 * هو اسم المستخدم نفسه (@handle — 0085) لا كوداً مشتقاً من الـUUID:
 * الاسم هو المعروض، وزر النسخ ينسخ «@handle» كما هو معروض، ونموذج
 * الإضافة في صفحة الفريق يحلّ الاسم لحسابه عبر find_account_by_handle
 * (0104). الكود القصير (lib/shortCode) اتقاعد مع القرار ده.
 *
 * بلا اسم مستخدم بعد (حساب قديم لم يدّعِ اسماً): حالة مصممة بتقول
 * يختاره من تعديل الصفحة الشخصية — لا كود بديل ولا خطأ خام.
 */
export function AccountIdCard() {
  const teacher = useCurrentTeacher()
  const [copied, setCopied] = useState(false)

  if (teacher.status !== 'ready') return null
  const handle = teacher.ownTeacher?.handle ?? null
  if (!teacher.ownTeacher) return null

  const copyMyHandle = async () => {
    if (!handle) return
    if (await copyText(`@${handle}`)) {
      setCopied(true)
      setTimeout(() => setCopied(false), 2000)
    } else {
      setCopied(false)
    }
  }

  return (
    <Card className="mt-4">
      <div className="text-[13.5px] text-muted mb-1">{t('settings.accountIdLabel')}</div>
      {handle ? (
        <div className="flex items-center gap-2">
          <code
            className="flex-1 min-w-0 text-[13.5px] font-bold bg-soft rounded-xl px-2 py-2 leading-relaxed tracking-wide"
            dir="ltr"
          >
            @{handle}
          </code>
          <Button variant="soft" onClick={() => void copyMyHandle()} className="min-h-[48px] px-3 text-[13.5px]">
            {copied ? (<><Check size={18} /> {t('settings.copied')}</>) : t('settings.copy')}
          </Button>
        </div>
      ) : (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0">
          {t('settings.accountHandleUnset')}
        </p>
      )}
    </Card>
  )
}
