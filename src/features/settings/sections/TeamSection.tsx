import type { Dispatch, FormEvent, SetStateAction } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { AtSign, Handshake, Mail, PauseCircle, RotateCcw, Send, Trash2, UserPlus, type LucideIcon } from 'lucide-react'
import { Button } from '../../../components/ui/Button'
import { Field, TextInput } from '../../../components/ui/form'
import { EmptyState } from '../../../components/ui/EmptyState'
import { ErrorState, LoadingState } from '../../../components/ui/states'
import { invalidatePrefixes } from '../../../lib/invalidate'
import { useToast } from '../../../components/ui/toast'
import type { TeacherMemberRow } from '../../../types/database'
import {
  INVITE_EMAIL_RE,
  PERMISSION_LABELS,
  normalizeInviteEmail,
  type TeamDirectoryEntry,
} from '../../auth/api'
import type {
  useCancelTeamInvite,
  useInviteAssistant,
  useInviteAssistantByEmail,
  useReactivateTeamMember,
  useRemoveTeamMember,
  useSuspendTeamMember,
  useTeamMembers,
  useUpdateMemberPermissions,
} from '../../auth/hooks'
import { TEAM_KEY } from '../../auth/hooks'
import type { TeamLimitState } from '../teamLimits'
import { PermChips } from './PermChips'
import { t } from '../../../i18n'

