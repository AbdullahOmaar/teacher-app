import { useState } from 'react'
import { Check, Copy, Link2, MessageCircle, Settings2 } from 'lucide-react'
import { Link } from 'react-router-dom'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { LoadingState } from '../../components/ui/states'
import { useToast } from '../../components/ui/toast'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { copyText } from '../../lib/clipboard'
import { t } from '../../i18n'
import { buildGroupEnrolLink, enrolShareWaUrl } from '../enrol/api'
import { useEnrolmentLink } from '../enrol/hooks'
import { useTeacherSettings } from '../settings/hooks'

/**
 * بطاقة «رابط حجز المجموعة» في صفحة المجموعة (بند المالك 29):
 * كل مجموعة ليها رابط حجز خاص بيها — نفس رمز السنتر + ‎?g=<groupId>‎ —
 * بيظهر هنا دائماً وقابل للنسخ والمشاركة (نفس قاعدة بند 27: الرمز
 * الخام محفوظ للمالك من 0111 في ‏token_plain). فتح الرابط بيوصّل
 * لاستمارة الحجز على المجموعة دي مباشرة (الصفحة بتظبّطها وتقفل
 * حقلها). للمالك فقط (سياسة enrolment_links مالك فقط أصلاً)،
 * والمجموعة المؤرشفة بلا بطاقة (رابطها لن يجدها في قائمة الزائر).
 */
export function GroupBookingLinkCard({
  groupId,
  groupName,
  archived,
}: {
  groupId: string
  groupName: string
  archived: boolean
}) {
  const teacher = useCurrentTeacher()
  const toast = useToast()
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined

  const linkQ = useEnrolmentLink(teacherId, isOwner)
  const settingsQ = useTeacherSettings(teacherId, isOwner)
  const [copied, setCopied] = useState(false)
  const [copyFailed, setCopyFailed] = useState(false)

  if (!isOwner || !teacherId || archived) return null

  const link = linkQ.data ?? null
  const centreName =
    settingsQ.data?.brand_name?.trim() ||
    (teacher.status === 'ready' ? (teacher.teacher?.display_name ?? null) : null)
  const groupLink = link?.token_plain
    ? buildGroupEnrolLink(window.location.origin, link.token_plain, groupId)
    : null

  const copyLink = async () => {
    if (!groupLink) return
    if (await copyText(groupLink)) {
      setCopied(true)
      toast(t('enrol.cardCopied'))
      setTimeout(() => setCopied(false), 2000)
    } else {
      setCopyFailed(true)
    }
  }

  return (
    <Card className="rise-in mt-5 lg:mt-0 lg:col-span-2 min-w-0" style={{ animationDelay: '120ms' }}>
      <h2 className="type-section mt-0 mb-1 flex items-center gap-2">
        <Link2 size={22} className="text-primary" /> {t('enrol.groupLinkTitle')}
      </h2>
      <p className="text-muted type-secondary mt-0">
        {t('enrol.groupLinkIntro', { name: groupName })}
      </p>

      {linkQ.isPending ? (
        <LoadingState label={t('enrol.cardLoadingLink')} />
      ) : !link ? (
        <>
          <p className="text-muted text-[13.5px]">{t('enrol.groupLinkNoLink')}</p>
          <Link
            to="/settings/booking-link"
            className="mt-3 inline-flex items-center justify-center gap-2 rounded-xl px-4 min-h-[48px] text-[15px] font-semibold bg-primary text-white hover:opacity-90"
          >
            <Settings2 size={18} />
            {t('enrol.groupLinkOpenSettings')}
          </Link>
        </>
      ) : !groupLink ? (
        <>
          <p className="text-muted text-[13.5px] border border-border rounded-xl px-3 py-2.5 bg-soft">
            {t('enrol.cardRawLinkNote')}
          </p>
          <Link
            to="/settings/booking-link"
            className="mt-3 inline-flex items-center justify-center gap-2 rounded-xl px-4 min-h-[44px] text-[14px] font-semibold bg-soft text-primary hover:opacity-90"
          >
            <Settings2 size={17} />
            {t('enrol.groupLinkOpenSettings')}
          </Link>
        </>
      ) : (
        <>
          <div
            className="border border-border rounded-xl px-3 py-2.5 mb-2 text-[13.5px] break-all bg-soft"
            dir="ltr"
          >
            {groupLink}
          </div>
          <div className="flex gap-2 flex-wrap">
            <Button variant="soft" onClick={() => void copyLink()}>
              {copied ? <Check size={17} /> : <Copy size={17} />}
              {copied ? t('enrol.cardCopied') : t('enrol.cardCopyLink')}
            </Button>
            <a
              href={enrolShareWaUrl(groupLink, centreName)}
              target="_blank"
              rel="noreferrer"
              className="inline-flex items-center justify-center gap-2 rounded-xl px-4 min-h-[48px] text-[15px] font-semibold bg-soft text-primary hover:opacity-90"
            >
              <MessageCircle size={17} />
              {t('enrol.cardShareWhatsapp')}
            </a>
          </div>
          {copyFailed && (
            <p className="text-muted text-[13px] mt-2 mb-0">{t('enrol.cardCopyError')}</p>
          )}
        </>
      )}
    </Card>
  )
}
