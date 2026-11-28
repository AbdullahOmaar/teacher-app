import { useState, type FormEvent } from 'react'
import { GraduationCap } from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { useUpdateOwnProfile } from '../../auth/hooks'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import { ProfileSection } from '../sections/ProfileSection'
import { useManagedCentre } from '../useManagedCentre'

/** صفحة «ملف المدرس» (MR-D28): بيانات السنتر المُدار (الاسم/الموبايل/الصورة) */
export function ProfilePage() {
  const { teacher, managedCentre, managedCentreId } = useManagedCentre()
  const updateProfile = useUpdateOwnProfile(managedCentreId)
  const [profileName, setProfileName] = useState<string | null>(null)
  const [profilePhone, setProfilePhone] = useState<string | null>(null)
  const [profileAvatar, setProfileAvatar] = useState<string | null>(null)
  const [profileMsg, setProfileMsg] = useState<string | null>(null)

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const handleProfileSave = (e: FormEvent) => {
    e.preventDefault()
    if (!managedCentre) return
    setProfileMsg(null)
    // النموذج noValidate (3A-911): الفحص هنا بالعربية وبنفس رسالة سطر الحالة
    if (!(profileName ?? managedCentre.display_name).trim()) {
      setProfileMsg(t('settings.teacherNameRequired'))
      return
    }
    updateProfile.mutate(
      {
        display_name: (profileName ?? managedCentre.display_name).trim(),
        phone: (profilePhone ?? managedCentre.phone ?? '').trim() || null,
        avatar_url: (profileAvatar ?? managedCentre.avatar_url ?? '').trim() || null,
      },
      {
        onSuccess: () => setProfileMsg(t('settings.profileSaved')),
        onError: (err) =>
          setProfileMsg(err instanceof Error ? err.message : t('settings.profileSaveFailed')),
      },
    )
  }

  return (
    <SettingsSubPage title={t('settings.sectionProfile')} icon={GraduationCap}>
      {managedCentre && (
        <ProfileSection
          managedCentre={managedCentre}
          profileMsg={profileMsg}
          profileName={profileName}
          profilePhone={profilePhone}
          profileAvatar={profileAvatar}
          setProfileName={setProfileName}
          setProfilePhone={setProfilePhone}
          setProfileAvatar={setProfileAvatar}
          handleProfileSave={handleProfileSave}
          updateProfile={updateProfile}
        />
      )}
    </SettingsSubPage>
  )
}
