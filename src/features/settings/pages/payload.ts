import { useEffect, useRef } from 'react'
import { hasExplicitThemeChoice, useTheme, type ThemeMode } from '../../../hooks/useTheme'
import { DEFAULT_WA_TEMPLATE } from '../../invoices/api'
import type { TeacherSettingsInput } from '../api'
import type { TeacherSettingsRow } from '../../../types/database'

/**
 * حمولة إعدادات كاملة من الحالة المحلية لصفحة فرعية مع سقوط لقيم
 * القاعدة/الافتراضي — الحفظ في teacher_settings دائماً بكل الحقول
 * القابلة للتحرير معاً (نفس دلالة البنّاء الذي كان في الصفحة المجمّعة):
 * الحقول التي لا تملكها الصفحة الحالية تبقى undefined فتسقط لقيمة
 * القاعدة كما كانت تسقط وهي غير ملموسة في الصفحة المجمّعة.
 */
export interface SettingsLocalState {
  waTpl?: string | null
  centerShare?: string | null
  reminder?: number | null
  brandName?: string | null
  brandAccent?: string | null | undefined
}

export function buildSettingsPayload(
  settingsRow: TeacherSettingsRow | null,
  themeMode: ThemeMode,
  local: SettingsLocalState,
  overrides: Partial<TeacherSettingsInput> = {},
): TeacherSettingsInput {
  return {
    whatsapp_template:
      overrides.whatsapp_template ??
      local.waTpl ??
      settingsRow?.whatsapp_template ??
      DEFAULT_WA_TEMPLATE,
    center_share_percent:
      overrides.center_share_percent ??
      (local.centerShare != null && local.centerShare.trim() !== ''
        ? Number(local.centerShare)
        : Number(settingsRow?.center_share_percent) || 0),
    reminder_minutes:
      overrides.reminder_minutes ?? local.reminder ?? settingsRow?.reminder_minutes ?? 0,
    theme: overrides.theme ?? themeMode,
    brand_name: overrides.brand_name ?? local.brandName ?? settingsRow?.brand_name ?? null,
    brand_logo_path: overrides.brand_logo_path ?? settingsRow?.brand_logo_path ?? null,
    brand_accent:
      overrides.brand_accent ??
      (local.brandAccent !== undefined ? local.brandAccent : (settingsRow?.brand_accent ?? null)),
  }
}

/**
 * مزامنة الثيم من القاعدة مرة واحدة عند تحميل الإعدادات — بشروط
 * 3A-384 (ملاحظة المالك ٧ «التطبيق بيطلع من الدارك مود لوحده»):
 * قيمة القاعدة تُعتمد فقط على جهاز بلا اختيار محلي صريح (نقل
 * الاختيار بين أجهزة المدرس)؛ أي اختيار صريح على هذا الجهاز يسود
 * دائماً ولا يُفرض عليه شيء. كانت في الصفحة المجمّعة، وتُستدعى الآن
 * من فهرس الإعدادات وصفحة إعدادات التطبيق معاً بنفس الشروط.
 */
export function useDbThemeSync(dbTheme: string | null | undefined) {
  const theme = useTheme()
  const syncedRef = useRef(false)
  useEffect(() => {
    if (syncedRef.current) return
    if (dbTheme === 'light' || dbTheme === 'dark' || dbTheme === 'auto') {
      syncedRef.current = true
      if (!hasExplicitThemeChoice() && dbTheme !== theme.mode) theme.setMode(dbTheme)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dbTheme])
}
