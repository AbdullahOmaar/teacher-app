import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AccountIdCard } from './AccountIdCard'

// ============================================================================
// بطاقة «معرّف الحساب» — البند الفريد الشغّال المنقول من قسم «حسابي»
// الملغي إلى الصفحة الشخصية (أمر مالك 2026-11-30): الكود القصير يُعرض،
// وزر النسخ ينسخ الـUUID الكامل (هو ما يتحقق منه نموذج «إضافة بمعرّف
// الحساب» في صفحة الفريق)، وبلا مستخدم مسجّل لا تُرسم البطاقة أصلاً.
// ============================================================================

const FULL_ID = '12345678-1234-1234-1234-1234567890ab'

const authState = vi.hoisted(() => ({
  user: { id: '12345678-1234-1234-1234-1234567890ab', email: 'teacher@example.com' } as { id: string; email: string } | null,
}))

vi.mock('../../lib/useAuth', () => ({
  useAuth: () => ({
    user: authState.user,
    session: null,
    loading: false,
    configured: true,
    signOut: vi.fn(async () => undefined),
  }),
}))

const copyState = vi.hoisted(() => ({ calls: [] as string[], result: true }))

vi.mock('../../lib/clipboard', () => ({
  copyText: (text: string) => {
    copyState.calls.push(text)
    return Promise.resolve(copyState.result)
  },
}))

afterEach(() => {
  cleanup()
  authState.user = { id: FULL_ID, email: 'teacher@example.com' }
  copyState.calls = []
  copyState.result = true
})

describe('AccountIdCard — معرّف الحساب (منقول من «حسابي» الملغي)', () => {
  it('يعرض التسمية والكود القصير المشتق من معرّف المستخدم', () => {
    render(<AccountIdCard />)

    expect(screen.getByText(/معرّف حسابي/)).toBeInTheDocument()
    // الاشتقاق الموثّق في lib/shortCode: أول 12 رقماً سداسياً في 3 مجموعات
    expect(screen.getByText('1234-5678-1234')).toBeInTheDocument()
  })

  it('زر النسخ ينسخ المعرّف الكامل ويعرض «تم النسخ»', async () => {
    render(<AccountIdCard />)

    fireEvent.click(screen.getByRole('button', { name: 'نسخ' }))

    expect(copyState.calls).toEqual([FULL_ID])
    await waitFor(() => expect(screen.getByText('تم النسخ')).toBeInTheDocument())
  })

  it('لا تُرسم بلا مستخدم مسجّل', () => {
    authState.user = null
    const { container } = render(<AccountIdCard />)

    expect(container).toBeEmptyDOMElement()
  })
})
