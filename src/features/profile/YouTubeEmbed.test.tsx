import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { YouTubeEmbed } from './YouTubeEmbed'

// بديل حجب التضمين (عيب مالك 2026-12-03): فيديو ممنوع من التضمين
// بيبعت المشغّل خطأه عبر قناة رسائل الـIFrame API — الواجهة لازم
// تبدّل للغلاف + زر «شاهد على يوتيوب» بدل رسالة الحجب الخام،
// والفيديو القابل للتضمين يفضل يتشغّل جوه الصفحة.

const VIDEO_URL = 'https://www.youtube.com/watch?v=fNk_zzaMoSs'

function emitPlayerMessage(payload: unknown, origin = 'https://www.youtube.com') {
  act(() => {
    window.dispatchEvent(
      new MessageEvent('message', { data: payload, origin }),
    )
  })
}

afterEach(() => cleanup())

describe('YouTubeEmbed — التضمين وبديل الحجب', () => {
  it('قابل للتضمين: الواجهة ثم iframe على النطاق الرئيسي بـenablejsapi', () => {
    const { container } = render(<YouTubeEmbed url={VIDEO_URL} title="درس" />)
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: درس' }))

    const frame = container.querySelector('iframe')
    expect(frame).not.toBeNull()
    expect(frame?.getAttribute('src')).toContain(
      'https://www.youtube.com/embed/fNk_zzaMoSs',
    )
    expect(frame?.getAttribute('src')).toContain('enablejsapi=1')
    // لسه شغّال جوه الصفحة — لا بديل
    expect(screen.queryByRole('link', { name: /شاهد على يوتيوب/ })).toBeNull()
  })

  it('محجوب (onError ‏150): الغلاف + زر «شاهد على يوتيوب» بدل رسالة الحجب', () => {
    const { container } = render(<YouTubeEmbed url={VIDEO_URL} title="درس" />)
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: درس' }))
    const frame = container.querySelector('iframe')
    expect(frame).not.toBeNull()

    emitPlayerMessage(
      JSON.stringify({ event: 'onError', info: 150, id: frame?.id }),
    )

    // الـiframe اختفى والبديل ظهر: مصغّرة الفيديو + زر المشاهدة
    expect(container.querySelector('iframe')).toBeNull()
    const watch = screen.getByRole('link', { name: /شاهد على يوتيوب/ })
    expect(watch).toHaveAttribute('href', VIDEO_URL)
    expect(watch).toHaveAttribute('target', '_blank')
    expect(container.querySelector('img')?.getAttribute('src')).toBe(
      'https://i.ytimg.com/vi/fNk_zzaMoSs/hqdefault.jpg',
    )
  })

  it('رسالة من أصل غريب لا تُفعّل البديل (حماية القناة)', () => {
    const { container } = render(<YouTubeEmbed url={VIDEO_URL} title="درس" />)
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: درس' }))

    emitPlayerMessage(
      JSON.stringify({ event: 'onError', info: 150 }),
      'https://evil.example',
    )

    expect(container.querySelector('iframe')).not.toBeNull()
    expect(screen.queryByRole('link', { name: /شاهد على يوتيوب/ })).toBeNull()
  })
})
