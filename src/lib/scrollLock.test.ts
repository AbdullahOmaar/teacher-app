import { afterEach, describe, expect, it } from 'vitest'
import { bodyScrollLockCount, lockBodyScroll } from './scrollLock'

afterEach(() => {
  document.body.style.overflow = ''
})

describe('lockBodyScroll — عدّاد مشترك (عيب 2026-12-11)', () => {
  it('قفلان متداخلان لا يتركان الجسم مقفولاً بعد تحرير الاثنين', () => {
    const releasePage = lockBodyScroll()
    expect(document.body.style.overflow).toBe('hidden')
    const releaseFullscreen = lockBodyScroll()
    expect(bodyScrollLockCount()).toBe(2)
    releaseFullscreen()
    expect(document.body.style.overflow).toBe('hidden')
    releasePage()
    expect(document.body.style.overflow).toBe('')
    expect(bodyScrollLockCount()).toBe(0)
  })

  it('التحرير بترتيب معكوس (تفكيك المكوّن الأب أولاً) ما يقفلش الجسم', () => {
    const releaseFullscreen = lockBodyScroll()
    const releasePage = lockBodyScroll()
    releasePage()
    releaseFullscreen()
    expect(document.body.style.overflow).toBe('')
  })

  it('التحرير المكرر لا ينقص العدّاد', () => {
    const a = lockBodyScroll()
    const b = lockBodyScroll()
    a()
    a()
    expect(bodyScrollLockCount()).toBe(1)
    b()
    expect(bodyScrollLockCount()).toBe(0)
  })
})
