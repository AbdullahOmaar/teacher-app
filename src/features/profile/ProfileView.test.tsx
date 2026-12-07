import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../lib/defaultAvatar'
import { ProfileAboutTab, ProfileCoursesTab, ProfileHeader, ProfilePostsTab } from './ProfileView'

// ===========================================================================
// حارس عرض روابط الصور داخل ProfileView (MR-D52 — CR 7251261473):
// القيم المخزّنة غير الآمنة (javascript:/data:/نسبي) في مسار المالك
// تسقط على البديل المصمّم (تدرّج الغلاف / الصورة الافتراضية للمدرّس —
// MR-D79) ولا تصل لـ <img src> أبداً — والروابط السليمة https تُرسم كما هي.
// ===========================================================================

const headerProps = {
  displayName: 'مدرس تجريبي',
  planSlug: null as string | null,
  handle: 'mr_test',
  headline: 'مدرس رياضيات',
  numbersLine: null as string | null,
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
    // الصورة الوحيدة المرسومة هي الصورة الافتراضية الثابتة للأفاتار —
    // قيمة الغلاف غير الآمنة لا تصل لأي <img src>
    const srcs = [...container.querySelectorAll('img')].map((img) => img.getAttribute('src') ?? '')
    expect(srcs).toHaveLength(1)
    expect(srcs[0]).toBe(DEFAULT_TEACHER_AVATAR_SRC)
    expect(container.innerHTML).not.toContain('javascript:')
  })

  it('أفاتار javascript: مخزّن ← الصورة الافتراضية بديلاً ولا <img> بالمخطط غير الآمن', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} coverImageUrl={null} avatarUrl="javascript:alert(1)">
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = [...container.querySelectorAll('img')].map((img) => img.getAttribute('src') ?? '')
    expect(srcs).toHaveLength(1)
    expect(srcs[0]).toBe(DEFAULT_TEACHER_AVATAR_SRC)
    expect(container.innerHTML).not.toContain('javascript:')
  })

  it('أفاتار مدرّس data: في تبويب المنشورات ← الصورة الافتراضية في بطاقة الإنشاء والمنشور', () => {
    const { container } = render(
      <ProfilePostsTab
        posts={[{ id: 'p-1', title: null, body: 'نص المنشور.', createdAt: '2026-11-25T10:00:00Z' }]}
        teacherName="مدرس تجريبي"
        teacherAvatarUrl="data:text/html,<script>alert(1)</script>"
        emptyText="لا منشورات"
        onCompose={() => {}}
      />,
    )
    const srcs = [...container.querySelectorAll('img')].map((img) => img.getAttribute('src') ?? '')
    expect(srcs).toHaveLength(2)
    expect(srcs.every((s) => s === DEFAULT_TEACHER_AVATAR_SRC)).toBe(true)
    expect(container.innerHTML).not.toContain('data:text/html')
  })

  it('أفاتار نسبي مخزّن ← الصورة الافتراضية بديلاً', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} coverImageUrl={null} avatarUrl="/uploads/avatar.png">
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = [...container.querySelectorAll('img')].map((img) => img.getAttribute('src') ?? '')
    expect(srcs).toHaveLength(1)
    expect(srcs[0]).toBe(DEFAULT_TEACHER_AVATAR_SRC)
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

  it('روابط تخزين التطبيق (brand-logos) ← تُرسم كما هي (الصور المرفوعة)', () => {
    const cover =
      'https://proj.example/storage/v1/object/public/brand-logos/t-1/cover.jpg'
    const avatar =
      'https://proj.example/storage/v1/object/public/brand-logos/t-1/avatar.png'
    const { container } = render(
      <ProfileHeader {...headerProps} coverImageUrl={cover} avatarUrl={avatar}>
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = [...container.querySelectorAll('img')].map((img) => img.getAttribute('src'))
    expect(srcs).toEqual([cover, avatar])
  })
})

