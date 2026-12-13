import { useState } from 'react'
import { formatDateTimeAr } from '../../lib/format'
import { copyText } from '../../lib/clipboard'
import { t } from '../../i18n'
import { Sheet } from '../../components/ui/Sheet'
import { useToast } from '../../components/ui/toast'
import { AlertTriangle, Check, Copy, KeyRound, Link2, MessageCircle, RefreshCw } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import type { StudentRow } from '../../types/database'
import {
  PORTAL_TOKEN_TTL_DAYS,
  effectiveGuardianFromStudent,
  portalLinkMessage,
  portalLinkWaUrl,
  tokenStatus,
} from './api'
import { clearFreshLink, readFreshLink, writeFreshLink } from './freshLinkCache'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import {
  useCreatePortalLink,
  useGuardianIdForStudent,
  usePortalAccessSettings,
  usePortalAccounts,
  useRevokePortalToken,
  useStudentPortalTokens,
  useUpdatePortalAccessSettings,
} from './hooks'
import { TOKEN_ROWS_PREVIEW_COUNT, displayExpiresAt } from './tokenLifecycle'
import { TokenRow } from './TokenRow'
import { LinkDurationField, PortalAccountBlock } from './accessUi'

interface PortalLinkSheetProps {
  teacherId: string
  student: StudentRow
  onClose: () => void
  /** فتح ملف الطالب من الشيت (مسار «مفيش رقم» — OS-2015) */
  onOpenStudent?: (studentId: string) => void
}

const STATUS_META: Record<ReturnType<typeof tokenStatus>, { label: string; cls: string }> = {
  active: { label: t('portal.sheetStatusActive'), cls: 'bg-ok/10 text-ok-text border-ok/30' },
  expired: { label: t('portal.sheetStatusExpired'), cls: 'bg-warn/15 text-warn-text border-warn/40' },
  revoked: { label: t('portal.sheetStatusRevoked'), cls: 'bg-bad/10 text-bad-text border-bad/30' },
}

/**
 * إدارة رابط بوابة ولي الأمر لطالب (الخطوة 9): توليد روابط (التوليد
 * إضافي — لا يُبطل أي رابط قائم؛ الإلغاء صريح لكل رابط من القائمة)،
 * نسخ، ومشاركة واتساب لولي الأمر.
 * الرمز الخام يعيش في حالة هذا المكوّن فقط بعد التوليد مباشرة —
 * القاعدة فيها الهاش بس، فالرابط القديم لا يمكن إعادة عرضه أبداً.
 */
