import { useState } from 'react'
import { Check } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { useAuth } from '../../lib/useAuth'
import { copyText } from '../../lib/clipboard'
import { shortAccountCode } from '../../lib/shortCode'
import { t } from '../../i18n'

/**
 * بطاقة «معرّف الحساب» — البند الوحيد الفريد الشغّال من قسم «حسابي»
 * الملغي (أمر مالك 2026-11-30): الكود القصير المعروض + زر نسخ المعرّف
 * الكامل، لأن «إضافة بمعرّف الحساب» في صفحة الفريق تتحقق من الـUUID
 * الكامل. نُقل كما هو (نفس التسمية والاشتقاق والسلوك) إلى الصفحة
 * الشخصية تحت الترويسة — سطح الهوية (الاسم و@handle والصورة هناك).
 * بقية بنود «حسابي» كانت مكررة (البريد في بطاقة بروفايل الفهرس،
 * و@handle في ترويسة الصفحة الشخصية، والدور شارات صفحة السناتر).
 */
export function AccountIdCard() {
  const { user } = useAuth()
  const [copied, setCopied] = useState(false)

  const ownId = user?.id ?? ''
  if (!ownId) return null

  const copyMyId = async () => {
    if (await copyText(ownId)) {
      setCopied(true)
      setTimeout(() => setCopied(false), 2000)
    } else {
      setCopied(false)
    }
  }

  return (
    <Card className="mt-4">
      <div className="text-[13.5px] text-muted mb-1">{t('settings.accountIdLabel')}</div>
      <div className="flex items-center gap-2">
        {/* العرض هو الكود القصير المنظّم المشتق من المعرّف (lib/shortCode)
            — المعرّف الكامل نفسه في الـtitle وزر النسخ بينسخه كما هو */}
        <code
          className="flex-1 min-w-0 text-[13.5px] font-bold bg-soft rounded-xl px-2 py-2 leading-relaxed tracking-wide"
          dir="ltr"
          title={ownId}
        >
          {shortAccountCode(ownId)}
        </code>
        <Button variant="soft" onClick={() => void copyMyId()} className="min-h-[48px] px-3 text-[13.5px]">
          {copied ? (<><Check size={18} /> {t('settings.copied')}</>) : t('settings.copy')}
        </Button>
      </div>
    </Card>
  )
}
