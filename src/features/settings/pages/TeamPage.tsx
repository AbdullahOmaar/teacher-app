import { useState, type FormEvent } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Handshake } from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { OwnerOnlyCard } from '../../../components/OwnerOnlyCard'
import { useToast } from '../../../components/ui/toast'
import { useAuth } from '../../../lib/useAuth'
import {
  ASSISTANT_DEFAULT_PERMISSIONS,
  INVITE_EMAIL_RE,
  PERMISSION_LABELS,
  findAccountByHandle,
  findAccountByPhone,
  isValidEgPhone,
  normalizeInviteEmail,
  type FoundAccount,
} from '../../auth/api'
import { isValidHandle, normalizeHandleInput } from '../../../lib/handle'
import {
  useCancelTeamInvite,
  useInviteAssistant,
  useInviteAssistantByEmail,
  useReactivateTeamMember,
  useRemoveTeamMember,
  useSuspendTeamMember,
  useTeamDirectory,
  useTeamMembers,
  useUpdateMemberPermissions,
} from '../../auth/hooks'
import type { TeacherMemberRow } from '../../../types/database'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import type { TeamDirectoryEntry } from '../../auth/api'

/** خريطة دليل فاضية ثابتة الهوية — قبل وصول دليل 0108 أو عند غيابه */
const EMPTY_DIRECTORY = new Map<string, TeamDirectoryEntry>()
import { TeamSection } from '../sections/TeamSection'
import { fetchTeamLimitState, type TeamLimitState } from '../teamLimits'
import { useManagedCentre } from '../useManagedCentre'

