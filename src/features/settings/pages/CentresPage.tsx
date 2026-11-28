import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQueryClient } from '@tanstack/react-query'
import { FolderCog } from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { useAuth } from '../../../lib/useAuth'
import { invalidatePrefixes } from '../../../lib/invalidate'
import { setActiveTeacherId } from '../../../lib/activeTeacher'
import { useCreateCentre } from '../../auth/hooks'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import { CentresSection } from '../sections/CentresSection'
import { useManagedCentre } from '../useManagedCentre'

/**
 * صفحة «السناتر ومساحات العمل» (MR-D28): مبدّل السنتر (0016) — كل
 * سناترك المملوكة (مالك) + عضوياتك عند مدرسين آخرين (مساعد)، وإنشاء
 * سنتر جديد. بيانات وهوية وإعدادات كل سنتر منفصلة تماماً بـ teacher_id.
 */
export function CentresPage() {
  const { user } = useAuth()
  const navigate = useNavigate()
  const qc = useQueryClient()
  const { teacher, ownTeachers, memberships, activeCentreId } = useManagedCentre()
  const ownId = user?.id ?? ''
  const createCentre = useCreateCentre(ownId)
  const [newCentreName, setNewCentreName] = useState('')
  const [centreMsg, setCentreMsg] = useState<string | null>(null)

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const switchWorkspace = (teacherId: string | null) => {
    setActiveTeacherId(teacherId)
    void invalidatePrefixes(qc, ['current-teacher'])
    navigate('/')
  }

  // إنشاء سنتر جديد (0016) — عند النجاح ننتقل إليه فوراً
  const handleCreateCentre = (e: FormEvent) => {
    e.preventDefault()
    const name = newCentreName.trim()
    if (!name) return
    setCentreMsg(null)
    createCentre.mutate(name, {
      onSuccess: (centre) => {
        setNewCentreName('')
        switchWorkspace(centre.id)
      },
      onError: (err) =>
        setCentreMsg(err instanceof Error ? err.message : t('settings.createCentreFailed')),
    })
  }

  return (
    <SettingsSubPage title={t('settings.sectionCentres')} icon={FolderCog}>
      <CentresSection
        ownTeachers={ownTeachers}
        memberships={memberships}
        activeCentreId={activeCentreId}
        switchWorkspace={switchWorkspace}
        user={user}
        newCentreName={newCentreName}
        setNewCentreName={setNewCentreName}
        centreMsg={centreMsg}
        handleCreateCentre={handleCreateCentre}
        createCentre={createCentre}
      />
    </SettingsSubPage>
  )
}
