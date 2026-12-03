import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { ContentMedia } from './ContentMedia'

// جسم المحتوى الغني (15:31 + عيب مالك 2026-12-03): كل محتوى برابط
// خارجي له زر «افتح الرابط» واضح بيفتح الرابط الأصلي في تبويب
// جديد — المشغّل المدمج وحده مش كفاية (الرابط نفسه لازم يبقى
// قابلاً للفتح المباشر، خصوصاً قوائم التشغيل).

const PLAYLIST_URL =
  'https://www.youtube.com/playlist?list=PLZHQObOWTQDNU6R1_67000Dx_ZCJB-3pi'
const VIDEO_URL = 'https://www.youtube.com/watch?v=fNk_zzaMoSs'
const GENERIC_URL = 'https://example.com/course'

afterEach(() => cleanup())

describe('ContentMedia — زر فتح الرابط الواضح', () => {
  it('قائمة تشغيل يوتيوب: واجهة المشغّل + زر فتح للرابط الأصلي', () => {
    render(<ContentMedia url={PLAYLIST_URL} title="قائمة تشغيل" />)
    const open = screen.getByRole('link', { name: /افتح الرابط/ })
    expect(open).toHaveAttribute('href', PLAYLIST_URL)
    expect(open).toHaveAttribute('target', '_blank')
  })

  it('فيديو يوتيوب: زر الفتح موجود بنفس الرابط', () => {
    render(<ContentMedia url={VIDEO_URL} title="درس فيديو" />)
    const open = screen.getByRole('link', { name: /افتح الرابط/ })
    expect(open).toHaveAttribute('href', VIDEO_URL)
  })

  it('رابط عام: معاينة النطاق + زر الفتح', () => {
    render(<ContentMedia url={GENERIC_URL} title="كورس خارجي" />)
    expect(screen.getByText('example.com')).toBeInTheDocument()
    const open = screen.getByRole('link', { name: /افتح الرابط/ })
    expect(open).toHaveAttribute('href', GENERIC_URL)
    expect(open).toHaveAttribute('target', '_blank')
  })

  it('رابط PDF: أفعال الفتح والمعاينة القائمة كما هي', () => {
    render(<ContentMedia url="https://example.com/book.pdf" title="كتاب" />)
    expect(screen.getByRole('link', { name: /افتح الكتاب/ })).toBeInTheDocument()
  })
})
