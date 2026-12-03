import { useState } from 'react'
import { t, type I18nKey } from '../../../i18n'
import { Button } from '../../../components/ui/Button'
import { Card } from '../../../components/ui/Card'
import { Field, FormError, TextInput } from '../../../components/ui/form'
import { PanelSection } from '../PanelSection'
import { panelSectionState } from '../panel'
import {
  useGrantPlatformAdmin,
  usePlatformAdminTeam,
  useRevokePlatformAdmin,
} from '../hooks'
import {
  canRevokeAdmin,
  classifyGrantError,
  classifyRevokeError,
  type PlatformAdminMember,
} from '../team'

/**
 * صفحة فريق الأدمن (0120 — فجوة الجرد #6): قائمة أدمن المنصة
 * الحاليين + منح الصفة لحساب قائم بالبريد + سحبها بتأكيد مصمم —
 * عبر RPCs موثّقة (admin_granted / admin_revoked) بدل إدراج SQL
 * اليدوي وحده. غياب 0120 يعرض «قريباً» المصممة كأي صفحة أدمن،
 * وحارس الأدمن الأخير خادمي (مرآته هنا لعرض التلميح لا للحسم).
 */
export function TeamPage() {
  const teamQ = usePlatformAdminTeam(true)
  const state = panelSectionState({
    pending: teamQ.isPending,
    failed: teamQ.isError,
    missing: teamQ.data === null,
  })
  const team = teamQ.data ?? []

  return (
    <div className="space-y-6">
      <PanelSection
        title={t('platformAdmin.navTeam')}
        state={state}
        onRetry={() => void teamQ.refetch()}
      >
        <div className="space-y-3">
          <p className="text-muted type-secondary mb-0">
            {t('platformAdmin.teamIntro')}
          </p>
          {team.length === 0 ? (
            <Card>
              <p className="text-muted type-secondary mb-0">
                {t('platformAdmin.teamEmpty')}
              </p>
            </Card>
          ) : (
            team.map((member) => (
              <TeamMemberRow
                key={member.userId}
                member={member}
                totalAdmins={team.length}
              />
            ))
          )}
          {team.length === 1 && (
            <p className="text-muted type-secondary mb-0">
              {t('platformAdmin.teamLastAdminHint')}
            </p>
          )}
        </div>
      </PanelSection>
      {/* نموذج المنح لا يظهر قبل ثبوت وجود 0120 — حتى لا يعد فعلٌ
          مصيره الرفض بينما الصفحة نفسها في حالة «قريباً» */}
      {teamQ.data !== null && !teamQ.isError && <GrantAdminCard />}
    </div>
  )
}

function TeamMemberRow({
  member,
  totalAdmins,
}: {
  member: PlatformAdminMember
  totalAdmins: number
}) {
  const revokeM = useRevokePlatformAdmin()
  const [confirming, setConfirming] = useState(false)
  const revocable = canRevokeAdmin(totalAdmins)

  return (
    <Card className="space-y-2">
      <div className="flex items-center justify-between gap-3 flex-wrap">
      <div className="text-[14px]">
        <span className="font-bold" dir="ltr">
          {member.email}
        </span>{' '}
        {member.isSelf && (
          <span className="font-semibold">
            ({t('platformAdmin.teamYouBadge')})
          </span>
        )}
        <div className="text-muted text-[12.5px] mt-0.5">
          {t('platformAdmin.teamGrantedBy')}:{' '}
          {member.grantedByEmail ?? t('platformAdmin.teamGrantedBySeed')}
          {' · '}
          {t('platformAdmin.teamGrantedAt')}:{' '}
          {member.createdAt
            ? new Date(member.createdAt).toLocaleDateString('ar-EG')
            : '—'}
        </div>
        {member.note && (
          <div className="text-muted text-[12.5px] mt-0.5">
            {t('platformAdmin.teamNoteLabel')}: {member.note}
          </div>
        )}
      </div>
      {revocable &&
        (confirming ? (
          <div className="flex gap-2">
            <Button
              size="sm"
              disabled={revokeM.isPending}
              onClick={() => {
                setConfirming(false)
                revokeM.mutate(member.userId)
              }}
            >
              {t('platformAdmin.confirm')}
            </Button>
            <Button
              size="sm"
              variant="ghost"
              onClick={() => setConfirming(false)}
            >
              {t('platformAdmin.cancel')}
            </Button>
          </div>
        ) : (
          <Button
            size="sm"
            variant="ghost"
            disabled={revokeM.isPending}
            onClick={() => setConfirming(true)}
          >
            {t('platformAdmin.teamRevoke')}
          </Button>
        ))}
      </div>
      {revokeM.isError && (
        <FormError
          message={t(
            classifyRevokeError(revokeM.error) === 'last-admin'
              ? 'platformAdmin.teamRevokeLastError'
              : 'platformAdmin.actionError',
          )}
        />
      )}
    </Card>
  )
}

// ---------------------------------------------------------------------------
// منح صفة أدمن لحساب مصادقة قائم (0120): بالبريد (أو المعرّف) +
// ملاحظة اختيارية. أخطاء الخادم مصنّفة لرسائل مصممة (لا حساب /
// أدمن أصلاً / عام) — لا خطأ خام أبداً.
// ---------------------------------------------------------------------------

function GrantAdminCard() {
  const grantM = useGrantPlatformAdmin()
  const [email, setEmail] = useState('')
  const [note, setNote] = useState('')
  const [done, setDone] = useState(false)
  const [errorKey, setErrorKey] = useState<I18nKey | null>(null)

  function submit() {
    if (email.trim() === '') {
      setErrorKey('platformAdmin.teamGrantNotFound')
      return
    }
    setErrorKey(null)
    setDone(false)
    grantM.mutate(
      { emailOrUserId: email, note },
      {
        onSuccess: () => {
          setDone(true)
          setEmail('')
          setNote('')
        },
        onError: (error) => {
          const kind = classifyGrantError(error)
          setErrorKey(
            kind === 'already-admin'
              ? 'platformAdmin.teamGrantAlready'
              : kind === 'not-found'
                ? 'platformAdmin.teamGrantNotFound'
                : 'platformAdmin.actionError',
          )
        },
      },
    )
  }

  return (
    <Card className="space-y-3">
      <h2 className="type-section mb-0">
        {t('platformAdmin.teamGrantTitle')}
      </h2>
      {done && (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.teamGrantDone')}
        </p>
      )}
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        <Field label={t('platformAdmin.teamGrantEmailLabel')}>
          <TextInput
            type="email"
            dir="ltr"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
        </Field>
        <Field label={t('platformAdmin.teamGrantNoteLabel')}>
          <TextInput
            value={note}
            onChange={(e) => setNote(e.target.value)}
          />
        </Field>
      </div>
      {errorKey && <FormError message={t(errorKey)} />}
      <div className="flex gap-2">
        <Button size="sm" disabled={grantM.isPending} onClick={submit}>
          {t('platformAdmin.teamGrantSubmit')}
        </Button>
      </div>
    </Card>
  )
}
