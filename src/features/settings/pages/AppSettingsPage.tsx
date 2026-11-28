import { useState, type FormEvent } from 'react'
import { SlidersHorizontal } from 'lucide-react'
import { LoadingState } from '../../../components/ui/states'
import { useTheme, type ThemeMode } from '../../../hooks/useTheme'
import { t } from '../../../i18n'
import { SettingsSubPage } from '../SettingsSubPage'
import { AppSettingsSection } from '../sections/AppSettingsSection'
import { useTeacherSettings, useUpdateTeacherSettings } from '../hooks'
import { useManagedCentre } from '../useManagedCentre'
import { buildSettingsPayload, useDbThemeSync } from './payload'

/** صفحة «إعدادات التطبيق» (MR-D28): كل أعمدة teacher_settings القابلة للتحرير (الخطوة 10) */
export function AppSettingsPage() {
  const { teacher, managedCentre, managedCentreId } = useManagedCentre()
  const theme = useTheme()
  const settingsQ = useTeacherSettings(managedCentreId || undefined, Boolean(managedCentre))
  const updateSettings = useUpdateTeacherSettings(managedCentreId)
  const [waTpl, setWaTpl] = useState<string | null>(null)
  const [centerShare, setCenterShare] = useState<string | null>(null)
  const [reminder, setReminder] = useState<number | null>(null)
  const [settingsMsg, setSettingsMsg] = useState<string | null>(null)

  useDbThemeSync(settingsQ.data?.theme)

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const settingsRow = settingsQ.data ?? null
  const settingsPayload = () =>
    buildSettingsPayload(settingsRow, theme.mode, { waTpl, centerShare, reminder })

  const handleSettingsSave = (e: FormEvent) => {
    e.preventDefault()
    setSettingsMsg(null)
    const payload = settingsPayload()
    if (
      !Number.isFinite(payload.center_share_percent) ||
      payload.center_share_percent < 0 ||
      payload.center_share_percent > 100
    ) {
      setSettingsMsg(t('settings.centreShareInvalid'))
      return
    }
    if (!payload.whatsapp_template.trim()) {
      setSettingsMsg(t('settings.waTemplateEmpty'))
      return
    }
    updateSettings.mutate(payload, {
      onSuccess: () => setSettingsMsg(t('settings.settingsSaved')),
      onError: (err) =>
        setSettingsMsg(err instanceof Error ? err.message : t('settings.settingsSaveFailed')),
    })
  }

  // اختيار المظهر يطبّق فوراً عبر خطاف الثيم ويُحفظ في القاعدة معه
  const handleThemePick = (mode: ThemeMode) => {
    theme.setMode(mode)
    if (!managedCentre) return
    setSettingsMsg(null)
    updateSettings.mutate(buildSettingsPayload(settingsRow, theme.mode, { waTpl, centerShare, reminder }, { theme: mode }), {
      onError: (err) =>
        setSettingsMsg(err instanceof Error ? err.message : t('settings.themeSaveFailed')),
    })
  }

  return (
    <SettingsSubPage title={t('settings.sectionApp')} icon={SlidersHorizontal}>
      {managedCentre && (
        <AppSettingsSection
          settingsQ={settingsQ}
          settingsRow={settingsRow}
          waTpl={waTpl}
          setWaTpl={setWaTpl}
          centerShare={centerShare}
          setCenterShare={setCenterShare}
          reminder={reminder}
          setReminder={setReminder}
          theme={theme}
          handleThemePick={handleThemePick}
          settingsMsg={settingsMsg}
          handleSettingsSave={handleSettingsSave}
          updateSettings={updateSettings}
        />
      )}
    </SettingsSubPage>
  )
}
