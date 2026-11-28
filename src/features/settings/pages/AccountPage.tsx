import { useState } from 'react'
import { UserRound } from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { useAuth } from '../../../lib/useAuth'
import { useCurrentTeacher } from '../../../hooks/useCurrentTeacher'
import { copyText } from '../../../lib/clipboard'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import { AccountSection } from '../sections/AccountSection'
import { useManagedCentre } from '../useManagedCentre'

/** صفحة «حسابي» (MR-D28): البريد + معرّف الحساب + الدور — كانت قسماً مطوياً في الصفحة المجمّعة */
export function AccountPage() {
  const { user } = useAuth()
  const teacher = useCurrentTeacher()
  const { managedCentre } = useManagedCentre()
  const [copied, setCopied] = useState(false)

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const ownId = user?.id ?? ''
  const copyMyId = async () => {
    if (await copyText(ownId)) {
      setCopied(true)
      setTimeout(() => setCopied(false), 2000)
    } else {
      setCopied(false)
    }
  }

  return (
    <SettingsSubPage title={t('settings.sectionAccount')} icon={UserRound}>
      <AccountSection
        user={user}
        ownId={ownId}
        copied={copied}
        copyMyId={copyMyId}
        role={teacher.role}
        handle={managedCentre?.handle ?? null}
      />
    </SettingsSubPage>
  )
}
