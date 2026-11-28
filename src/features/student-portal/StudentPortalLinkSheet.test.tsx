import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { StudentPortalLinkSheet } from './StudentPortalLinkSheet'
import type { StudentRow } from '../../types/database'

// توليد رابط بوابة الطالب للمالك فقط (نفس عائلة MR-D51:
// ‏student_access_tokens بلا أي سياسة مساعد في RLS) — عبر محاكاة
// خطافات الشيت والدور الحالي.
const roleState = { role: 'owner' as 'owner' | 'assistant' }

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({
    status: 'ready',
    teacherId: 't-1',
    role: roleState.role,
  }),
}))

vi.mock('./hooks', () => ({
  useStudentPortalTokens: () => ({ data: [], isPending: false, isError: false }),
  useCreateStudentPortalLink: () => ({ isPending: false, isError: false, mutate: vi.fn() }),
  useRevokeStudentPortalToken: () => ({ isPending: false, mutate: vi.fn() }),
}))

vi.mock('../portal/hooks', () => ({
  usePortalAccessSettings: () => ({ data: { ttlDays: 30 } }),
  useUpdatePortalAccessSettings: () => ({ mutate: vi.fn() }),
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
