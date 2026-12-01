import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AccountIdCard } from './AccountIdCard'

// ============================================================================
// بطاقة «معرّف حسابي» — بند مالك 2026-12-01: المعرّف هو اسم المستخدم
// نفسه (@handle — 0085): الاسم يُعرض كما هو، وزر النسخ ينسخ «@handle»،
// وبلا اسم مستخدم تظهر الحالة المصممة، وبلا سياق مدرّس جاهز لا تُرسم
// البطاقة أصلاً. (قبل القرار كانت البطاقة تعرض كوداً قصيراً مشتقاً
// من الـUUID وتنسخ المعرّف الكامل — اتقاعد مع lib/shortCode.)
// ============================================================================

const teacherState = vi.hoisted(() => ({
  current: {
    status: 'ready',
    ownTeacher: { handle: 'mr_abdullah' } as { handle: string | null } | null,
  } as {
    status: string
    ownTeacher: { handle: string | null } | null
  },
}))

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => teacherState.current,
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
  teacherState.current = {
    status: 'ready',
    ownTeacher: { handle: 'mr_abdullah' },
  }
  copyState.calls = []
  copyState.result = true
})

describe('AccountIdCard — معرّف حسابي هو اسم المستخدم', () => {
  it('يعرض التسمية واسم المستخدم بـ@ كما هو', () => {
    render(<AccountIdCard />)

    expect(screen.getByText(/اسم مستخدمي/)).toBeInTheDocument()
    expect(screen.getByText('@mr_abdullah')).toBeInTheDocument()
  })

  it('زر النسخ ينسخ «@handle» ويعرض «تم النسخ»', async () => {
    render(<AccountIdCard />)

    fireEvent.click(screen.getByRole('button', { name: 'نسخ' }))

    expect(copyState.calls).toEqual(['@mr_abdullah'])
    await waitFor(() => expect(screen.getByText('تم النسخ')).toBeInTheDocument())
  })

  it('بلا اسم مستخدم: الحالة المصممة وبلا زر نسخ', () => {
    teacherState.current = { status: 'ready', ownTeacher: { handle: null } }
    render(<AccountIdCard />)

    expect(screen.getByText(/لسه ما اخترتش اسم مستخدم/)).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'نسخ' })).not.toBeInTheDocument()
  })

  it('لا تُرسم بلا سياق مدرّس جاهز', () => {
    teacherState.current = { status: 'signed-out', ownTeacher: null }
    const { container } = render(<AccountIdCard />)

    expect(container).toBeEmptyDOMElement()
  })
})