describe('ProfileHeader — ضغط الصورة/الغلاف للمالك يفتح الرفع', () => {
  it('ضغط صورة الغلاف نفسها يستدعي فعل تغيير الغلاف مرة واحدة', () => {
    const onEditCover = vi.fn()
    const { container } = render(
      <ProfileHeader
        {...headerProps}
        coverImageUrl="https://example.com/cover.jpg"
        avatarUrl={null}
        onEditCover={onEditCover}
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const img = container.querySelector('img')
    if (!img) throw new Error('no cover img')
    fireEvent.click(img)
    expect(onEditCover).toHaveBeenCalledTimes(1)
  })

  it('ضغط الصورة الشخصية نفسها يستدعي فعل تغيير الصورة مرة واحدة', () => {
    const onEditAvatar = vi.fn()
    const { container } = render(
      <ProfileHeader
        {...headerProps}
        coverImageUrl={null}
        avatarUrl="https://example.com/avatar.jpg"
        onEditAvatar={onEditAvatar}
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const img = container.querySelector('img')
    if (!img) throw new Error('no avatar img')
    fireEvent.click(img)
    expect(onEditAvatar).toHaveBeenCalledTimes(1)
  })

  it('زر الكاميرا يستدعي الفعل مرة واحدة فقط (لا ازدواج مع ضغط الصورة)', () => {
    const onEditCover = vi.fn()
    render(
      <ProfileHeader
        {...headerProps}
        coverImageUrl="https://example.com/cover.jpg"
        avatarUrl={null}
        onEditCover={onEditCover}
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    fireEvent.click(screen.getByRole('button', { name: t('profile.myChangeCover') }))
    expect(onEditCover).toHaveBeenCalledTimes(1)
  })

  it('الزائر (بلا أفعال تعديل): لا أزرار كاميرا ولا ضغط يفعل شيئاً', () => {
    const { container } = render(
      <ProfileHeader
        {...headerProps}
        coverImageUrl="https://example.com/cover.jpg"
        avatarUrl="https://example.com/avatar.jpg"
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    expect(screen.queryByRole('button', { name: t('profile.myChangeCover') })).toBeNull()
    expect(screen.queryByRole('button', { name: t('profile.myChangePhoto') })).toBeNull()
    expect(container.querySelectorAll('.cursor-pointer')).toHaveLength(0)
  })
})

describe('ProfileView — شارات دوفي للباقات + بديل الأفاتار الموحّد (بند 19)', () => {
  function imgSrcs(container: HTMLElement): string[] {
    return [...container.querySelectorAll('img')].map((img) => img.getAttribute('src') ?? '')
  }

  it('سنتر بلا صورة شخصية ← الصورة الافتراضية الموحّدة (لا صورة مستوى) + شارة الجولد بجانب الاسم', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} planSlug="center" coverImageUrl={null} avatarUrl={null}>
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = imgSrcs(container)
    expect(srcs).toContain(DEFAULT_TEACHER_AVATAR_SRC)
    expect(srcs.some((s) => s.includes('doffy-gold-avatar'))).toBe(false)
    expect(srcs.some((s) => s.includes('doffy-gold-badge'))).toBe(true)
  })

  it('برو بلا صورة شخصية ← الصورة الافتراضية الموحّدة نفسها (سيناريو بند 19 الحي: حساب الديمو) + شارة البرو', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} planSlug="pro" coverImageUrl={null} avatarUrl={null}>
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = imgSrcs(container)
    expect(srcs).toContain(DEFAULT_TEACHER_AVATAR_SRC)
    expect(srcs.some((s) => s.includes('doffy-pro-avatar'))).toBe(false)
    expect(srcs.some((s) => s.includes('doffy-pro-badge'))).toBe(true)
  })

  it('مجاني بلا صورة شخصية ← الصورة الافتراضية الموحّدة وبلا شارة', () => {
    const { container } = render(
      <ProfileHeader {...headerProps} planSlug="free" coverImageUrl={null} avatarUrl={null}>
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = imgSrcs(container)
    expect(srcs).toEqual([DEFAULT_TEACHER_AVATAR_SRC])
  })

  it('رابط صورة سليم الشكل لكن مكسور التحميل ← يسقط على الافتراضية الموحّدة (تكافؤ مع القشرة — إكمال MR-D79)', () => {
    const { container } = render(
      <ProfileHeader
        {...headerProps}
        planSlug="pro"
        coverImageUrl={null}
        avatarUrl="https://example.com/broken-avatar.jpg"
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const img = container.querySelector('img')
    if (!img) throw new Error('no avatar img')
    expect(img.getAttribute('src')).toBe('https://example.com/broken-avatar.jpg')
    fireEvent.error(img)
    const srcs = imgSrcs(container)
    expect(srcs).toContain(DEFAULT_TEACHER_AVATAR_SRC)
    expect(srcs).not.toContain('https://example.com/broken-avatar.jpg')
  })

  it('صورة شخصية حقيقية تعلو الافتراضية دائماً (برو + https) — والشارة تبقى', () => {
    const { container } = render(
      <ProfileHeader
        {...headerProps}
        planSlug="pro"
        coverImageUrl={null}
        avatarUrl="https://example.com/avatar.jpg"
      >
        <span>أفعال</span>
      </ProfileHeader>,
    )
    const srcs = imgSrcs(container)
    expect(srcs).toContain('https://example.com/avatar.jpg')
    expect(srcs.some((s) => s.includes('doffy-pro-avatar'))).toBe(false)
    expect(srcs.some((s) => s.includes('doffy-pro-badge'))).toBe(true)
  })
})

describe('ProfileCoursesTab — محتوى غني بواجهة Facade (قرارا مالك 2026-12-01)', () => {
  it('كورس فيديو يوتيوب ← مصغّرة + زر تشغيل، والضغط بيحمّل المشغّل بتشغيل تلقائي', () => {
    const { container } = render(
      <ProfileCoursesTab
        courses={[
          {
            id: 'c-1',
            title: 'كورس الجبر',
            description: 'شرح كامل',
            externalUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          },
        ]}
        emptyText="لا كورسات"
      />,
    )
    expect(container.querySelector('iframe')).toBeNull()
    expect(container.querySelector('img')?.getAttribute('src')).toBe(
      'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
    )
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: كورس الجبر' }))
    // التضمين على النطاق الرئيسي www.youtube.com (إصلاح حجب nocookie —
    // عيب مالك 2026-12-03، PR #292): rel=0 + enablejsapi + origin + autoplay
    expect(container.querySelector('iframe')?.getAttribute('src')).toBe(
      `https://www.youtube.com/embed/dQw4w9WgXcQ?rel=0&enablejsapi=1&origin=${encodeURIComponent(window.location.origin)}&autoplay=1`,
    )
  })

  it('كورس قائمة يوتيوب ← غلاف مصمم (بلا مصغّرة)، والضغط بيحمّل مشغّل القائمة', () => {
    const { container } = render(
      <ProfileCoursesTab
        courses={[
          {
            id: 'c-2',
            title: 'قائمة الهندسة',
            description: null,
            externalUrl:
              'https://www.youtube.com/playlist?list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf',
          },
        ]}
        emptyText="لا كورسات"
      />,
    )
    expect(container.querySelector('iframe')).toBeNull()
    expect(container.querySelector('img')).toBeNull()
    expect(screen.getByText('قائمة تشغيل يوتيوب')).toBeTruthy()
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: قائمة الهندسة' }))
    // نفس عقد التضمين على النطاق الرئيسي (PR #292) — مشغّل القائمة
    expect(container.querySelector('iframe')?.getAttribute('src')).toBe(
      `https://www.youtube.com/embed/videoseries?list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf&enablejsapi=1&origin=${encodeURIComponent(window.location.origin)}&autoplay=1`,
    )
  })

  it('كورس رابطه مش يوتيوب ← معاينة رابط (نطاق) + رابط خارجي، بلا مشغّل', () => {
    const { container } = render(
      <ProfileCoursesTab
        courses={[
          {
            id: 'c-3',
            title: 'كورس خارجي',
            description: null,
            externalUrl: 'https://example.com/course',
          },
        ]}
        emptyText="لا كورسات"
      />,
    )
    expect(container.querySelector('iframe')).toBeNull()
    expect(screen.getByText('example.com')).toBeTruthy()
    expect(container.querySelector('a')?.getAttribute('href')).toBe(
      'https://example.com/course',
    )
  })

  it('كورس رابطه PDF ← بطاقة كتاب بمعاينة سريعة قابلة للتوسيع', () => {
    const { container } = render(
      <ProfileCoursesTab
        courses={[
          {
            id: 'c-4',
            title: 'ملخص الوحدة',
            description: null,
            externalUrl: 'https://example.com/files/unit.pdf',
          },
        ]}
        emptyText="لا كورسات"
      />,
    )
    expect(screen.getByText('كتاب PDF')).toBeTruthy()
    expect(container.querySelector('iframe')).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: /معاينة سريعة/ }))
    expect(container.querySelector('iframe')?.getAttribute('src')).toBe(
      'https://example.com/files/unit.pdf',
    )
  })
})


describe('ProfileView — «لمحة سريعة» بلا بيانات (قرار المالك 2026-12-07)', () => {
  it('لا تظهر أبداً ككارت فاضي: لا عنوان ولا بطاقة لما مفيش أي صف', () => {
    render(
      <ProfileAboutTab bio={null} headline={null} centreName={null} joinedYear={null} />,
    )
    expect(screen.queryByText(t('profile.myAtAGlance'))).not.toBeInTheDocument()
  })

  it('تظهر بعنوانها لما فيه صف واحد على الأقل', () => {
    render(
      <ProfileAboutTab bio="نبذة" headline="مدرس رياضيات" centreName={null} joinedYear={null} />,
    )
    expect(screen.getByText(t('profile.myAtAGlance'))).toBeInTheDocument()
    expect(screen.getByText('مدرس رياضيات')).toBeInTheDocument()
  })
})
