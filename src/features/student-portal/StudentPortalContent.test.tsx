import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { t } from '../../i18n'
import type { PublicProfileLinkItem } from '../profile/api'
import { StudentPortalContentSection } from './StudentPortalContent'
import type { StudentPortalContent } from './api'

// ============================================================================
// قسم المحتوى في بوابة الطالب (0133): كورس بدروس يفتح المشغّل، وقائمة
// بلا دروس تعرض وسيطها (يوتيوب) + زر فتح الرابط — نفس عقد بطاقة
// العنصر في الصفحة العامة، بلا أي كتابة من البوابة.
// ============================================================================

const course: PublicProfileLinkItem = {
  id: 'c-1',
  title: 'كورس الجبر',
  description: 'وصف الكورس.',
  externalUrl: 'https://www.youtube.com/playlist?list=PLtest',
  lessons: [
    {
      id: 'l-1',
      title: 'الدرس الأول',
      kind: 'video',
      externalUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      body: null,
      durationLabel: '12:30',
    },
    {
      id: 'l-2',
      title: 'ملخص مكتوب',
      kind: 'article',
      externalUrl: null,
      body: 'نص الملخص.',
      durationLabel: null,
    },
  ],
}

const playlist: PublicProfileLinkItem = {
  id: 'p-1',
  title: 'قائمة المراجعة',
  description: null,
  externalUrl: 'https://www.youtube.com/playlist?list=PLreview',
  lessons: [],
}

const content: StudentPortalContent = { courses: [course], playlists: [playlist] }

afterEach(cleanup)

describe('StudentPortalContentSection (0133)', () => {
  it('يعرض الكورس والقائمة مع عدد الدروس', () => {
    render(<StudentPortalContentSection content={content} />)
    expect(screen.getByText('كورس الجبر')).toBeTruthy()
    expect(screen.getByText('قائمة المراجعة')).toBeTruthy()
    expect(screen.getByText(/2 درس/)).toBeTruthy()
  })

  it('ضغطة «افتح الكورس» تفتح المشغّل بدروسه', () => {
    render(<StudentPortalContentSection content={content} />)
    fireEvent.click(screen.getByText(t('profile.courseOpen')))
    // المشغّل يعرض عنوان الدرس في رأس المشغّل وفي قائمة الدروس معاً
    expect(screen.getAllByText('الدرس الأول').length).toBeGreaterThan(0)
    expect(screen.getAllByText('ملخص مكتوب').length).toBeGreaterThan(0)
  })

  it('القائمة بلا دروس تعرض وسيطها مع زر فتح الرابط الأصلي', () => {
    render(<StudentPortalContentSection content={content} />)
    const link = screen.getByRole('link', { name: new RegExp(t('profile.openExternal')) })
    expect(link.getAttribute('href')).toBe('https://www.youtube.com/playlist?list=PLreview')
    expect(link.getAttribute('target')).toBe('_blank')
  })

  it('محتوى فارغ لا يرسم أي بطاقة', () => {
    const { container } = render(
      <StudentPortalContentSection content={{ courses: [], playlists: [] }} />,
    )
    expect(container.querySelectorAll('.type-section').length).toBe(0)
  })
})
