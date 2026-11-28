import { useState, type FormEvent } from 'react'
import { Palette } from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { useTheme } from '../../../hooks/useTheme'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import { BrandSection } from '../sections/BrandSection'
import {
  useRemoveBrandLogo,
  useTeacherSettings,
  useUpdateTeacherSettings,
  useUploadBrandLogo,
} from '../hooks'
import { useManagedCentre } from '../useManagedCentre'
import { buildSettingsPayload } from './payload'

/**
 * صفحة «هوية السنتر» (MR-D28): الهوية البيضاء (Phase 3 خطوة 1،
 * migration ‏0008) — للمالك فقط عملياً (teacher_settings بلا سياسة
 * مساعد أصلاً). الاسم والشعار ولون اللهجة يظهرون على كارت الطالب
 * والإيصالات وأوراق الامتحان وبوابة ولي الأمر — وغياب أي عنصر
 * يسقط للافتراضي.
 */
export function BrandPage() {
  const { teacher, managedCentre, managedCentreId } = useManagedCentre()
  const theme = useTheme()
  const settingsQ = useTeacherSettings(managedCentreId || undefined, Boolean(managedCentre))
  const updateSettings = useUpdateTeacherSettings(managedCentreId)
  // brandAccent بحالة undefined = «لسه مالمستهاش» فيسقط لقيمة القاعدة،
  // وnull الصريح = إعادة تعيين.
  const [brandName, setBrandName] = useState<string | null>(null)
  const [brandAccent, setBrandAccent] = useState<string | null | undefined>(undefined)
  const [brandMsg, setBrandMsg] = useState<string | null>(null)
  const [confirmLogoRemove, setConfirmLogoRemove] = useState(false)
  const uploadLogo = useUploadBrandLogo(managedCentreId)
  const removeLogo = useRemoveBrandLogo(managedCentreId)

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const settingsRow = settingsQ.data ?? null
  const settingsPayload = () =>
    buildSettingsPayload(settingsRow, theme.mode, { brandName, brandAccent })

  // حفظ هوية السنتر (الاسم + اللهجة) — الشعار له إجراء فوري منفصل تحت
  const handleBrandSave = (e: FormEvent) => {
    e.preventDefault()
    setBrandMsg(null)
    updateSettings.mutate(settingsPayload(), {
      onSuccess: () => setBrandMsg(t('settings.brandSaved')),
      onError: (err) =>
        setBrandMsg(err instanceof Error ? err.message : t('settings.brandSaveFailed')),
    })
  }

  const handleLogoFile = (file: File | null) => {
    if (!file) return
    setBrandMsg(null)
    setConfirmLogoRemove(false)
    uploadLogo.mutate(file, {
      onSuccess: () => setBrandMsg(t('settings.logoUploaded')),
      onError: (err) =>
        setBrandMsg(err instanceof Error ? err.message : t('settings.logoUploadFailed')),
    })
  }

  const handleLogoRemove = () => {
    setBrandMsg(null)
    removeLogo.mutate(undefined, {
      onSuccess: () => {
        setConfirmLogoRemove(false)
        setBrandMsg(t('settings.logoRemoved'))
      },
      onError: (err) =>
        setBrandMsg(err instanceof Error ? err.message : t('settings.logoRemoveFailed')),
    })
  }

  return (
    <SettingsSubPage title={t('settings.sectionBrand')} icon={Palette}>
      {managedCentre && (
        <BrandSection
          settingsQ={settingsQ}
          settingsRow={settingsRow}
          brandName={brandName}
          setBrandName={setBrandName}
          brandAccent={brandAccent}
          setBrandAccent={setBrandAccent}
          brandMsg={brandMsg}
          confirmLogoRemove={confirmLogoRemove}
          setConfirmLogoRemove={setConfirmLogoRemove}
          uploadLogo={uploadLogo}
          removeLogo={removeLogo}
          handleBrandSave={handleBrandSave}
          handleLogoFile={handleLogoFile}
          handleLogoRemove={handleLogoRemove}
          updateSettings={updateSettings}
        />
      )}
    </SettingsSubPage>
  )
}
