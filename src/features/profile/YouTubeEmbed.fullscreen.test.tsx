import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it } from 'vitest'
import { YouTubeEmbed } from './YouTubeEmbed'
import { bodyScrollLockCount } from '../../lib/scrollLock'

const VIDEO_URL = 'https://www.youtube.com/watch?v=fNk_zzaMoSs'

afterEach(() => {
  cleanup()
  document.body.style.overflow = ''
})

describe('YouTubeEmbed — التكبير ما يقفلش سكرول التطبيق', () => {
  it('فتح التكبير يقفل الجسم، وإغلاقه بـEsc يرجّع السكرول', () => {
    render(<YouTubeEmbed url={VIDEO_URL} title="درس" />)
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: درس' }))
    expect(document.body.style.overflow).toBe('')

    fireEvent.click(screen.getByRole('button', { name: /شاشة كاملة/ }))
    expect(document.body.style.overflow).toBe('hidden')

    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }))
    })
    expect(document.body.style.overflow).toBe('')
    expect(bodyScrollLockCount()).toBe(0)
  })

  it('خروج الفولسكرين الأصلي يقفل الشاشة الكاملة ويرجّع السكرول', () => {
    render(<YouTubeEmbed url={VIDEO_URL} title="درس" />)
    fireEvent.click(screen.getByRole('button', { name: 'تشغيل: درس' }))
    fireEvent.click(screen.getByRole('button', { name: /شاشة كاملة/ }))
    expect(document.body.style.overflow).toBe('hidden')
    act(() => {
      document.dispatchEvent(new Event('fullscreenchange'))
    })
    expect(document.body.style.overflow).toBe('')
  })
})
