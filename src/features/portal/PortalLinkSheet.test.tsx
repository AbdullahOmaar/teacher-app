import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { PortalLinkSheet } from './PortalLinkSheet'
import type { StudentRow } from '../../types/database'

// توليد رابط بوابة ولي الأمر للمالك فقط (MR-D51): المساعد لا يرى زر
// التوليد أصلاً (guardians بلا أي سياسة مساعد في RLS) — عبر محاكاة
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
  useCreatePortalLink: () => ({ isPending: false, isError: false, mutate: vi.fn() }),
  useRevokePortalToken: () => ({ isPending: false, mutate: vi.fn() }),
  usePortalAccessSettings: () => ({ data: { ttlDays: 30 } }),
  useUpdatePortalAccessSettings: () => ({ mutate: vi.fn() }),
  useGuardianIdForStudent: () => ({ data: null }),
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
