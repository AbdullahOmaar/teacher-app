import { cleanup, fireEvent, render } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { TeacherAvatar } from './TeacherAvatar'

// ============================================================================
// TeacherAvatar — سقوط الصورة المكسورة على حرف الاسم (MR-D79)
// ============================================================================

afterEach(() => {
  cleanup()
})

describe('TeacherAvatar (MR-D79)', () => {
  it('رابط سليم يُرسم كصورة', () => {
    const { container } = render(
      <TeacherAvatar
        avatarUrl="https://cdn.example.com/a.png"
        avatarLetter="م"
        className="w-9 h-9"
      />,
    )
    const img = container.querySelector('img')
    expect(img).not.toBeNull()
    expect(img?.getAttribute('src')).toBe('https://cdn.example.com/a.png')
    expect(container.textContent).not.toContain('م')
  })

  it('فشل تحميل الصورة (رابط ميت/404) يسقط على حرف الاسم فوراً', () => {
    const { container } = render(
      <TeacherAvatar
        avatarUrl="https://cdn.example.com/dead.png"
        avatarLetter="م"
        className="w-9 h-9"
      />,
    )
    const img = container.querySelector('img')
    expect(img).not.toBeNull()
    fireEvent.error(img as HTMLImageElement)
    expect(container.querySelector('img')).toBeNull()
    expect(container.textContent).toContain('م')
  })

  it('غياب الرابط يعرض حرف الاسم بلا صورة', () => {
    const { container } = render(
      <TeacherAvatar avatarUrl={null} avatarLetter="م" className="w-9 h-9" />,
    )
    expect(container.querySelector('img')).toBeNull()
    expect(container.textContent).toContain('م')
  })

  it('تغيّر الرابط بعد فشل يجرّب الصورة الجديدة من جديد (تصفير بالرابط)', () => {
    const { container, rerender } = render(
      <TeacherAvatar
        avatarUrl="https://cdn.example.com/dead.png"
        avatarLetter="م"
        className="w-9 h-9"
      />,
    )
    fireEvent.error(container.querySelector('img') as HTMLImageElement)
    expect(container.querySelector('img')).toBeNull()

    rerender(
      <TeacherAvatar
        avatarUrl="https://cdn.example.com/new.png"
        avatarLetter="م"
        className="w-9 h-9"
      />,
    )
    const img = container.querySelector('img')
    expect(img).not.toBeNull()
    expect(img?.getAttribute('src')).toBe('https://cdn.example.com/new.png')
  })
})
