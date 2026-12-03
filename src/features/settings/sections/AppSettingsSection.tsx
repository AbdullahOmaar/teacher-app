import { useRef, type Dispatch, type FormEvent, type SetStateAction } from 'react'
import { Link } from 'react-router-dom'
import { Save } from 'lucide-react'
import { Button } from '../../../components/ui/Button'
import { Chip, Field, TextInput } from '../../../components/ui/form'
import { ErrorState, LoadingState } from '../../../components/ui/states'
import type { ThemeMode, useTheme } from '../../../hooks/useTheme'
import type { Locale } from '../../../hooks/useLocale'
import { LANGUAGE_SWITCH_VISIBLE } from '../../../lib/languageSwitch'
import type { TeacherSettingsRow } from '../../../types/database'
import { DEFAULT_WA_TEMPLATE, RECEIPT_TEMPLATE_KEYS } from '../../invoices/api'
import { formatDateLabel } from '../../schedule/api'
import { REMINDER_OPTIONS, THEME_MODES } from '../api'
import { TemplateTextEditor, type TemplateTextEditorHandle } from '../TemplateTextEditor'
import type { useTeacherSettings, useUpdateTeacherSettings } from '../hooks'
import { t } from '../../../i18n'

/** محتوى قسم «إعدادات التطبيق» — نموذج teacher_settings كاملاً */
export function AppSettingsSection({
  settingsQ,
  settingsRow,
  waTpl,
  setWaTpl,
  centerShare,
  setCenterShare,
  reminder,
  setReminder,
  theme,
  handleThemePick,
  locale,
  handleLocalePick,
  settingsMsg,
  handleSettingsSave,
  updateSettings,
}: {
  settingsQ: ReturnType<typeof useTeacherSettings>
  settingsRow: TeacherSettingsRow | null
  waTpl: string | null
  setWaTpl: Dispatch<SetStateAction<string | null>>
  centerShare: string | null
  setCenterShare: Dispatch<SetStateAction<string | null>>
  reminder: number | null
  setReminder: Dispatch<SetStateAction<number | null>>
  theme: ReturnType<typeof useTheme>
  handleThemePick: (mode: ThemeMode) => void
  locale: Locale
  handleLocalePick: (next: Locale) => void
  settingsMsg: string | null
  handleSettingsSave: (e: FormEvent) => void
  updateSettings: ReturnType<typeof useUpdateTeacherSettings>
}) {
  // (ملاحظات المالك 2026-11-28 — بند ٣): منتقي مفاتيح القالب — ضغطة
  // أي شريحة بتدرج متغيرها عند مؤشر المحرر وترجّع التركيز إليه.
  // (إصلاح المالك 2026-12-03): المحرر بقى بيعرض المتغيرات شرائحَ
  // موسومة بالعربية زي شرائح المنتقي بالظبط — والمفاتيح الخام ما
  // بتظهرش في أي موضع مرئي (ولا جوه النص ولا على الشرائح نفسها).
  const tplEditorRef = useRef<TemplateTextEditorHandle | null>(null)
  const insertKey = (key: string) => {
    tplEditorRef.current?.insertVariable(key)
  }
  return (
    <>
      {settingsQ.isPending ? (
        <LoadingState label={t('settings.loadingSettingsForm')} />
      ) : settingsQ.isError ? (
        <ErrorState
          message={
            settingsQ.error instanceof Error ? settingsQ.error.message : t('common.unknownError')
          }
          onRetry={() => {
            // PAT-1 (3A-377): إعادة محاولة موجّهة للاستعلامات الفاشلة نفسها — إبطال 'settings' كان سيعيد جلب إعداد واتساب وبطاقات أخرى سليمة أيضاً.
            void settingsQ.refetch()
          }}
        />
      ) : (
        <form noValidate onSubmit={handleSettingsSave}>
          <Field label={t('settings.waTemplateLabel')}>
            <TemplateTextEditor
              ref={tplEditorRef}
              ariaLabel={t('settings.waTemplateLabel')}
              value={waTpl ?? settingsRow?.whatsapp_template ?? DEFAULT_WA_TEMPLATE}
              onChange={(raw) => setWaTpl(raw)}
            />
          </Field>
          <div className="text-[12.5px] text-muted mb-1.5 -mt-1">
            {t('settings.waTemplateVarsHint')}
          </div>
          <div className="flex flex-wrap gap-1.5 mb-4">
            {RECEIPT_TEMPLATE_KEYS.map(({ key, labelKey }) => (
              <button
                key={key}
                type="button"
                onClick={() => insertKey(key)}
                className="inline-flex items-center gap-1.5 min-h-[40px] px-3 rounded-full bg-soft text-primary text-[12.5px] font-semibold cursor-pointer border border-transparent active:bg-primary/10"
              >
                {t(labelKey)}
              </button>
            ))}
          </div>

          <Field label={t('settings.centreShareLabel')}>
            <div className="flex items-center gap-2">
              <TextInput
                type="number"
                inputMode="decimal"
                dir="ltr"
                min={0}
                max={100}
                step="0.5"
                className="max-w-[130px] text-center"
                value={
                  centerShare ?? String(Number(settingsRow?.center_share_percent) || 0)
                }
                onChange={(e) => setCenterShare(e.target.value)}
              />
              <span className="text-muted font-bold">%</span>
            </div>
            <p className="text-muted text-[12.5px] mt-1.5 mb-0">{t('settings.centreShareHint')}</p>
          </Field>

          <div className="mb-4">
            <div className="text-[13.5px] text-muted font-semibold mb-2">
              {t('settings.reminderLabel')}
            </div>
            <div className="flex flex-wrap gap-2">
              {REMINDER_OPTIONS.map((opt) => (
                <Chip
                  key={opt.minutes}
                  active={(reminder ?? settingsRow?.reminder_minutes ?? 0) === opt.minutes}
                  onClick={() => setReminder(opt.minutes)}
                >
                  {opt.label}
                </Chip>
              ))}
            </div>
          </div>

          <div className="mb-4">
            <div className="text-[13.5px] text-muted font-semibold mb-2">{t('settings.themeLabel')}</div>
            <div className="flex flex-wrap gap-2">
              {THEME_MODES.map((opt) => (
                <Chip
                  key={opt.code}
                  active={theme.mode === opt.code}
                  onClick={() => handleThemePick(opt.code)}
                >
                  {opt.label}
                </Chip>
              ))}
            </div>
            <p className="text-muted text-[12px] mb-0 mt-2">
              {t('settings.themeHint')}
            </p>
          </div>

          {/* قسم لغة العرض المستقل (MR-D65): بنية كتلة المظهر نفسها
              (تسمية + شرائح + تلميح) — اختيار يطبّق فوراً بلا زر حفظ.
              قرار مالك 2026-12-01: القسم ظاهر في الديمو/التطوير فقط
              ومخفي من بناء الإنتاج (LANGUAGE_SWITCH_VISIBLE) */}
          {LANGUAGE_SWITCH_VISIBLE && (
          <div className="mb-4">
            <div className="text-[13.5px] text-muted font-semibold mb-2">{t('settings.languageLabel')}</div>
            <div className="flex flex-wrap gap-2">
              <Chip active={locale === 'ar'} onClick={() => handleLocalePick('ar')}>
                {t('settings.languageArabic')}
              </Chip>
              <Chip active={locale === 'en'} onClick={() => handleLocalePick('en')}>
                {t('settings.languageEnglish')}
              </Chip>
            </div>
            <p className="text-muted text-[12px] mb-0 mt-2">
              {t('settings.languageHint')}
            </p>
          </div>
          )}

          <div className="text-[13.5px] text-muted mb-3">
            {t('settings.lastExportLabel')}{' '}
            <b className="text-text">
              {settingsRow?.last_export_at
                ? formatDateLabel(settingsRow.last_export_at.slice(0, 10))
                : t('settings.noExportYet')}
            </b>{' '}
            — <Link to="/backup" className="text-primary font-semibold">{t('settings.backup')}</Link>
          </div>

          {settingsMsg && (
            <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-3 mt-0">{settingsMsg}</p>
          )}
          <Button full type="submit" disabled={updateSettings.isPending}>
            <Save size={18} />
            {updateSettings.isPending ? t('settings.saving') : t('settings.saveSettings')}
          </Button>
        </form>
      )}
    </>
  )
}
