import { describe, it, expect, vi, beforeEach } from 'vitest'
import {
  decideStaleChunkAction,
  handlePreloadError,
  installStaleChunkRecovery,
  STALE_CHUNK_MARK_KEY,
} from './staleChunk'
import { getStaleClientSnapshot, resetStaleClientForTests } from './staleClient'

function memoryStorage(): Storage {
  const map = new Map<string, string>()
  return {
    getItem: (k: string) => map.get(k) ?? null,
    setItem: (k: string, v: string) => void map.set(k, v),
    removeItem: (k: string) => void map.delete(k),
    clear: () => map.clear(),
    key: () => null,
    length: 0,
  } as Storage
}

describe('decideStaleChunkAction', () => {
  it('يعيد التحميل عند أول فشل لبناء لم يُجرَّب', () => {
    expect(decideStaleChunkAction('b1', null)).toBe('reload')
  })
  it('لا يعيد التحميل مرتين لنفس البناء', () => {
    expect(decideStaleChunkAction('b1', 'b1')).toBe('message')
  })
  it('يسمح بمحاولة جديدة بعد نشر جديد (بناء مختلف)', () => {
    expect(decideStaleChunkAction('b2', 'b1')).toBe('reload')
  })
  it('بلا ختم بناء معروف لا يعيد التحميل أبداً', () => {
    expect(decideStaleChunkAction('', null)).toBe('message')
  })
})

describe('handlePreloadError', () => {
  it('أول فشل: يضع العلامة ويعيد التحميل مرة واحدة', () => {
    const storage = memoryStorage()
    const reload = vi.fn()
    const giveUp = vi.fn()
    expect(handlePreloadError('b1', storage, reload, giveUp)).toBe('reload')
    expect(storage.getItem(STALE_CHUNK_MARK_KEY)).toBe('b1')
    expect(reload).toHaveBeenCalledTimes(1)
    expect(giveUp).not.toHaveBeenCalled()
  })

  it('فشل ثانٍ على نفس البناء: لا reload ويعرض الرسالة', () => {
    const storage = memoryStorage()
    const reload = vi.fn()
    const giveUp = vi.fn()
    handlePreloadError('b1', storage, reload, giveUp)
    expect(handlePreloadError('b1', storage, reload, giveUp)).toBe('message')
    expect(reload).toHaveBeenCalledTimes(1)
    expect(giveUp).toHaveBeenCalledTimes(1)
  })
})

describe('installStaleChunkRecovery', () => {
  beforeEach(() => {
    window.sessionStorage.clear()
    resetStaleClientForTests()
  })

  it('أول حدث preloadError يعيد التحميل، والثاني لا يعيده', () => {
    const reload = vi.fn()
    const original = window.location.reload
    Object.defineProperty(window, 'location', {
      configurable: true,
      value: { ...window.location, reload },
    })
    installStaleChunkRecovery('b1')
    window.dispatchEvent(new Event('vite:preloadError'))
    window.dispatchEvent(new Event('vite:preloadError'))
    expect(reload).toHaveBeenCalledTimes(1)
    expect(getStaleClientSnapshot()).toBe(true)
    Object.defineProperty(window, 'location', { configurable: true, value: { ...window.location, reload: original } })
  })
})
