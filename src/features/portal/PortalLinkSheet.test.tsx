import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { PortalLinkSheet } from './PortalLinkSheet'
import type { StudentRow } from '../../types/database'

// توليد رابط بوابة ولي الأمر للمالك فقط (MR-D51): المساعد لا يرى زر
// التوليد أصلاً (guardians بلا أي سياسة مساعد في RLS) — عبر محاكاة
// خطافات الشيت والدور الحالي.
const roleState = { role: 'owner' as 'owner' | 'assistant' }

// حالة قابلة للضبط لاختبارات D2 (حساب بكلمة سر) وD5 (طيّ قائمة الروابط)
const sheetState = vi.hoisted(() => ({
  tokens: [] as Record<string, unknown>[],
  guardianId: null as string | null,
  accounts: [] as Record<string, unknown>[],
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    role: roleState.role,
  }),
}))

vi.mock('./hooks', () => ({
  useStudentPortalTokens: () => ({ data: sheetState.tokens, isPending: false, isError: false }),
  useCreatePortalLink: () => ({ isPending: false, isError: false, mutate: vi.fn() }),
  useRevokePortalToken: () => ({ isPending: false, mutate: vi.fn() }),
  usePortalAccessSettings: () => ({ data: { ttlDays: 30 } }),
  useUpdatePortalAccessSettings: () => ({ mutate: vi.fn() }),
  useGuardianIdForStudent: () => ({ data: sheetState.guardianId }),
  usePortalAccounts: () => ({ data: sheetState.accounts, isPending: false, isError: false }),
}))

vi.mock('./accessUi', () => ({
  LinkDurationField: () => null,
  PortalAccountBlock: () => null,
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => vi.fn(),
}))

const student = {
  id: 's-1',
  teacher_id: 't-1',
  name: 'طالب تجريبي',
  guardian_name: 'ولي الأمر',
  guardian_phone: '01012345678',
  phone: null,
} as unknown as StudentRow

describe('PortalLinkSheet — توليد الرابط للمالك فقط (MR-D51)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    roleState.role = 'owner'
    sheetState.tokens = []
    sheetState.guardianId = null
    sheetState.accounts = []
  })

  it('المالك يرى زر توليد الرابط', () => {
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByRole('button', { name: /توليد رابط ولي الأمر/ })).toBeTruthy()
    expect(screen.queryByText(/للمالك فقط/)).toBeNull()
  })

  it('المساعد لا يرى زر التوليد — ملاحظة مصممة «للمالك فقط» بدلاً منه', () => {
    roleState.role = 'assistant'
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.queryByRole('button', { name: /توليد رابط ولي الأمر/ })).toBeNull()
    expect(screen.getByText(/توليد رابط بوابة ولي الأمر متاح لمالك السنتر فقط/)).toBeTruthy()
  })
})

describe('PortalLinkSheet — كلمة سر معيّنة تقفل التوليد (D2)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    roleState.role = 'owner'
    sheetState.tokens = []
    sheetState.guardianId = 'g-1'
    sheetState.accounts = []
  })

  it('حساب دخول قائم لولي الأمر ⇒ شرح مصمم بدل زر التوليد (لا رابط ميت يُعرض جاهزاً)', () => {
    sheetState.accounts = [{ guardian_id: 'g-1', student_id: null }]
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByText('ولي الأمر عنده كلمة سر دخول')).toBeTruthy()
    expect(screen.queryByRole('button', { name: /توليد رابط/ })).toBeNull()
  })

  it('حساب لولي أمر آخر لا يغيّر شيئاً — زر التوليد يظهر كالمعتاد', () => {
    sheetState.accounts = [{ guardian_id: 'g-other', student_id: null }]
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByRole('button', { name: /توليد رابط ولي الأمر/ })).toBeTruthy()
    expect(screen.queryByText('ولي الأمر عنده كلمة سر دخول')).toBeNull()
  })

  it('بلا حساب أصلاً — مسار عدم وجود كلمة سر يبقى كما هو', () => {
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByRole('button', { name: /توليد رابط ولي الأمر/ })).toBeTruthy()
  })
})

