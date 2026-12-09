import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { StudentPortalLinkSheet } from './StudentPortalLinkSheet'
import type { StudentRow } from '../../types/database'

// توليد رابط بوابة الطالب للمالك فقط (نفس عائلة MR-D51:
// ‏student_access_tokens بلا أي سياسة مساعد في RLS) — عبر محاكاة
// خطافات الشيت والدور الحالي.
const roleState = { role: 'owner' as 'owner' | 'assistant' }

// حالة قابلة للضبط لاختبارات D2 (حساب بكلمة سر) وD5 (طيّ قائمة الروابط)
const sheetState = vi.hoisted(() => ({
  tokens: [] as Record<string, unknown>[],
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
  useCreateStudentPortalLink: () => ({ isPending: false, isError: false, mutate: vi.fn() }),
  useRevokeStudentPortalToken: () => ({ isPending: false, mutate: vi.fn() }),
}))

vi.mock('../portal/hooks', () => ({
  usePortalAccessSettings: () => ({ data: { ttlDays: 30 } }),
  useUpdatePortalAccessSettings: () => ({ mutate: vi.fn() }),
  usePortalAccounts: () => ({ data: sheetState.accounts, isPending: false, isError: false }),
}))

vi.mock('../portal/accessUi', () => ({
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

describe('StudentPortalLinkSheet — توليد الرابط للمالك فقط (MR-D51)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    roleState.role = 'owner'
    sheetState.tokens = []
    sheetState.accounts = []
  })

  it('المالك يرى زر توليد الرابط', () => {
    render(<StudentPortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByRole('button', { name: /توليد رابط بوابة الطالب/ })).toBeTruthy()
    expect(screen.queryByText(/للمالك فقط/)).toBeNull()
  })

  it('المساعد لا يرى زر التوليد — ملاحظة مصممة «للمالك فقط» بدلاً منه', () => {
    roleState.role = 'assistant'
    render(<StudentPortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.queryByRole('button', { name: /توليد رابط بوابة الطالب/ })).toBeNull()
    expect(screen.getByText(/توليد رابط بوابة الطالب متاح لمالك السنتر فقط/)).toBeTruthy()
  })
})

describe('StudentPortalLinkSheet — كلمة سر معيّنة تقفل التوليد (D2)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    roleState.role = 'owner'
    sheetState.tokens = []
    sheetState.accounts = []
  })

  it('حساب دخول قائم للطالب ⇒ شرح مصمم بدل زر التوليد (لا رابط ميت يُعرض جاهزاً)', () => {
    sheetState.accounts = [{ guardian_id: null, student_id: 's-1' }]
    render(<StudentPortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByText('الطالب عنده كلمة سر دخول')).toBeTruthy()
    expect(screen.queryByRole('button', { name: /توليد رابط/ })).toBeNull()
  })

  it('حساب لطالب آخر لا يغيّر شيئاً — زر التوليد يظهر كالمعتاد', () => {
    sheetState.accounts = [{ guardian_id: null, student_id: 's-other' }]
    render(<StudentPortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getByRole('button', { name: /توليد رابط بوابة الطالب/ })).toBeTruthy()
    expect(screen.queryByText('الطالب عنده كلمة سر دخول')).toBeNull()
  })
})

describe('StudentPortalLinkSheet — قائمة الروابط مطوية عند 20 (D5)', () => {
  afterEach(() => {
    cleanup()
  })

  beforeEach(() => {
    roleState.role = 'owner'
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
    render(<StudentPortalLinkSheet teacherId="t-1" student={student} onClose={() => {}} />)
    expect(screen.getAllByText('نشط')).toHaveLength(20)
    fireEvent.click(screen.getByRole('button', { name: /عرض المزيد/ }))
    expect(screen.getAllByText('نشط')).toHaveLength(25)
    expect(screen.queryByRole('button', { name: /عرض المزيد/ })).toBeNull()
  })
})
