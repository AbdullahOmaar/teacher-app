import { describe, expect, it } from 'vitest'
import {
  SIDE_NAV_ALL,
  SIDE_NAV_MAIN,
  SIDE_NAV_SECTIONS,
  SIDE_NAV_SYSTEM,
  sideActiveKey,
  withFeatureStates,
} from './navModel'
import { parseFeatureStates } from '../../lib/features/states'

/**
 * تكافؤ نموذج تنقّل الديسكتوب (3A-930): الشريط الجانبي ليس نموذجاً
 * موازياً — كل وجهة في الشريط السفلي وقائمة «المزيد» لها عنصر فيه
 * بنفس المسار، وكل عنصر فيه وجهته حقيقية من أحد النموذجين.
 * القوائم المرجعية هنا منسوخة من مصدريها (AppShell TABS و
 * MorePage MENU) — إن تغيّر أحدهما يُحدَّث هذا الاختبار معه بوعي.
 */
const BOTTOM_TABS = ['/', '/students', '/invoices', '/more']
const MORE_MENU = [
  '/schedule',
  '/groups',
  '/grades',
  '/homework',
  '/quran',
  '/assistant',
  '/money',
  '/analytics',
  '/portal-links',
  '/announcements',
  '/settings',
]

// وجهات انتقلت من «المزيد» لمجموعة «البيانات والدعم» في فهرس
// الإعدادات (3A-955) — بقيت وجهات حقيقية يصلها الشريط الجانبي
// (الديسكتوب يعرض كل الوجهات)، فتبقى في مجموعة المسارات المعروفة
// رغم خروجها من قائمة «المزيد».
const SETTINGS_DATA_SUPPORT = [
  '/students?import=1',
  '/activity-log',
  '/feedback',
  '/support',
  '/backup',
  '/export',
]

describe('navModel — تكافؤ الشريط الجانبي مع نموذجَي التنقّل القائمين', () => {
  it('كل تبويب سفلي (عدا «المزيد» ذاتها) له عنصر شريط بنفس المسار', () => {
    const paths = SIDE_NAV_ALL.map((i) => i.path)
    for (const tab of BOTTOM_TABS.filter((p) => p !== '/more')) {
      expect(paths).toContain(tab)
    }
  })

  it('كل قسم في قائمة «المزيد» له عنصر شريط بنفس المسار', () => {
    const paths = SIDE_NAV_ALL.map((i) => i.path)
    for (const path of MORE_MENU) {
      expect(paths).toContain(path)
    }
  })

  it('لا عنصر شريط بوجهة مخترعة: كل مساراته من التبويبات أو «المزيد» أو وجهتي الجرس/الحضور أو بنود «البيانات والدعم» في فهرس الإعدادات', () => {
    const known = new Set([
      ...BOTTOM_TABS,
      ...MORE_MENU.map((p) => p.split('?')[0]),
      ...SETTINGS_DATA_SUPPORT.map((p) => p.split('?')[0]),
      '/attendance',
      '/notifications',
    ])
    for (const item of SIDE_NAV_ALL) {
      expect(known.has(item.path)).toBe(true)
    }
  })

  it('المفاتيح فريدة والمسارات فريدة', () => {
    expect(new Set(SIDE_NAV_ALL.map((i) => i.key)).size).toBe(SIDE_NAV_ALL.length)
    expect(new Set(SIDE_NAV_ALL.map((i) => i.path)).size).toBe(SIDE_NAV_ALL.length)
  })

  it('المجموعات الثلاث مرتبة: رئيسي ثم أقسام ثم حساب ونظام', () => {
    expect(SIDE_NAV_MAIN.map((i) => i.key)).toEqual(['home', 'attendance', 'students', 'invoices'])
    expect(SIDE_NAV_SECTIONS[0].key).toBe('schedule')
    expect(SIDE_NAV_SYSTEM[SIDE_NAV_SYSTEM.length - 1].key).toBe('settings')
  })
})

