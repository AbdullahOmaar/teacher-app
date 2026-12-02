import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { TeamPage } from './TeamPage'
import type { PlatformAdminMember } from '../team'

// ============================================================================
// صفحة «فريق الأدمن» (0120): القائمة من platform_admin_team، المنح
// بالبريد عبر RPC الموثّق، والسحب بخطوة تأكيد — وحارس الأخير يخفي
// زر السحب ويعرض تلميحه، وغياب 0120 = «قريباً» مصممة لا خطأ خام.
// ============================================================================

const grantMutate = vi.hoisted(() => vi.fn())
const revokeMutate = vi.hoisted(() => vi.fn())
const hooksState = vi.hoisted(() => ({
  teamData: null as PlatformAdminMember[] | null,
}))

function mutationStub(mutate: ReturnType<typeof vi.fn>) {
  return { mutate, isPending: false, isError: false, error: null, reset: vi.fn() }
}
function queryStub(data: unknown) {
  return { data, isPending: false, isError: false, refetch: vi.fn() }
}

vi.mock('../hooks', () => ({
  usePlatformAdminTeam: () => queryStub(hooksState.teamData),
  useGrantPlatformAdmin: () => mutationStub(grantMutate),
  useRevokePlatformAdmin: () => mutationStub(revokeMutate),
}))

function member(partial: Partial<PlatformAdminMember>): PlatformAdminMember {
  return {
    userId: 'u1',
    email: 'owner@example.com',
    grantedBy: null,
    grantedByEmail: null,
    note: null,
    createdAt: '2026-11-26T00:00:00Z',
    isSelf: false,
    ...partial,
  }
}

beforeEach(() => {
  grantMutate.mockClear()
  revokeMutate.mockClear()
  hooksState.teamData = null
})

afterEach(() => {
  cleanup()
})

describe('TeamPage', () => {
  it('غياب 0120 (بيانات null) = «قريباً» مصممة وبلا نموذج منح', () => {
    hooksState.teamData = null
    render(<TeamPage />)
    expect(screen.getAllByText('قريباً').length).toBeGreaterThan(0)
    expect(screen.queryByText('منح صفة أدمن')).toBeNull()
  })

  it('يرسم القائمة: البريد والمانح وعلامة «أنت»', () => {
    hooksState.teamData = [
      member({ userId: 'u1', email: 'owner@example.com', isSelf: true }),
      member({
        userId: 'u2',
        email: 'second@example.com',
        grantedBy: 'u1',
        grantedByEmail: 'owner@example.com',
        note: 'أدمن تشغيل',
      }),
    ]
    render(<TeamPage />)
    expect(screen.getByText('owner@example.com')).toBeTruthy()
    expect(screen.getByText('second@example.com')).toBeTruthy()
    expect(screen.getByText('(أنت)')).toBeTruthy()
    expect(screen.getByText(/أدمن تشغيل/)).toBeTruthy()
  })

  it('السحب بخطوتين: زر السحب ثم التأكيد يرسل المعرّف', () => {
    hooksState.teamData = [
      member({ userId: 'u1', email: 'owner@example.com', isSelf: true }),
      member({ userId: 'u2', email: 'second@example.com' }),
    ]
    render(<TeamPage />)
    const revokeButtons = screen.getAllByRole('button', { name: 'سحب الصفة' })
    expect(revokeButtons).toHaveLength(2)
    fireEvent.click(revokeButtons[1])
    expect(revokeMutate).not.toHaveBeenCalled()
    fireEvent.click(screen.getByRole('button', { name: 'تأكيد' }))
    expect(revokeMutate).toHaveBeenCalledWith('u2')
  })

  it('أدمن وحيد: لا زر سحب، وتلميح الأخير ظاهر', () => {
    hooksState.teamData = [
      member({ userId: 'u1', email: 'owner@example.com', isSelf: true }),
    ]
    render(<TeamPage />)
    expect(screen.queryByRole('button', { name: 'سحب الصفة' })).toBeNull()
    expect(
      screen.getByText(/الأدمن الأخير لا يمكن سحبه/),
    ).toBeTruthy()
  })

  it('المنح يرسل البريد والملاحظة كما كُتبا', () => {
    hooksState.teamData = [
      member({ userId: 'u1', email: 'owner@example.com', isSelf: true }),
      member({ userId: 'u2', email: 'second@example.com' }),
    ]
    render(<TeamPage />)
    fireEvent.change(screen.getByLabelText('بريد الحساب (أو معرّفه)'), {
      target: { value: 'new@example.com' },
    })
    fireEvent.change(screen.getByLabelText('ملاحظة (اختيارية)'), {
      target: { value: 'أدمن دعم' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'منح الصفة' }))
    expect(grantMutate).toHaveBeenCalledWith(
      { emailOrUserId: 'new@example.com', note: 'أدمن دعم' },
      expect.anything(),
    )
  })
})