/** محتوى قسم «فريق العمل» — دعوات المساعدين (بريد/اسم مستخدم) + الأعضاء وصلاحياتهم */
export function TeamSection({
  teamMembers,
  teamDirectory,
  pendingInvites,
  membersQ,
  inviteMsg,
  emailInviteMsg,
  assistantId,
  setAssistantId,
  inviteEmail,
  setInviteEmail,
  perms,
  setPerms,
  emailPerms,
  setEmailPerms,
  confirmRemoveId,
  setConfirmRemoveId,
  confirmCancelId,
  setConfirmCancelId,
  confirmSuspendId,
  setConfirmSuspendId,
  teamLimit,
  suspendMember,
  reactivateMember,
  handleInvite,
  handleEmailInvite,
  invite,
  inviteResolving,
  addMethod,
  setAddMethod,
  inviteByEmail,
  cancelInvite,
  removeMember,
  updatePerms,
  toggleMemberPerm,
}: {
  teamMembers: TeacherMemberRow[]
  /** دليل هوية الأعضاء (0108): اسم حقيقي + يوزرنيم بمفتاح معرّف العضوية */
  teamDirectory: Map<string, TeamDirectoryEntry>
  pendingInvites: TeacherMemberRow[]
  membersQ: ReturnType<typeof useTeamMembers>
  inviteMsg: string | null
  emailInviteMsg: string | null
  assistantId: string
  setAssistantId: Dispatch<SetStateAction<string>>
  inviteEmail: string
  setInviteEmail: Dispatch<SetStateAction<string>>
  perms: Record<string, boolean>
  setPerms: Dispatch<SetStateAction<Record<string, boolean>>>
  emailPerms: Record<string, boolean>
  setEmailPerms: Dispatch<SetStateAction<Record<string, boolean>>>
  confirmRemoveId: string | null
  setConfirmRemoveId: Dispatch<SetStateAction<string | null>>
  confirmCancelId: string | null
  setConfirmCancelId: Dispatch<SetStateAction<string | null>>
  confirmSuspendId: string | null
  setConfirmSuspendId: Dispatch<SetStateAction<string | null>>
  /** حالة حدّ الفريق (T21) — null تعني الحدّ غير معروف (0059 غير مطبّقة) فيُخفى السطر */
  teamLimit: TeamLimitState | null
  suspendMember: ReturnType<typeof useSuspendTeamMember>
  reactivateMember: ReturnType<typeof useReactivateTeamMember>
  handleInvite: (e: FormEvent) => void
  handleEmailInvite: (e: FormEvent) => void
  invite: ReturnType<typeof useInviteAssistant>
  /** حلّ اسم المستخدم/رقم التليفون لحسابه جارٍ (0104/0109) — الزر معطّل أثناء الحلّ كمان */
  inviteResolving: boolean
  /** طريقة إضافة العضو الموجود (بند المالك 24): يوزرنيم أو تليفون */
  addMethod: 'handle' | 'phone'
  setAddMethod: Dispatch<SetStateAction<'handle' | 'phone'>>
  inviteByEmail: ReturnType<typeof useInviteAssistantByEmail>
  cancelInvite: ReturnType<typeof useCancelTeamInvite>
  removeMember: ReturnType<typeof useRemoveTeamMember>
  updatePerms: ReturnType<typeof useUpdateMemberPermissions>
  toggleMemberPerm: (member: TeacherMemberRow, key: string) => void
}) {
  const qc = useQueryClient()
  const toast = useToast()
  return (
    <>
      <p className="text-muted text-[13.5px] mt-0 mb-3">
        {t('settings.teamIntro')}
      </p>

      {/* سطر حدّ الفريق (T21 — 3A-896): يُخفى كله عندما يكون الحدّ
          غير معروف بعد (0059 غير مطبّقة) — لا أرقام مخترعة. */}
      {teamLimit && teamLimit.limit != null && (
        <p className="text-[13.5px] mt-0 mb-3">
          {t('settings.teamLimitLine', {
            used: teamLimit.used,
            limit: teamLimit.limit,
          })}
        </p>
      )}
      {teamLimit?.atLimit && (
        <div className="border border-warn/50 bg-warn/10 rounded-xl px-3 py-1.5 mb-3 text-[13.5px] text-warn-text">
          {t('settings.teamLimitReached', { limit: teamLimit.limit ?? 0 })}
        </div>
      )}

      {/* كل مسار إضافة في بطاقة فرعية مميزة بعنوان وأيقونة
          (3A-324): المساران كانا بلوكين متتاليين بنفس الشكل
          والتسميات فبدوا تكرار عرض مربكاً */}
      <div className="border border-border rounded-2xl p-3 mb-4">
        <div className="flex items-center gap-2 mb-3">
          <Mail size={20} className="text-primary shrink-0" />
          <span className="font-bold text-[15px]">{t('settings.emailInviteTitle')}</span>
        </div>
      <form noValidate onSubmit={handleEmailInvite}>
        <Field label={t('settings.assistantEmailLabel')}>
          <TextInput
            type="email"
            dir="ltr"
            placeholder="assistant@example.com"
            value={inviteEmail}
            onChange={(e) => setInviteEmail(e.target.value)}
            required
          />
        </Field>
        {INVITE_EMAIL_RE.test(normalizeInviteEmail(inviteEmail)) && (
          <a
            className="inline-flex items-center gap-1.5 min-h-[48px] text-primary text-[13.5px] font-semibold mb-3 -mt-1"
            href={`mailto:${normalizeInviteEmail(inviteEmail)}?subject=${encodeURIComponent(
              t('settings.inviteEmailSubject'),
            )}&body=${encodeURIComponent(
              t('settings.inviteEmailBody'),
            )}`}
          >
            <Mail size={18} />
            {t('settings.notifyByEmail')}
          </a>
        )}
        <div className="mb-3">
          <div className="text-[13.5px] text-muted font-semibold mb-2">{t('settings.assistantPermsLabel')}</div>
          <p className="text-muted text-[12.5px] mb-2 mt-0">{t('settings.assistantPermsHint')}</p>
          <PermChips
            value={emailPerms}
            onToggle={(key) => setEmailPerms((p) => ({ ...p, [key]: !p[key] }))}
          />
        </div>
        {emailInviteMsg && (
          <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-3 mt-0">{emailInviteMsg}</p>
        )}
        <Button full type="submit" disabled={inviteByEmail.isPending || teamLimit?.atLimit === true}>
          <Send size={18} />
          {inviteByEmail.isPending ? t('settings.creatingInvite') : t('settings.sendInvite')}
        </Button>
      </form>
      </div>

      {pendingInvites.length > 0 && (
        <div className="mb-4">
          <div className="text-[13.5px] text-muted font-semibold mb-2">
            {t('settings.pendingInvitesTitle', { count: pendingInvites.length })}
          </div>
          {pendingInvites.map((inv) => {
            const invPerms = (inv.permissions ?? {}) as Record<string, unknown>
            return (
              <div key={inv.id} className="border border-border rounded-xl p-3 mb-2">
                <div className="flex items-center gap-2 mb-1">
                  <span className="font-bold text-[15px] flex-1 min-w-0 break-all" dir="ltr" style={{ textAlign: 'start' }}>
                    {inv.invited_email}
                  </span>
                  <span className="text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                    {t('settings.pendingBadge')}
                  </span>
                </div>
                <div className="flex flex-wrap gap-1.5 mb-2">
                  {Object.keys(PERMISSION_LABELS)
                    .filter((key) => invPerms[key] === true)
                    .map((key) => (
                      <span
                        key={key}
                        className="px-2 py-1 rounded-full border border-border bg-soft text-[12px] font-semibold"
                      >
                        {PERMISSION_LABELS[key]}
                      </span>
                    ))}
                </div>
                {confirmCancelId === inv.id ? (
                  <div className="flex gap-2">
                    <Button
                      variant="danger"
                      className="flex-1 min-h-[48px] text-[13.5px]"
                      disabled={cancelInvite.isPending}
                      onClick={() =>
                        cancelInvite.mutate(inv.id, {
                          onSuccess: () => setConfirmCancelId(null),
                          onError: () => toast(t('settings.cancelInviteFailedToast'), 'error'),
                        })
                      }
                    >
                      {t('settings.confirmCancelInvite')}
                    </Button>
                    <Button
                      variant="ghost"
                      className="flex-1 min-h-[48px] text-[13.5px]"
                      onClick={() => setConfirmCancelId(null)}
                    >
                      {t('settings.undo')}
                    </Button>
                  </div>
                ) : (
                  <Button
                    variant="ghost"
                    className="min-h-[48px] text-[13.5px] text-bad-text"
                    onClick={() => setConfirmCancelId(inv.id)}
                  >
                    {t('settings.cancelInvite')}
                  </Button>
                )}
              </div>
            )
          })}
        </div>
      )}

      <div className="border border-border rounded-2xl p-3 mb-4">
        <div className="flex items-center gap-2 mb-3">
          <AtSign size={20} className="text-primary shrink-0" />
          <span className="font-bold text-[15px]">{t('settings.addByIdTitle')}</span>
        </div>
      <form noValidate onSubmit={handleInvite}>
        {/* مبدّل طريقة الإضافة (بند المالك 24): يوزرنيم أو رقم تليفون —
            الحلّ داخلي في الحالتين والـUUID لا يظهر أبداً */}
        <div className="flex gap-1 bg-soft rounded-full p-1 mb-3" role="tablist" aria-label={t('settings.addByIdTitle')}>
          {(
            [
              { key: 'handle', label: t('settings.addMethodHandle') },
              { key: 'phone', label: t('settings.addMethodPhone') },
            ] as { key: 'handle' | 'phone'; label: string }[]
          ).map((m) => (
            <button
              key={m.key}
              type="button"
              role="tab"
              aria-selected={addMethod === m.key}
              onClick={() => setAddMethod(m.key)}
              className={`flex-1 rounded-full min-h-[40px] text-[13.5px] font-bold border-0 cursor-pointer ${
                addMethod === m.key ? 'bg-card text-primary shadow-card' : 'bg-transparent text-muted'
              }`}
            >
              {m.label}
            </button>
          ))}
        </div>
        <Field
          label={
            addMethod === 'phone'
              ? t('settings.assistantPhoneLabel')
              : t('settings.assistantIdLabel')
          }
        >
          <TextInput
            dir="ltr"
            type={addMethod === 'phone' ? 'tel' : 'text'}
            placeholder={
              addMethod === 'phone'
                ? t('settings.assistantPhonePlaceholder')
                : t('settings.assistantHandlePlaceholder')
            }
            value={assistantId}
            onChange={(e) => setAssistantId(e.target.value)}
            required
          />
        </Field>
        <div className="mb-3">
          <div className="text-[13.5px] text-muted font-semibold mb-2">{t('settings.assistantPermsLabel')}</div>
          <p className="text-muted text-[12.5px] mb-2 mt-0">{t('settings.assistantPermsHint')}</p>
          <PermChips
            value={perms}
            onToggle={(key) => setPerms((p) => ({ ...p, [key]: !p[key] }))}
          />
        </div>
        {inviteMsg && (
          <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-3 mt-0">{inviteMsg}</p>
        )}
        <Button full type="submit" disabled={invite.isPending || inviteResolving || teamLimit?.atLimit === true}>
          <UserPlus size={18} />
          {invite.isPending || inviteResolving ? t('settings.adding') : t('settings.addAssistant')}
        </Button>
      </form>
      </div>

      <div className="text-[13.5px] text-muted font-semibold mb-2">{t('settings.teamMembersTitle')}</div>
      {membersQ.isPending ? (
        <LoadingState label={t('settings.loadingTeam')} />
      ) : membersQ.isError ? (
        <ErrorState
          message={membersQ.error instanceof Error ? membersQ.error.message : t('common.unknownError')}
          onRetry={() => void invalidatePrefixes(qc, [TEAM_KEY])}
        />
      ) : teamMembers.length === 0 ? (
        <EmptyState icon={Handshake} title={t('settings.teamEmptyTitle')} hint={t('settings.teamEmptyHint')} />
      ) : (
        teamMembers.map((m) => {
          const memberPerms = (m.permissions ?? {}) as Record<string, unknown>
          return (
            <div key={m.id} className="border border-border rounded-xl p-3 mb-2">
              {/* هوية العضو (بند المالك 23): الاسم الحقيقي + اليوزرنيم
                  من دليل 0108 — والـID ما بيظهرش في التطبيق أبداً.
                  غياب الدليل يرجع لبريد الدعوة، ثم لوسم «مساعد» العام */}
              {(() => {
                const dir = teamDirectory.get(m.id)
                const displayName = dir?.displayName?.trim() || null
                const handle = dir?.handle?.trim() || null
                return (
                  <div className="flex items-start gap-2 mb-1">
                    <div className="flex-1 min-w-0">
                      <span className="font-bold text-[15px] block truncate">
                        {displayName ??
                          (m.invited_email ? (
                            <>
                              {t('settings.memberAssistantPrefix')}{' '}
                              <span dir="ltr">{m.invited_email}</span>
                            </>
                          ) : (
                            t('settings.memberAssistantPrefix')
                          ))}
                      </span>
                      {handle && (
                        <span dir="ltr" className="block text-muted text-[13px] text-start">
                          @{handle}
                        </span>
                      )}
                    </div>
                    <span className="text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5 shrink-0">
                      {m.status === 'active' ? t('settings.statusActive') : m.status === 'invited' ? t('settings.statusInvited') : t('settings.statusSuspended')}
                    </span>
                  </div>
                )
              })()}
              <div className="mb-2">
                <PermChips
                  value={Object.fromEntries(
                    Object.keys(PERMISSION_LABELS).map((k) => [k, memberPerms[k] === true]),
                  )}
                  onToggle={(key) => toggleMemberPerm(m, key)}
                  disabled={updatePerms.isPending || m.status === 'suspended'}
                  note={false}
                />
              </div>
              {/* إيقاف/تفعيل/إزالة العضو (T21 — 3A-896 + بند المالك 23):
                  الإجراءات أزرار أيقونات بمسافة واضحة ووسم صوتي لكل زر،
                  والتأكيدات المضمّنة النصية بتظهر مكان صف الأيقونات عند
                  تسليحها. الإيقاف يقطع الوصول خادمياً فوراً؛ والموقوف
                  يبقى يشغل مقعداً في حدّ الفريق لأنه قابل للتفعيل. */}
              {confirmSuspendId === m.id ? (
                <div className="flex gap-2">
                  <Button
                    className="flex-1 min-h-[48px] text-[13.5px]"
                    disabled={suspendMember.isPending}
                    onClick={() =>
                      suspendMember.mutate(m.id, {
                        onSuccess: () => setConfirmSuspendId(null),
                        onError: () => toast(t('settings.suspendMemberFailedToast'), 'error'),
                      })
                    }
                  >
                    {t('settings.confirmSuspendMember')}
                  </Button>
                  <Button
                    variant="ghost"
                    className="flex-1 min-h-[48px] text-[13.5px]"
                    onClick={() => setConfirmSuspendId(null)}
                  >
                    {t('settings.cancel')}
                  </Button>
                </div>
              ) : confirmRemoveId === m.id ? (
                <div className="flex gap-2">
                  <Button
                    variant="danger"
                    className="flex-1 min-h-[48px] text-[13.5px]"
                    disabled={removeMember.isPending}
                    onClick={() =>
                      removeMember.mutate(m.id, {
                        onSuccess: () => setConfirmRemoveId(null),
                        onError: () => toast(t('settings.removeMemberFailedToast'), 'error'),
                      })
                    }
                  >
                    {t('settings.confirmRemoveMember')}
                  </Button>
                  <Button
                    variant="ghost"
                    className="flex-1 min-h-[48px] text-[13.5px]"
                    onClick={() => setConfirmRemoveId(null)}
                  >
                    {t('settings.cancel')}
                  </Button>
                </div>
              ) : (
                <div className="flex items-center gap-3">
                  {m.status === 'active' && (
                    <MemberIconAction
                      icon={PauseCircle}
                      label={t('settings.suspendMember')}
                      onClick={() => setConfirmSuspendId(m.id)}
                    />
                  )}
                  {m.status === 'suspended' && (
                    <MemberIconAction
                      icon={RotateCcw}
                      label={t('settings.reactivateMember')}
                      disabled={reactivateMember.isPending}
                      onClick={() =>
                        reactivateMember.mutate(m.id, {
                          onError: () => toast(t('settings.reactivateMemberFailedToast'), 'error'),
                        })
                      }
                    />
                  )}
                  <MemberIconAction
                    icon={Trash2}
                    danger
                    label={t('settings.removeFromTeam')}
                    onClick={() => setConfirmRemoveId(m.id)}
                  />
                </div>
              )}
            </div>
          )
        })
      )}
    </>
  )
}

/**
 * زر إجراء عضو بأيقونة (بند المالك 23): ‏48px لمساً، وسم صوتي
 * وتلميح بنفس نص الإجراء — الأيقونة وحدها في الواجهة، والاسم
 * الكامل متاح لقارئ الشاشة وعند التمرير/الضغط المطوّل.
 */
function MemberIconAction({
  icon: Icon,
  label,
  onClick,
  disabled = false,
  danger = false,
}: {
  icon: LucideIcon
  label: string
  onClick: () => void
  disabled?: boolean
  danger?: boolean
}) {
  return (
    <button
      type="button"
      aria-label={label}
      title={label}
      disabled={disabled}
      onClick={onClick}
      className={`inline-flex items-center justify-center w-12 h-12 rounded-full border border-border bg-card cursor-pointer disabled:opacity-50 ${
        danger ? 'text-bad-text' : 'text-muted'
      }`}
    >
      <Icon size={20} />
    </button>
  )
}
