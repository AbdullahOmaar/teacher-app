import { afterEach, describe, expect, it } from 'vitest'
import {
  CRASH_RELOAD_WINDOW_MS,
  RESUME_RELOAD_WINDOW_MS,
  claimCrashAutoReload,
  claimResumeAutoReload,
} from './resumeRecovery'

// حرّاس إعادة التحميل التلقائية (MR-D70): أول ادعاء يمرّ، والثاني
// داخل النافذة يُرفض (منع الحلقات)، وبعد النافذة يمرّ من جديد.

describe('claimCrashAutoReload', () => {
  afterEach(() => sessionStorage.clear())

  it('أول انهيار يدّعي إعادة التحميل، وثاني انهيار داخل الدقيقة يُرفض', () => {
    const t0 = 1_000_000
    expect(claimCrashAutoReload(t0)).toBe(true)
    expect(claimCrashAutoReload(t0 + 1_000)).toBe(false)
    expect(claimCrashAutoReload(t0 + CRASH_RELOAD_WINDOW_MS - 1)).toBe(false)
  })

  it('بعد انقضاء النافذة يُسمح بادعاء جديد', () => {
    const t0 = 2_000_000
    expect(claimCrashAutoReload(t0)).toBe(true)
    expect(claimCrashAutoReload(t0 + CRASH_RELOAD_WINDOW_MS)).toBe(true)
  })
})

describe('claimResumeAutoReload', () => {
  afterEach(() => sessionStorage.clear())

  it('حارس مستقل عن حارس الانهيار وبنافذة ٥ دقائق', () => {
    const t0 = 3_000_000
    expect(claimResumeAutoReload(t0)).toBe(true)
    expect(claimResumeAutoReload(t0 + 60_000)).toBe(false)
    // حارس الانهيار لم يُستهلك بادعاء الرجوع
    expect(claimCrashAutoReload(t0 + 60_000)).toBe(true)
    expect(claimResumeAutoReload(t0 + RESUME_RELOAD_WINDOW_MS)).toBe(true)
  })
})
