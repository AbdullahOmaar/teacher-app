import { describe, expect, it } from 'vitest'
import { resolveRoute, TITLES } from './AppShell'
import { t } from '../../i18n'

/**
 * (2026-12-18) الشريط العلوي لازم يعكس الصفحة اللي إنت فيها: شاشات أدمن
 * المنصة الفرعية كانت بتقع على اسم التطبيق («مستر») لأن مفيش لها عنوان
 * ولا فرع في resolveRoute.
 */
describe('عناوين الشريط العلوي — شاشات أدمن المنصة', () => {
  it('كل مسار أدمن فرعي بيرجع شاشته الصح', () => {
    expect(resolveRoute('/admin/plans').screen).toBe('adminPlans')
    expect(resolveRoute('/admin/teachers').screen).toBe('adminTeachers')
    expect(resolveRoute('/admin/teachers/abc').screen).toBe('adminTeachers')
    expect(resolveRoute('/admin/audit').screen).toBe('adminAudit')
    expect(resolveRoute('/admin/sections').screen).toBe('adminSections')
  })

  it('عنوان كل شاشة موجود ومش اسم التطبيق', () => {
    const appName = t('shell.appName')
    for (const screen of ['adminPlans', 'adminTeachers', 'adminAudit', 'adminSections']) {
      const title = TITLES[screen]
      expect(title, screen).toBeTruthy()
      expect(title, screen).not.toBe(appName)
    }
  })
})
