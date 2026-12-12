import { useState } from 'react'
import { Link2 } from 'lucide-react'

import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { copyText } from '../../lib/clipboard'
import { t } from '../../i18n'

/**
 * بطاقة «رابط بوابتي» (OS-2019): الرابط هو الاعتماد الوحيد للطالب
 * وبيتوه من واتساب، فبقى له زر نسخ على الشاشة الشغالة. الحالة بتتقال
 * بالكلام (اتنسخ / النسخ مش متاح) مش بأيقونة بس — والحافظة ممكن ترفض.
 */
export function CopyLinkCard({ href }: { href?: string }) {
  const [state, setState] = useState<'idle' | 'done' | 'failed'>('idle')

  const copy = async () => {
    const target = href ?? (typeof window === 'undefined' ? '' : window.location.href)
    setState((await copyText(target)) ? 'done' : 'failed')
  }

  return (
    <Card>
      <div className="type-section mb-1">{t('studentPortal.copyLinkTitle')}</div>
      <p className="text-muted text-[13.5px] mt-0">{t('studentPortal.copyLinkIntro')}</p>
      <Button variant="soft" full onClick={() => void copy()}>
        <Link2 size={18} />
        {state === 'done'
          ? t('studentPortal.copyLinkDone')
          : state === 'failed'
            ? t('studentPortal.copyLinkFailed')
            : t('studentPortal.copyLink')}
      </Button>
    </Card>
  )
}
