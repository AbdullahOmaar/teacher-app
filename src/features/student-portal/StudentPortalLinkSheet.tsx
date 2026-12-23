import { useState } from 'react'
import { formatDateTimeAr } from '../../lib/format'
import { copyText } from '../../lib/clipboard'
import { Sheet } from '../../components/ui/Sheet'
import { useToast } from '../../components/ui/toast'
import { Check, Copy, GraduationCap, KeyRound, Link2, MessageCircle, RefreshCw } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import type { StudentRow } from '../../types/database'
import {
  STUDENT_PORTAL_TOKEN_TTL_DAYS,
  studentPortalLinkWaUrl,
  studentTokenStatus,
} from './api'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import {
  useCreateStudentPortalLink,
  useRevokeStudentPortalToken,
  useStudentPortalTokens,
} from './hooks'
import { usePortalAccessSettings, usePortalAccounts, useUpdatePortalAccessSettings } from '../portal/hooks'
import { TOKEN_ROWS_PREVIEW_COUNT, displayExpiresAt } from '../portal/tokenLifecycle'
import { LinkDurationField, PortalAccountBlock } from '../portal/accessUi'
import { t } from '../../i18n'
import { TokenRow } from '../portal/TokenRow'

interface StudentPortalLinkSheetProps {
  teacherId: string
  student: StudentRow
  onClose: () => void
}

const STATUS_META: Record<ReturnType<typeof studentTokenStatus>, { label: string; cls: string }> = {
  active: { label: t('studentPortal.linkStatusActive'), cls: 'bg-ok/10 text-ok-text border-ok/30' },
  expired: { label: t('studentPortal.linkStatusExpired'), cls: 'bg-warn/15 text-warn-text border-warn/40' },
  revoked: { label: t('studentPortal.linkStatusRevoked'), cls: 'bg-bad/10 text-bad-text border-bad/30' },
}

/**
 * إدارة رابط بوابة الطالب (Phase 3 خطوة 5): توليد روابط (التوليد
 * إضافي — لا يُبطل أي رابط قائم؛ الإلغاء صريح لكل رابط من القائمة)،
 * نسخ، ومشاركة واتساب للطالب نفسه (أو ولي
 * أمره إن لم يوجد رقم للطالب). الرابط مستقل تماماً عن رابط ولي الأمر
 * ورابط الامتحان — إلغاء أيٍّ منهم لا يمسّ الباقي. الرمز الخام يعيش في
 * حالة هذا المكوّن فقط بعد التوليد مباشرة — القاعدة فيها الهاش بس،
 * فالرابط القديم لا يمكن إعادة عرضه أبداً.
 */
