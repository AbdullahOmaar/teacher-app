import { beforeEach, describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'

// ===========================================================================
// D121 / 0115 — شاشة الإكمال لا تُعيد ادعاء الاسم لو الإنشاء حفظه
// ===========================================================================
const h = vi.hoisted(() => ({
  ensure: vi.fn(),
  setHandle: vi.fn(),
}))

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({ user: { id: 'u1', email: 'ahmed@example.com' }, signOut: vi.fn() }),
}))
vi.mock('@tanstack/react-query', () => ({ useQueryClient: () => ({}) }))
vi.mock('../../lib/invalidate', () => ({ invalidatePrefixes: vi.fn(async () => undefined) }))
vi.mock('./api', () => ({
  ensureTeacherProfile: h.ensure,
  setTeacherHandle: h.setHandle,
  isMissingRpcFunction: () => false,
  onboardingPrefill: () => ({ displayName: '', phone: '' }),
}))
vi.mock('./HandleField', () => ({
  HandleField: ({ value, onChange }: { value: string; onChange: (next: string) => void }) => (
    <input aria-label="handle" value={value} onChange={(e) => onChange(e.target.value)} />
  ),
}))

const { Onboarding } = await import('./Onboarding')

function fillAndSubmit(name: string, handle: string) {
  render(<Onboarding />)
  const [nameInput, , handleInput] = screen.getAllByRole('textbox')
  fireEvent.change(nameInput, { target: { value: name } })
  fireEvent.change(handleInput, { target: { value: handle } })
  const form = document.querySelector('form')
  if (!form) throw new Error('لا نموذج في الشاشة')
  fireEvent.submit(form)
}

beforeEach(() => {
  h.ensure.mockReset()
  h.setHandle.mockReset()
})

describe('Onboarding — الاسم المحفوظ مع الإنشاء', () => {
  it('لو الإنشاء رجّع الاسم محفوظاً: مفيش نداء setTeacherHandle تاني', async () => {
    h.ensure.mockResolvedValue({ id: 't1', handle: 'ahmed' })
    fillAndSubmit('مستر أحمد', 'ahmed')
    await waitFor(() => expect(h.ensure).toHaveBeenCalledTimes(1))
    expect(h.ensure.mock.calls[0][3]).toBe('ahmed')
    await waitFor(() => expect(h.setHandle).not.toHaveBeenCalled())
  })

  it('لو الإنشاء رجّع الاسم فاضي: الادعاء الاحتياطي بيتنفّذ بالاسم المختار', async () => {
    h.ensure.mockResolvedValue({ id: 't1', handle: null })
    h.setHandle.mockResolvedValue('ahmed')
    fillAndSubmit('مستر أحمد', 'ahmed')
    await waitFor(() => expect(h.setHandle).toHaveBeenCalledWith('t1', 'ahmed'))
  })
})

// ---------------------------------------------------------------------------
// OS-42 (قرار المالك 2026-12-11): اسم المستخدم إجباري — الحساب ما يتعملش
// بلا اسم. الاختبار ده بيسقط قبل الإصلاح (ensureTeacherProfile بيتنادى
// بـ handle = null) وبينجح بعده.
// ---------------------------------------------------------------------------
describe('OS-42 — تسجيل بلا username', () => {
  it('مفيش نداء إنشاء ملف لو الاسم فاضي', async () => {
    render(<Onboarding />)
    const [nameInput, , handleInput] = screen.getAllByRole('textbox')
    fireEvent.change(nameInput, { target: { value: 'مستر أحمد' } })
    // المستخدم مسح الاسم المقترح وساب الحقل فاضي
    fireEvent.change(handleInput, { target: { value: '' } })
    const form = document.querySelector('form')
    if (!form) throw new Error('لا نموذج في الشاشة')
    fireEvent.submit(form)
    await waitFor(() => expect(h.ensure).not.toHaveBeenCalled())
  })
})
