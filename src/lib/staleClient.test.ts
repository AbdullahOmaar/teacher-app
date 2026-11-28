import { beforeEach, describe, expect, it, vi } from 'vitest'
import {
  dismissStaleClient,
  getStaleClientSnapshot,
  getStaleDismissedSnapshot,
  getUpdateFailedSnapshot,
  markStaleClient,
  markUpdateFailed,
  resetStaleClientForTests,
  subscribeStaleClient,
} from './staleClient'

/**
 * إشارة «عميل قديم» (3A-903): أحادية الاتجاه — الرفع يشعر المشتركين
 * مرة واحدة، والتكرار صامت، وإلغاء الاشتراك يوقف الإشعار.
 */

beforeEach(() => {
  resetStaleClientForTests()
})

describe('staleClient store', () => {
  it('تبدأ غير مرفوعة', () => {
    expect(getStaleClientSnapshot()).toBe(false)
  })

  it('الرفع يقلب اللقطة ويشعر المشتركين مرة واحدة رغم التكرار', () => {
    const onChange = vi.fn()
    subscribeStaleClient(onChange)
    markStaleClient()
    markStaleClient()
    expect(getStaleClientSnapshot()).toBe(true)
    expect(onChange).toHaveBeenCalledTimes(1)
  })

  it('إلغاء الاشتراك يوقف الإشعار', () => {
    const onChange = vi.fn()
    const unsubscribe = subscribeStaleClient(onChange)
    unsubscribe()
    markStaleClient()
    expect(onChange).not.toHaveBeenCalled()
    expect(getStaleClientSnapshot()).toBe(true)
  })
})

describe('حالتا MR-D34 المرافقتان (فشل التحديث + المتابعة)', () => {
  it('تبدآن منخفضتين، ورفع فشل التحديث يشعر المشتركين مرة واحدة', () => {
    expect(getUpdateFailedSnapshot()).toBe(false)
    expect(getStaleDismissedSnapshot()).toBe(false)
    const onChange = vi.fn()
    subscribeStaleClient(onChange)
    markUpdateFailed()
    markUpdateFailed()
    expect(getUpdateFailedSnapshot()).toBe(true)
    expect(onChange).toHaveBeenCalledTimes(1)
  })

  it('المتابعة تقلب لقطة الإخفاء وتشعر المشتركين مرة واحدة', () => {
    const onChange = vi.fn()
    subscribeStaleClient(onChange)
    dismissStaleClient()
    dismissStaleClient()
    expect(getStaleDismissedSnapshot()).toBe(true)
    expect(onChange).toHaveBeenCalledTimes(1)
  })

  it('التصفير التجريبي يعيد الحالات الثلاث كلها', () => {
    markStaleClient()
    markUpdateFailed()
    dismissStaleClient()
    resetStaleClientForTests()
    expect(getStaleClientSnapshot()).toBe(false)
    expect(getUpdateFailedSnapshot()).toBe(false)
    expect(getStaleDismissedSnapshot()).toBe(false)
  })
})