export function PortalLinkSheet({ teacherId, student, onClose, onOpenStudent }: PortalLinkSheetProps) {
  const tokensQ = useStudentPortalTokens(teacherId, student.id)
  const createLink = useCreatePortalLink(teacherId)
  const revokeToken = useRevokePortalToken(teacherId)
  const settingsQ = usePortalAccessSettings(teacherId)
  const updateSettings = useUpdatePortalAccessSettings(teacherId)
  const guardianIdQ = useGuardianIdForStudent(teacherId, student.id)
  const accountsQ = usePortalAccounts(teacherId)
  const teacher = useCurrentTeacher()
  // توليد الرابط للمالك فقط (guardians وguardian_access_tokens بلا أي
  // سياسة مساعد في RLS — MR-D51): المساعد لا يرى زر التوليد أصلاً.
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const toast = useToast()
  // الرابط الطازج محفوظ على الجهاز (OS-2015): قبل كده كان يضيع بمجرد
  // إغلاق الشيت، والمدرس اللي نسخه غلط كان مضطر يولّد رابط جديد.
  const [freshLink, setFreshLink] = useState<string | null>(() => readFreshLink(student.id)?.link ?? null)
  const [freshDays, setFreshDays] = useState<number>(() => readFreshLink(student.id)?.days ?? PORTAL_TOKEN_TTL_DAYS)
  const [copiedMessage, setCopiedMessage] = useState(false)
  const [ttlChoice, setTtlChoice] = useState<number | null>(null)
  const [copied, setCopied] = useState(false)
  const [showAllTokens, setShowAllTokens] = useState(false)

  const guardian = effectiveGuardianFromStudent(student)
  const tokens = tokensQ.data ?? []
  const hasActive = tokens.some((t) => tokenStatus(t) === 'active')
  // (D2): حساب دخول قائم لولي الأمر = كلمة سر معيّنة — وبوجودها بتتقفل
  // روابط البوابة تلقائياً خادمياً، فأي رابط يُولَّد بيبقى ميتاً عند
  // الوصول. الشيت يعرض الشرح المصمم بدل عرض التوليد أصلاً (نفس مطابقة
  // الحساب في PortalAccountBlock تحت). أثناء تحميل الحسابات/الارتباط
  // أو فشلهما يبقى عرض التوليد كما هو (لا إخفاء بناءً على حالة مجهولة).
  const hasPasswordAccount =
    guardianIdQ.data != null &&
    (accountsQ.data ?? []).some((a) => a.guardian_id === guardianIdQ.data)
  const visibleTokens = showAllTokens ? tokens : tokens.slice(0, TOKEN_ROWS_PREVIEW_COUNT)
  // مدة الرابط: اختيار الشيت الحالي، وإلا افتراضي المدرس المحفوظ (3A-385)
  const ttlDays = ttlChoice ?? settingsQ.data?.ttlDays ?? PORTAL_TOKEN_TTL_DAYS
  const waUrl = freshLink ? portalLinkWaUrl(student, freshLink, freshDays) : null

  const copyLink = async () => {
    if (!freshLink) return
    if (await copyText(freshLink)) {
      setCopied(true)
      window.setTimeout(() => setCopied(false), 2000)
    } else {
      setCopied(false)
    }
  }

  // نسخ الرسالة كاملة (نص واتساب) — مسار إرسال لما مفيش رقم مسجّل:
  // المدرس يلصقها في أي قناة بنفسه بدل ما الشيت يبقى طريق مسدود.
  const copyMessage = async () => {
    if (!freshLink) return
    if (await copyText(portalLinkMessage(student, freshLink, freshDays))) {
      setCopiedMessage(true)
      window.setTimeout(() => setCopiedMessage(false), 2000)
    } else {
      setCopiedMessage(false)
    }
  }

  const forgetFreshLink = () => {
    clearFreshLink(student.id)
    setFreshLink(null)
    setCopied(false)
    setCopiedMessage(false)
  }

  return (
    <Sheet open title={t('portal.sheetTitle', { name: student.name })} onClose={onClose}>
      <p className="text-muted text-[13.5px] mt-0">
        {t('portal.sheetGuardianLabel')} <span className="font-semibold text-text">{guardian.name}</span>
        {guardian.phone ? (
          <>
            {' '}· <span dir="ltr">{guardian.phone}</span>
          </>
        ) : null}
        <br />
        {t('portal.sheetValidityNote', { days: ttlDays })}
      </p>

      {hasPasswordAccount ? (
        <div className="rounded-xl border border-primary/30 bg-soft p-3 mb-3">
          <div className="font-bold text-[13.5px] mb-1 flex items-center gap-1.5">
            <KeyRound size={18} className="text-primary" /> {t('portal.sheetPasswordSetTitle')}
          </div>
          <p className="text-[13.5px] mt-0 mb-0">{t('portal.sheetPasswordSetBody')}</p>
        </div>
      ) : (
        <>
      <LinkDurationField value={ttlDays} onChange={setTtlChoice} />

      {!guardian.phone && (
        <div className="rounded-xl border border-warn/40 bg-warn/10 text-[13.5px] p-3 mb-3 flex items-start gap-2">
          <AlertTriangle size={20} className="shrink-0 mt-0.5 text-warn-text" />
          <div>
            <span>{t('portal.sheetNoPhoneWarning')}</span>
            {onOpenStudent && (
              <button
                type="button"
                onClick={() => onOpenStudent(student.id)}
                className="block mt-1.5 bg-transparent border-0 cursor-pointer text-primary font-bold text-[13px] p-0"
              >
                {t('portal.sheetNoPhoneFixAction')}
              </button>
            )}
          </div>
        </div>
      )}

      {freshLink && (
        <div className="rounded-xl border border-ok/40 bg-ok/5 p-3 mb-3">
          <div className="font-bold text-[13.5px] mb-1.5 flex items-center gap-1.5"><Check size={18} className="text-ok-text" /> {t('portal.sheetFreshTitle')}</div>
          <div
            dir="ltr"
            className="text-left text-[12px] break-all bg-card border border-border rounded-xl p-2 select-all"
          >
            {freshLink}
          </div>
          <div className="flex flex-wrap gap-2 mt-2.5">
            <Button variant="soft" onClick={copyLink}>
              {copied ? (<><Check size={20} /> {t('portal.sheetCopied')}</>) : (<><Copy size={20} /> {t('portal.sheetCopyLink')}</>)}
            </Button>
            {waUrl && (
              <a href={waUrl} target="_blank" rel="noreferrer" className="no-underline">
                <Button>
                  <MessageCircle size={20} />
                  {t('portal.sheetSendWhatsapp')}
                </Button>
              </a>
            )}
            <Button variant="soft" onClick={copyMessage}>
              {copiedMessage ? (<><Check size={20} /> {t('portal.sheetMessageCopied')}</>) : (<><Copy size={20} /> {t('portal.sheetCopyMessage')}</>)}
            </Button>
          </div>
          <p className="text-muted text-[12px] mt-2 mb-0">
            {t('portal.sheetFreshNote')}
          </p>
          <button
            type="button"
            onClick={forgetFreshLink}
            className="mt-2 bg-transparent border-0 cursor-pointer text-muted text-[12px] underline p-0"
          >
            {t('portal.sheetClearFreshLink')}
          </button>
        </div>
      )}

      {isOwner ? (
        <Button
          full
          disabled={!guardian.phone || createLink.isPending}
          onClick={() => {
            setCopied(false)
            createLink.mutate({ student, ttlDays }, {
              onSuccess: (res) => {
                // 2026-12-12: التوليد بيبطل روابط الطالب الحية — المدرس لازم
                // يعرف إن اللينك القديم اللي بعته بقى مش شغال.
                if (hasActive) toast(t('portal.sheetOldRevokedToast'))
                setFreshLink(res.link)
                setFreshDays(ttlDays)
                writeFreshLink(student.id, { link: res.link, days: ttlDays, at: Date.now() })
                setCopiedMessage(false)
                // اختيار المدة يُحفظ افتراضياً للروابط الجاية (3A-385)
                if (settingsQ.data && settingsQ.data.ttlDays !== ttlDays) {
                  updateSettings.mutate({ ...settingsQ.data, ttlDays })
                }
              },
            })
          }}
        >
          {createLink.isPending ? (
            t('portal.sheetGenerating')
          ) : hasActive ? (
            <>
              <RefreshCw size={20} />
              {t('portal.sheetRegenerateAction')}
            </>
          ) : (
            <>
              <Link2 size={20} />
              {t('portal.sheetGenerateAction')}
            </>
          )}
        </Button>
      ) : (
        <p className="rounded-xl border border-border bg-soft text-muted text-[13.5px] p-3 mb-3 mt-0">
          {t('portal.sheetOwnerOnlyNote')}
        </p>
      )}
      {createLink.isError && (
        <p className="text-bad-text text-[13.5px] mt-2 mb-0">
          {createLink.error instanceof Error ? createLink.error.message : t('portal.sheetGenerateError')}
        </p>
      )}
        </>
      )}

      <h4 className="type-section mt-4 mb-2">{t('portal.sheetTokensTitle')}</h4>
      {tokensQ.isPending ? (
        <div className="text-muted text-[13.5px]">{t('portal.sheetLoadingTokens')}</div>
      ) : tokensQ.isError ? (
        <div className="text-bad-text text-[13.5px]">{t('portal.sheetTokensError')}</div>
      ) : tokens.length === 0 ? (
        <div className="text-muted text-[13.5px]">{t('portal.sheetNoTokens')}</div>
      ) : (
        <>
        {visibleTokens.map((tok) => {
          const meta = STATUS_META[tokenStatus(tok)]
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
                  ? t('portal.sheetCreatedLine', { created: formatDateTimeAr(tok.created_at), expires: formatDateTimeAr(saneExpires) })
                  : t('portal.sheetCreatedOnlyLine', { created: formatDateTimeAr(tok.created_at) }),
                lastUsedLine: t('portal.sheetLastUsed', { value: tok.last_used_at ? formatDateTimeAr(tok.last_used_at) : t('portal.sheetNeverOpened') }),
                revokedLine: (date) => t('portal.sheetRevokedLine', { date }),
                revokeConfirm: t('portal.sheetRevokeConfirm'),
                revokeAction: t('portal.sheetRevokeAction'),
              }}
              onRevoke={() =>
                revokeToken.mutate(tok.id, {
                  onError: () => toast(t('portal.sheetRevokeErrorToast'), 'error'),
                })
              }
            />
          )
        })}
        {!showAllTokens && tokens.length > TOKEN_ROWS_PREVIEW_COUNT && (
          <Button variant="ghost" full onClick={() => setShowAllTokens(true)}>
            {t('portal.sheetShowMoreTokens', { count: tokens.length - TOKEN_ROWS_PREVIEW_COUNT })}
          </Button>
        )}
        </>
      )}

      <PortalAccountBlock
        teacherId={teacherId}
        role="guardian"
        targetId={guardianIdQ.data ?? null}
        usernameHint={guardian.phone}
        phone={guardian.phone}
        portalPath="/portal"
      />
    </Sheet>
  )
}
