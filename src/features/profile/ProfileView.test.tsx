import { cleanup, render } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { ProfileHeader, ProfilePostsTab } from './ProfileView'

// ===========================================================================
// حارس عرض روابط الصور داخل ProfileView (MR-D52 — CR 7251261473):
// القيم المخزّنة غير الآمنة (javascript:/data:/نسبي) في مسار المالك
// تسقط على البديل المصمّم (تدرّج الغلاف / أفاتار الأحرف) ولا تصل
// لـ <img src> أبداً — والروابط السليمة https تُرسم كما هي.
// ===========================================================================

const headerProps = {
  displayName: 'مدرس تجريبي',
  planSlug: null as string | null,
  handle: 'mr_test',
  headline: 'مدرس رياضيات',
  numbersLine: null as string | null,
}

function unsafeSrcs(container: HTMLElement): string[] {
  return [...container.querySelectorAll('img')]
    .map((img) => img.getAttribute('src') ?? '')
    .filter((src) => /^(javascript|data|vbscript):/i.test(src) || (!/^https?:\/\//i.test(src) && src !== ''))
}

afterEach(() => {
  cleanup()
})

describe('ProfileView — حارس روابط الصور (MR-D52)', () => {
  it('غلاف javascript: مخزّن ← تدرّج مصمّم بديلاً ولا <img> بالمخطط غير الآمن', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} coverImageUrl="javascript:alert(1)" avatarUrl={null}>
        <span>أفعال</span>
      </ProfileHeader>,
    )
    expect(container.querySelector('.bg-gradient-to-b')).not.toBeNull()
    expect(unsafeSrcs(container)).toEqual([])
    expect(container.innerHTML).not.toContain('javascript:')
  })

  it('أفاتار javascript: مخزّن ← أفاتار الأحرف بديلاً ولا <img> بالمخطط غير الآمن', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} coverImageUrl={null} avatarUrl="javascript:alert(1)">
        <span>أفعال</span>
      </ProfileHeader>,
    )
    expect(container.querySelectorAll('img')).toHaveLength(0)
    expect(unsafeSrcs(container)).toEqual([])
    expect(container.innerHTML).not.toContain('javascript:')
  })

  it('أفاتار مدرّس data: في تبويب المنشورات ← أفاتار الأحرف في بطاقة الإنشاء والمنشور', () => {
    const { container } = render(
      <ProfilePostsTab
        posts={[{ id: 'p-1', title: null, body: 'نص المنشور.', createdAt: '2026-11-25T10:00:00Z' }]}
        teacherName="مدرس تجريبي"
        teacherAvatarUrl="data:text/html,<script>alert(1)</script>"
        emptyText="لا منشورات"
        onCompose={() => {}}
      />,
    )
    expect(container.querySelectorAll('img')).toHaveLength(0)
    expect(unsafeSrcs(container)).toEqual([])
    expect(container.innerHTML).not.toContain('data:text/html')
  })

  it('أفاتار نسبي مخزّن ← أفاتار الأحرف بديلاً', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} coverImageUrl={null} avatarUrl="/uploads/avatar.png">
        <span>أفعال</span>
      </ProfileHeader>,
    )
    expect(container.querySelectorAll('img')).toHaveLength(0)
    expect(container.innerHTML).not.toContain('/uploads/avatar.png')
  })

  it('روابط https سليمة ← تُرسم كما هي (غلاف + أفاتار)', () => {
    const { container } = render(
      <ProfileHeader
        {...headerProps}
        coverImageUrl="https://example.com/cover.jpg"
        avatarUrl="https://example.com/avatar.jpg"
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = [...container.querySelectorAll('img')].map((img) => img.getAttribute('src'))
    expect(srcs).toEqual(['https://example.com/cover.jpg', 'https://example.com/avatar.jpg'])
  })
})