/** صفحة «فريق العمل» (MR-D28): فريق المساعدين عبر teacher_members — للمالك في مساحته فقط */
export function TeamPage() {
  const { user } = useAuth()
  const toast = useToast()
  const { teacher, ownTeacher, activeCentreId, isOwnerWorkspace } = useManagedCentre()

  const ownId = user?.id ?? ''
  // فريق السنتر النشط عند العمل مالكاً (0016: لكل سنتر فريقه)، وإلا فريق
  // السنتر الأساسي (الصفحة لا تظهر إلا في مساحة مالك أصلاً)
  const teamTeacherId = isOwnerWorkspace && activeCentreId ? activeCentreId : ownId
  const membersQ = useTeamMembers(teamTeacherId || undefined, Boolean(ownTeacher))
  const directoryQ = useTeamDirectory(teamTeacherId || undefined, Boolean(ownTeacher))
  const invite = useInviteAssistant(teamTeacherId)
  const inviteByEmail = useInviteAssistantByEmail(teamTeacherId)
  const cancelInvite = useCancelTeamInvite(teamTeacherId)
  const updatePerms = useUpdateMemberPermissions(teamTeacherId)
  const removeMember = useRemoveTeamMember(teamTeacherId)
  const suspendMember = useSuspendTeamMember(teamTeacherId)
  const reactivateMember = useReactivateTeamMember(teamTeacherId)
  // حالة حدّ الفريق (T21 — 3A-896): الاستحقاقات الفعّالة + المقاعد
  // المشغولة. المفتاح يشمل العدد فيُعاد الجلب مع كل تغيير في الفريق؛
  // وnull تعني الحدّ غير معروف (0059 غير مطبّقة) فيُخفى السطر ويُتخطى
  // الفحص المسبق — والتريجر 0064 يبقى الضمان الصلب عند التطبيق.
  const teamUsedCount = membersQ.data?.length ?? 0
  const teamLimitQ = useQuery<TeamLimitState | null>({
    queryKey: ['team', 'limit', teamTeacherId, teamUsedCount],
    enabled: Boolean(teamTeacherId) && Boolean(ownTeacher),
    queryFn: () => fetchTeamLimitState(teamTeacherId, teamUsedCount),
  })
  const teamLimit = teamLimitQ.data ?? null
  const [assistantId, setAssistantId] = useState('')
  const [inviteEmail, setInviteEmail] = useState('')
  const [perms, setPerms] = useState<Record<string, boolean>>({ ...ASSISTANT_DEFAULT_PERMISSIONS })
  const [emailPerms, setEmailPerms] = useState<Record<string, boolean>>({ ...ASSISTANT_DEFAULT_PERMISSIONS })
  const [inviteMsg, setInviteMsg] = useState<string | null>(null)
  const [resolvingHandle, setResolvingHandle] = useState(false)
  /** طريقة إضافة العضو الموجود (بند المالك 24): يوزرنيم أو تليفون */
  const [addMethod, setAddMethod] = useState<'handle' | 'phone'>('handle')
  const [emailInviteMsg, setEmailInviteMsg] = useState<string | null>(null)
  const [confirmRemoveId, setConfirmRemoveId] = useState<string | null>(null)
  const [confirmCancelId, setConfirmCancelId] = useState<string | null>(null)
  const [confirmSuspendId, setConfirmSuspendId] = useState<string | null>(null)

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />
  if (!(ownTeacher && isOwnerWorkspace)) {
    return (
      <OwnerOnlyCard title={t('settings.subOwnerOnlyTitle')} body={t('settings.subOwnerOnlyBody')} />
    )
  }

  // صفوف الفريق: أعضاء مربوطون بحساب فعلياً + دعوات بريد معلّقة (بلا حساب بعد)
  const teamRows = membersQ.data ?? []
  const teamMembers = teamRows.filter((m) => m.user_id != null)
  const pendingInvites = teamRows.filter((m) => m.user_id == null && m.status === 'invited')

  // الإضافة باسم المستخدم (بند مالك 2026-12-01 — 0104): «معرّف حسابي»
  // هو الـ@handle نفسه؛ النموذج يقبل الاسم (بـ@ أو من غيرها) ويحلّه
  // لحساب صاحبه عبر find_account_by_handle ثم يضيف بالمسار القائم
  // نفسه (inviteAssistant وفحص الوجود فيه كما هما).
  const handleInvite = (e: FormEvent) => {
    e.preventDefault()
    setInviteMsg(null)
    // الفحص المسبق الودود (T21 — 3A-896): عند بلوغ الحدّ نرفض هنا
    // برسالة عربية واضحة؛ والتريجر 0064 هو الضمان الصلب خادمياً.
    if (teamLimit?.atLimit) {
      setInviteMsg(t('settings.teamLimitReached', { limit: teamLimit.limit ?? 0 }))
      return
    }
    const typed = assistantId.trim()
    // طريقة الحلّ (بند المالك 24): يوزرنيم (0104) أو رقم تليفون
    // (0109) — والحلّ داخلي بالكامل في الحالتين، الـUUID لا يظهر
    // للمستخدم أبداً؛ الذيل (فحص النفس + الدعوة) مشترك.
    let resolve: () => Promise<FoundAccount | null>
    let unavailableMsg: string
    let notFoundMsg: string
    if (addMethod === 'phone') {
      if (!isValidEgPhone(typed)) {
        setInviteMsg(t('settings.inviteInvalidPhone'))
        return
      }
      resolve = () => findAccountByPhone(typed)
      unavailableMsg = t('settings.invitePhoneUnavailable')
      notFoundMsg = t('settings.invitePhoneNotFound')
    } else {
      const handle = normalizeHandleInput(typed.startsWith('@') ? typed.slice(1) : typed)
      if (!isValidHandle(handle)) {
        setInviteMsg(t('settings.inviteInvalidId'))
        return
      }
      resolve = () => findAccountByHandle(handle)
      unavailableMsg = t('settings.inviteHandleUnavailable')
      notFoundMsg = t('settings.inviteHandleNotFound')
    }
    setResolvingHandle(true)
    void resolve()
      .then((res) => {
        if (!res) {
          setInviteMsg(unavailableMsg)
          return
        }
        if (!res.found || !res.accountId) {
          setInviteMsg(notFoundMsg)
          return
        }
        if (res.accountId === ownId) {
          setInviteMsg(t('settings.inviteOwnId'))
          return
        }
        invite.mutate(
          { assistantUserId: res.accountId, permissions: perms },
          {
            onSuccess: () => {
              setAssistantId('')
              setInviteMsg(t('settings.inviteAdded'))
            },
            onError: (err) =>
              setInviteMsg(err instanceof Error ? err.message : t('settings.inviteAddFailed')),
          },
        )
      })
      .catch(() => setInviteMsg(t('settings.inviteAddFailed')))
      .finally(() => setResolvingHandle(false))
  }

  const handleEmailInvite = (e: FormEvent) => {
    e.preventDefault()
    setEmailInviteMsg(null)
    if (teamLimit?.atLimit) {
      setEmailInviteMsg(t('settings.teamLimitReached', { limit: teamLimit.limit ?? 0 }))
      return
    }
    const email = normalizeInviteEmail(inviteEmail)
    if (!INVITE_EMAIL_RE.test(email)) {
      setEmailInviteMsg(t('settings.emailInviteInvalid'))
      return
    }
    if (user?.email && email === normalizeInviteEmail(user.email)) {
      setEmailInviteMsg(t('settings.emailInviteOwn'))
      return
    }
    inviteByEmail.mutate(
      { email, permissions: emailPerms },
      {
        onSuccess: () => {
          setInviteEmail('')
          setEmailInviteMsg(t('settings.emailInviteCreated'))
        },
        onError: (err) =>
          setEmailInviteMsg(err instanceof Error ? err.message : t('settings.emailInviteFailed')),
      },
    )
  }

  const toggleMemberPerm = (member: TeacherMemberRow, key: string) => {
    const current = (member.permissions ?? {}) as Record<string, unknown>
    const next: Record<string, boolean> = {}
    for (const k of Object.keys(PERMISSION_LABELS)) {
      next[k] = current[k] === true
    }
    next[key] = !next[key]
    updatePerms.mutate(
      { memberId: member.id, permissions: next },
      { onError: () => toast(t('settings.permSaveFailedToast'), 'error') },
    )
  }

  return (
    <SettingsSubPage title={t('settings.sectionTeam')} icon={Handshake}>
      <TeamSection
        teamMembers={teamMembers}
        teamDirectory={directoryQ.data ?? EMPTY_DIRECTORY}
        pendingInvites={pendingInvites}
        membersQ={membersQ}
        inviteMsg={inviteMsg}
        emailInviteMsg={emailInviteMsg}
        assistantId={assistantId}
        setAssistantId={setAssistantId}
        inviteEmail={inviteEmail}
        setInviteEmail={setInviteEmail}
        perms={perms}
        setPerms={setPerms}
        emailPerms={emailPerms}
        setEmailPerms={setEmailPerms}
        confirmRemoveId={confirmRemoveId}
        setConfirmRemoveId={setConfirmRemoveId}
        confirmCancelId={confirmCancelId}
        setConfirmCancelId={setConfirmCancelId}
        confirmSuspendId={confirmSuspendId}
        setConfirmSuspendId={setConfirmSuspendId}
        teamLimit={teamLimit}
        suspendMember={suspendMember}
        reactivateMember={reactivateMember}
        handleInvite={handleInvite}
        handleEmailInvite={handleEmailInvite}
        invite={invite}
        inviteResolving={resolvingHandle}
        addMethod={addMethod}
        setAddMethod={setAddMethod}
        inviteByEmail={inviteByEmail}
        cancelInvite={cancelInvite}
        removeMember={removeMember}
        updatePerms={updatePerms}
        toggleMemberPerm={toggleMemberPerm}
      />
    </SettingsSubPage>
  )
}