export function StudentPortalLinkSheet({
  teacherId,
  student,
  onClose,
}: StudentPortalLinkSheetProps) {
  const tokensQ = useStudentPortalTokens(teacherId, student.id)
  const createLink = useCreateStudentPortalLink(teacherId)
  const revokeToken = useRevokeStudentPortalToken(teacherId)
  const settingsQ = usePortalAccessSettings(teacherId)
  const updateSettings = useUpdatePortalAccessSettings(teacherId)
  const accountsQ = usePortalAccounts(teacherId)
  const toast = useToast()
  const teacher = useCurrentTeacher()
  // توليد الرابط للمالك فقط (student_access_tokens بلا أي سياسة مساعد
  // في RLS — نفس عائلة MR-D51): المساعد لا يرى زر التوليد أصلاً.
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const [freshLink, setFreshLink] = useState<string | null>(null)
  const [freshDays, setFreshDays] = useState(STUDENT_PORTAL_TOKEN_TTL_DAYS)
  const [ttlChoice, setTtlChoice] = useState<number | null>(null)
  const [copied, setCopied] = useState(false)
  const [showAllTokens, setShowAllTokens] = useState(false)

  const tokens = tokensQ.data ?? []
  const hasActive = tokens.some((t) => studentTokenStatus(t) === 'active')
  // (D2): حساب دخول قائم للطالب = كلمة سر معيّنة — وبوجودها بتتقفل
  // روابط البوابة تلقائياً خادمياً، فأي رابط يُولَّد بيبقى ميتاً عند
  // الوصول. الشيت يعرض الشرح المصمم بدل عرض التوليد أصلاً (نفس مطابقة
  // الحساب في PortalAccountBlock تحت). أثناء تحميل الحسابات أو فشلها
  // يبقى عرض التوليد كما هو (لا إخفاء بناءً على حالة مجهولة).
  const hasPasswordAccount = (accountsQ.data ?? []).some((a) => a.student_id === student.id)
  const visibleTokens = showAllTokens ? tokens : tokens.slice(0, TOKEN_ROWS_PREVIEW_COUNT)
  // مدة الرابط: اختيار الشيت الحالي، وإلا افتراضي المدرس المحفوظ (3A-385)
  const ttlDays = ttlChoice ?? settingsQ.data?.ttlDays ?? STUDENT_PORTAL_TOKEN_TTL_DAYS
  const waUrl = freshLink ? studentPortalLinkWaUrl(student, freshLink, freshDays) : null

  const copyLink = async () => {
    if (!freshLink) return
    if (await copyText(freshLink)) {
      setCopied(true)
      window.setTimeout(() => setCopied(false), 2000)
    } else {
      setCopied(false)
    }
  }

  return (
    <Sheet open title={t('studentPortal.linkSheetTitle', { name: student.name })} onClose={onClose}>
      <p className="text-muted text-[13.5px] mt-0">
        {t('studentPortal.linkIntro', { days: ttlDays })}
      </p>

      {hasPasswordAccount ? (
        <div className="rounded-xl border border-primary/30 bg-soft p-3 mb-3">
          <div className="font-bold text-[13.5px] mb-1 flex items-center gap-1.5">
            <KeyRound size={18} className="text-primary" /> {t('studentPortal.linkPasswordSetTitle')}
          </div>
          <p className="text-[13.5px] mt-0 mb-0">{t('studentPortal.linkPasswordSetBody')}</p>
        </div>
      ) : (
        <>
      <LinkDurationField value={ttlDays} onChange={setTtlChoice} />

      {freshLink && (
        <div className="rounded-xl border border-ok/40 bg-ok/5 p-3 mb-3">
          <div className="font-bold text-[13.5px] mb-1.5 flex items-center gap-1.5">
            <Check size={18} className="text-ok-text" /> {t('studentPortal.linkFreshTitle')}
          </div>
          <div
            dir="ltr"
            className="text-left text-[12px] break-all bg-card border border-border rounded-xl p-2 select-all"
          >
            {freshLink}
          </div>
          <div className="flex gap-2 mt-2.5">
            <Button variant="soft" onClick={copyLink}>
              {copied ? (
                <>
                  <Check size={20} /> {t('studentPortal.linkCopied')}
                </>
              ) : (
                <>
                  <Copy size={20} /> {t('studentPortal.linkCopy')}
                </>
              )}
            </Button>
            {waUrl && (
              <a href={waUrl} target="_blank" rel="noreferrer" className="no-underline">
                <Button>
                  <MessageCircle size={20} />
                  {t('studentPortal.linkSendWa')}
                </Button>
              </a>
            )}
          </div>
          <p className="text-muted text-[12px] mt-2 mb-0">
            {t('studentPortal.linkLostNote')}
          </p>
        </div>
      )}

      {isOwner ? (
        <Button
          full
          disabled={createLink.isPending}
          onClick={() => {
            setCopied(false)
            createLink.mutate({ student, ttlDays }, {
              onSuccess: (res) => {
                // 2026-12-12: التوليد بيبطل روابط الطالب الحية — المدرس لازم
                // يعرف إن اللينك القديم اللي بعته بقى مش شغال.
                if (hasActive) toast(t('studentPortal.linkOldRevokedToast'))
                setFreshLink(res.link)
                setFreshDays(ttlDays)
                // اختيار المدة يُحفظ افتراضياً للروابط الجاية (3A-385)
                if (settingsQ.data && settingsQ.data.ttlDays !== ttlDays) {
                  updateSettings.mutate({ ...settingsQ.data, ttlDays })
                }
              },
            })
          }}
        >
          {createLink.isPending ? (
            t('studentPortal.linkGenerating')
          ) : hasActive ? (
            <>
              <RefreshCw size={20} />
              {t('studentPortal.linkRegenerate')}
            </>
          ) : (
            <>
              <Link2 size={20} />
              {t('studentPortal.linkGenerate')}
            </>
          )}
        </Button>
      ) : (
        <p className="rounded-xl border border-border bg-soft text-muted text-[13.5px] p-3 mb-3 mt-0">
          {t('studentPortal.linkOwnerOnlyNote')}
        </p>
      )}
      {createLink.isError && (
        <p className="text-bad-text text-[13.5px] mt-2 mb-0">
          {createLink.error instanceof Error
            ? createLink.error.message
            : t('studentPortal.linkGenerateError')}
        </p>
      )}
        </>
      )}

      <h4 className="type-section mt-4 mb-2 flex items-center gap-2">
        <GraduationCap size={20} className="text-primary" /> {t('studentPortal.linkListTitle')}
      </h4>
      {tokensQ.isPending ? (
        <div className="text-muted text-[13.5px]">{t('studentPortal.linkLoading')}</div>
      ) : tokensQ.isError ? (
        <div className="text-bad-text text-[13.5px]">{t('studentPortal.linkLoadError')}</div>
      ) : tokens.length === 0 ? (
        <div className="text-muted text-[13.5px]">{t('studentPortal.linkEmpty')}</div>
      ) : (
        <>
        {visibleTokens.map((tok) => {
          const meta = STATUS_META[studentTokenStatus(tok)]
          // (D4): انتهاء مخزَّن لا يأتي بعد الإنشاء قيمة فاسدة — يُعرض
          // سطر الإنشاء وحده بدل رسم تاريخ مستحيل.
          const saneExpires = displayExpiresAt(tok)
          return (
            <TokenRow
              key={tok.id}
              token={tok}
              revoking={revokeToken.isPending}
              texts={{
                statusLabel: meta.label,
                statusCls: meta.cls,
                createdLine: saneExpires
                  ? t('studentPortal.linkCreatedLine', { created: formatDateTimeAr(tok.created_at), expires: formatDateTimeAr(saneExpires) })
                  : t('studentPortal.linkCreatedOnlyLine', { created: formatDateTimeAr(tok.created_at) }),
                lastUsedLine: t('studentPortal.linkLastUsedLine', { lastUsed: tok.last_used_at ? formatDateTimeAr(tok.last_used_at) : t('studentPortal.linkNeverUsed') }),
                revokedLine: (date) => t('studentPortal.linkRevokedLine', { date }),
                revokeConfirm: t('studentPortal.linkRevokeConfirm'),
                revokeAction: t('studentPortal.linkRevokeAction'),
              }}
              onRevoke={() =>
                revokeToken.mutate(tok.id, {
                  onError: () => toast(t('studentPortal.linkRevokeErrorToast'), 'error'),
                })
              }
            />
          )
        })}
        {!showAllTokens && tokens.length > TOKEN_ROWS_PREVIEW_COUNT && (
          <Button variant="ghost" full onClick={() => setShowAllTokens(true)}>
            {t('studentPortal.linkShowMoreTokens', { count: tokens.length - TOKEN_ROWS_PREVIEW_COUNT })}
          </Button>
        )}
        </>
      )}

      <PortalAccountBlock
        teacherId={teacherId}
        role="student"
        targetId={student.id}
        usernameHint={student.public_code}
        phone={student.phone ?? student.guardian_phone ?? null}
        portalPath="/student-portal"
      />
    </Sheet>
  )
}