describe('sideActiveKey — نسبة الشاشات الفرعية لأقسامها', () => {
  it('المسارات الجذرية', () => {
    expect(sideActiveKey('/')).toBe('home')
    expect(sideActiveKey('/attendance')).toBe('attendance')
    expect(sideActiveKey('/students')).toBe('students')
    expect(sideActiveKey('/invoices')).toBe('invoices')
    expect(sideActiveKey('/notifications')).toBe('notifications')
  })

  it('التفاصيل تُنسب لقسمها', () => {
    expect(sideActiveKey('/students/abc-123')).toBe('students')
    expect(sideActiveKey('/invoices/abc-123')).toBe('invoices')
    expect(sideActiveKey('/groups/abc-123')).toBe('groups')
    expect(sideActiveKey('/assessments/abc-123')).toBe('grades')
  })

  it('أقسام «المزيد» والإعلانات والدعم لها عناصرها (لا تسقط للرئيسية)', () => {
    expect(sideActiveKey('/schedule')).toBe('schedule')
    expect(sideActiveKey('/quran')).toBe('quran')
    expect(sideActiveKey('/announcements')).toBe('announcements')
    expect(sideActiveKey('/support')).toBe('support')
    expect(sideActiveKey('/portal-links')).toBe('portal')
    expect(sideActiveKey('/activity-log')).toBe('activity')
  })

  it('المعرّضون يتبعون الرئيسية كما في نموذج التبويبات، والمجهول للرئيسية', () => {
    expect(sideActiveKey('/at-risk')).toBe('home')
    expect(sideActiveKey('/more')).toBe('more')
    expect(sideActiveKey('/something-unknown')).toBe('home')
  })
})

describe('withFeatureStates — تصفية التنقّل بحالات الفيتشرز (0100)', () => {
  const allWorking = parseFeatureStates(null).states

  it('بلا مصفوفة: النموذج كامل وكل عناصره شغالة (صفر تغيير سلوك)', () => {
    const out = withFeatureStates(SIDE_NAV_ALL, allWorking)
    expect(out).toHaveLength(SIDE_NAV_ALL.length)
    expect(out.every((i) => i.featureState === 'working')).toBe(true)
    expect(out.every((i) => i.unlockPlan === null)).toBe(true)
  })

  it('مخفية: العنصر يغيب من النموذج نهائياً', () => {
    const states = { ...allWorking, money: 'hidden' as const }
    const out = withFeatureStates(SIDE_NAV_SECTIONS, states)
    expect(out.map((i) => i.key)).not.toContain('money')
    expect(out).toHaveLength(SIDE_NAV_SECTIONS.length - 1)
  })

  it('مقفولة بباقة: العنصر يبقى موسوماً بحالته وباقة فتحه', () => {
    const states = { ...allWorking, ai_assistant: 'plan_locked' as const }
    const out = withFeatureStates(
      SIDE_NAV_SECTIONS,
      states,
      parseFeatureStates(null).unlockPlans,
    )
    const assistant = out.find((i) => i.key === 'assistant')
    expect(assistant?.featureState).toBe('plan_locked')
    const withPlan = withFeatureStates(SIDE_NAV_SECTIONS, states, {
      ai_assistant: 'pro',
    })
    expect(withPlan.find((i) => i.key === 'assistant')?.unlockPlan).toBe('pro')
  })

  it('عنصر بلا مفتاح فيتشر (الإعدادات) يبقى شغّالاً دائماً', () => {
    const states = {
      ...allWorking,
      home: 'hidden' as const,
      students: 'hidden' as const,
    }
    const out = withFeatureStates(SIDE_NAV_SYSTEM, states)
    expect(out.map((i) => i.key)).toContain('settings')
    expect(
      out.find((i) => i.key === 'settings')?.featureState,
    ).toBe('working')
  })
})