describe('PortalLinkSheet — قائمة الروابط مطوية عند 20 (D5)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    roleState.role = 'owner'
    sheetState.guardianId = null
    sheetState.accounts = []
    sheetState.tokens = Array.from({ length: 25 }, (_, i) => ({
      id: `tok-${i}`,
      student_id: 's-1',
      created_at: '2026-12-01T10:00:00.000Z',
      expires_at: '2027-12-31T10:00:00.000Z',
      revoked_at: null,
      last_used_at: null,
    }))
  })

  it('يعرض أحدث 20 صفاً فقط + زر «عرض المزيد» يفتح الباقي', () => {
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getAllByText('نشط')).toHaveLength(20)
    fireEvent.click(screen.getByRole('button', { name: /عرض المزيد/ }))
    expect(screen.getAllByText('نشط')).toHaveLength(25)
    expect(screen.queryByRole('button', { name: /عرض المزيد/ })).toBeNull()
  })
})

// ===========================================================================
// OS-2015: الرابط الطازج يفضل على الجهاز (إعادة عرض/نسخ بلا توليد جديد)،
// ومسار واضح لما الطالب مالوش رقم بدل طريق مسدود.
// ===========================================================================
describe('PortalLinkSheet — الرابط الطازج على الجهاز (OS-2015)', () => {
  afterEach(() => {
    cleanup()
    window.sessionStorage.clear()
  })

  beforeEach(() => {
    roleState.role = 'owner'
    sheetState.tokens = []
    sheetState.guardianId = null
    sheetState.accounts = []
    window.sessionStorage.clear()
  })

  it('رابط محفوظ من نفس التاب يظهر تاني بالنسخ والإرسال — بلا توليد جديد', () => {
    window.sessionStorage.setItem(
      'portal:freshLink:s-1',
      JSON.stringify({ link: 'https://mister-demo.pages.dev/portal#t=abc', days: 30, at: Date.now() }),
    )
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByText('https://mister-demo.pages.dev/portal#t=abc')).toBeTruthy()
    expect(screen.getByRole('button', { name: /نسخ الرابط/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /نسخ الرسالة/ })).toBeTruthy()
    // زر التوليد موجود لكن الشيت مش مضطر يعيد التوليد
    expect(screen.getByRole('button', { name: /توليد رابط ولي الأمر/ })).toBeTruthy()
  })

  it('زر «امسح الرابط من الجهاز» يشيل الرابط من الشاشة ومن التخزين', () => {
    window.sessionStorage.setItem(
      'portal:freshLink:s-1',
      JSON.stringify({ link: 'https://mister-demo.pages.dev/portal#t=abc', days: 30, at: Date.now() }),
    )
    render(<PortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    fireEvent.click(screen.getByRole('button', { name: /امسح الرابط من الجهاز/ }))
    expect(screen.queryByText('https://mister-demo.pages.dev/portal#t=abc')).toBeNull()
    expect(window.sessionStorage.getItem('portal:freshLink:s-1')).toBeNull()
  })

  it('مالوش رقم: تحذير + مسار لفتح ملف الطالب، وزر التوليد مقفول', () => {
    const onOpenStudent = vi.fn()
    const noPhone = { ...student, guardian_phone: null, phone: null } as unknown as StudentRow
    render(
      <PortalLinkSheet teacherId="t-1" student={noPhone} onClose={() => {}} onOpenStudent={onOpenStudent} />,
    )
    expect(screen.getByText(/الطالب مالوش رقم موبايل/)).toBeTruthy()
    fireEvent.click(screen.getByRole('button', { name: /افتح ملف الطالب وضيف رقم/ }))
    expect(onOpenStudent.mock.calls[0][0]).toBe('s-1')
    expect(
      (screen.getByRole('button', { name: /توليد رابط ولي الأمر/ }) as HTMLButtonElement).disabled,
    ).toBe(true)
  })
})
