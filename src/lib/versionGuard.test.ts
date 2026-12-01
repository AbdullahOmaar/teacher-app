import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import {
  cacheBustedUrl,
  checkForAppUpdate,
  decideVersionAction,
  forceClientUpdate,
  markForceAttempted,
  runVersionGuard,
  startUpdateWatcher,
  tryActivateWaitingServiceWorker,
  versionPairKey,
  wasForceAttemptedFor,
  VERSION_FORCE_MARK_KEY,
  VERSION_RELOAD_MARK_KEY,
} from './versionGuard'
import {
  getStaleClientSnapshot,
  getUpdateFailedSnapshot,
  resetStaleClientForTests,
} from './staleClient'
import {
  getUpdateAvailableSnapshot,
  resetUpdateAvailableForTests,
} from './updateAvailable'

/**
 * حارس النسخة (3A-903): القرار النقي — إعادة تحميل شافية مرة واحدة
 * لكل زوج نسخ، ولا إجراء في أي حالة أخرى (لا ختم بعيد، نفس البناء،
 * أو سبق إعادة التحميل) حتى لا توجد حلقة تحميل أبداً.
 */

describe('decideVersionAction', () => {
  it('نفس البناء محلياً وبعيداً → لا إجراء', () => {
    expect(decideVersionAction('2026-11-26T10:00:00Z', '2026-11-26T10:00:00Z', false)).toBe('none')
  })
  it('بناء بعيد مختلف ولم نعد التحميل بعد → إعادة تحميل', () => {
    expect(decideVersionAction('2026-11-20T10:00:00Z', '2026-11-26T10:00:00Z', false)).toBe(
      'reload',
    )
  })
  it('بناء مختلف لكن أعدنا التحميل لهذا الزوج → لا إجراء (منع الحلقة)', () => {
    expect(decideVersionAction('2026-11-20T10:00:00Z', '2026-11-26T10:00:00Z', true)).toBe('none')
  })
  it('لا ختم بعيد (فشل الجلب أو خادم بلا version.json) → لا إجراء', () => {
    expect(decideVersionAction('2026-11-20T10:00:00Z', null, false)).toBe('none')
    expect(decideVersionAction('2026-11-20T10:00:00Z', undefined, false)).toBe('none')
    expect(decideVersionAction('2026-11-20T10:00:00Z', '', false)).toBe('none')
  })
  it('لا ختم محلي → لا إجراء', () => {
    expect(decideVersionAction('', '2026-11-26T10:00:00Z', false)).toBe('none')
  })
})

describe('versionPairKey', () => {
  it('ثابت لنفس الزوج ويختلف باختلاف أي طرف', () => {
    expect(versionPairKey('a', 'b')).toBe(versionPairKey('a', 'b'))
    expect(versionPairKey('a', 'b')).not.toBe(versionPairKey('a', 'c'))
    expect(versionPairKey('a', 'b')).not.toBe(versionPairKey('c', 'b'))
  })
})

describe('cacheBustedUrl', () => {
  it('يضيف وسم __v ويحفظ المسار وباقي الاستعلام والهاش', () => {
    const out = cacheBustedUrl('https://app.example/login?next=%2Fhome#x', '123')
    const url = new URL(out)
    expect(url.searchParams.get('__v')).toBe('123')
    expect(url.searchParams.get('next')).toBe('/home')
    expect(url.hash).toBe('#x')
    expect(url.pathname).toBe('/login')
  })
  it('يستبدل وسمًا قائماً بدل تكراره', () => {
    const out = cacheBustedUrl('https://app.example/?__v=1', '2')
    expect(new URL(out).searchParams.getAll('__v')).toEqual(['2'])
  })
})

describe('علامة المحاولة القسرية (MR-D34)', () => {
  beforeEach(() => {
    window.sessionStorage.clear()
  })
  it('تُسجَّل لبناء بعيد بعينه ولا تنطبق على غيره', () => {
    expect(wasForceAttemptedFor('2026-11-26T00:00:00Z')).toBe(false)
    markForceAttempted('2026-11-26T00:00:00Z')
    expect(window.sessionStorage.getItem(VERSION_FORCE_MARK_KEY)).toBe('2026-11-26T00:00:00Z')
    expect(wasForceAttemptedFor('2026-11-26T00:00:00Z')).toBe(true)
    expect(wasForceAttemptedFor('2026-11-27T00:00:00Z')).toBe(false)
  })
})

const REMOTE_BUILD = '2026-11-26T00:00:00Z'

function stubRemoteFetch() {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => ({
      ok: true,
      json: async () => ({ buildTime: REMOTE_BUILD }),
    })),
  )
}

describe('forceClientUpdate — إجراء زر التحديث', () => {
  const deleted: string[] = []
  let unregistered = 0

  beforeEach(() => {
    deleted.length = 0
    unregistered = 0
    window.sessionStorage.clear()
    stubRemoteFetch()
    Object.defineProperty(window, 'caches', {
      configurable: true,
      value: {
        keys: async () => ['shell-v1', 'shell-v2'],
        delete: async (k: string) => {
          deleted.push(k)
          return true
        },
      },
    })
  })

  afterEach(() => {
    Reflect.deleteProperty(window, 'caches')
    Reflect.deleteProperty(navigator, 'serviceWorker')
    vi.unstubAllGlobals()
  })

  function stubNoWaitingWorker() {
    const registration = {
      update: vi.fn(async () => {}),
      waiting: null,
      installing: null,
      active: { state: 'activated' },
      unregister: vi.fn(async () => true),
    }
    Object.defineProperty(navigator, 'serviceWorker', {
      configurable: true,
      value: {
        getRegistration: async () => registration,
        getRegistrations: async () => [
          {
            unregister: async () => {
              unregistered += 1
              return true
            },
          },
          {
            unregister: async () => {
              unregistered += 1
              return true
            },
          },
        ],
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      },
    })
    return registration
  }

  it('لا عامل منتظر → المسار النووي: يمسح كل الكاشات ويلغي كل التسجيلات ثم يتنقل لرابط كاسر للكاش', async () => {
    stubNoWaitingWorker()
    const navigate = vi.fn()
    await forceClientUpdate(navigate)
    expect(deleted).toEqual(['shell-v1', 'shell-v2'])
    expect(unregistered).toBe(2)
    expect(navigate).toHaveBeenCalledTimes(1)
    const target = new URL(navigate.mock.calls[0][0] as string)
    expect(target.searchParams.get('__v')).toBeTruthy()
    // والمحاولة سُجّلت للبناء البعيد الحالي حتى يعرض الحارس المخرج عند بقاء القدم
    expect(window.sessionStorage.getItem(VERSION_FORCE_MARK_KEY)).toBe(REMOTE_BUILD)
  })

  it('عامل منتظر → SKIP_WAITING وانتظار controllerchange ثم تنقّل — بلا مسح ولا إلغاء', async () => {
    const waiting = {
      state: 'installed',
      postMessage: vi.fn(),
      addEventListener: vi.fn(),
    }
    const registration = {
      update: vi.fn(async () => {}),
      waiting,
      installing: null,
      active: { state: 'activated' },
      unregister: vi.fn(async () => true),
    }
    const changeHandlers = new Set<() => void>()
    Object.defineProperty(navigator, 'serviceWorker', {
      configurable: true,
      value: {
        getRegistration: async () => registration,
        getRegistrations: async () => [registration],
        addEventListener: (_type: string, fn: () => void) => changeHandlers.add(fn),
        removeEventListener: (_type: string, fn: () => void) => changeHandlers.delete(fn),
      },
    })
    const navigate = vi.fn()
    const pending = forceClientUpdate(navigate)
    // اترك الحلقة الدقيقة تدور حتى تصل الرسالة للعامل المنتظر
    await vi.waitFor(() => expect(waiting.postMessage).toHaveBeenCalledTimes(1))
    expect(waiting.postMessage).toHaveBeenCalledWith({ type: 'SKIP_WAITING' })
    expect(navigate).not.toHaveBeenCalled()
    for (const fn of changeHandlers) fn()
    await pending
    expect(navigate).toHaveBeenCalledTimes(1)
    expect(deleted).toEqual([])
    expect(registration.unregister).not.toHaveBeenCalled()
    expect(window.sessionStorage.getItem(VERSION_FORCE_MARK_KEY)).toBe(REMOTE_BUILD)
  })

  it('فشل فحص التحديث (update يرمي) → سقوط للمسار النووي', async () => {
    const registration = {
      update: vi.fn(async () => {
        throw new Error('network')
      }),
      waiting: null,
      installing: null,
      active: { state: 'activated' },
      unregister: vi.fn(async () => true),
    }
    Object.defineProperty(navigator, 'serviceWorker', {
      configurable: true,
      value: {
        getRegistration: async () => registration,
        getRegistrations: async () => [
          {
            unregister: async () => {
              unregistered += 1
              return true
            },
          },
        ],
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      },
    })
    const navigate = vi.fn()
    await forceClientUpdate(navigate)
    expect(unregistered).toBe(1)
    expect(navigate).toHaveBeenCalledTimes(1)
  })
})

describe('tryActivateWaitingServiceWorker', () => {
  afterEach(() => {
    Reflect.deleteProperty(navigator, 'serviceWorker')
  })

  it('لا تسجيل → false فوراً', async () => {
    Object.defineProperty(navigator, 'serviceWorker', {
      configurable: true,
      value: {
        getRegistration: async () => undefined,
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      },
    })
    await expect(tryActivateWaitingServiceWorker(50)).resolves.toBe(false)
  })

  it('عامل منتظر لا يفعّل (لا controllerchange) → false بعد المهلة', async () => {
    const waiting = { state: 'installed', postMessage: vi.fn(), addEventListener: vi.fn() }
    Object.defineProperty(navigator, 'serviceWorker', {
      configurable: true,
      value: {
        getRegistration: async () => ({
          update: async () => {},
          waiting,
          installing: null,
          active: { state: 'activated' },
        }),
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      },
    })
    await expect(tryActivateWaitingServiceWorker(50)).resolves.toBe(false)
    expect(waiting.postMessage).toHaveBeenCalledWith({ type: 'SKIP_WAITING' })
  })
})

describe('runVersionGuard — رفع إشارة الألرت', () => {
  const LOCAL = '2026-11-20T00:00:00Z'
  const REMOTE = '2026-11-26T00:00:00Z'

  beforeEach(() => {
    resetStaleClientForTests()
    window.sessionStorage.clear()
    vi.stubGlobal('__BUILD_TIME__', LOCAL)
  })

  afterEach(() => {
    vi.unstubAllGlobals()
  })

  function stubRemoteBuild(buildTime: string) {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => ({
        ok: true,
        json: async () => ({ buildTime }),
      })),
    )
  }

  it('بناء مختلف وقد أعدنا التحميل لهذا الزوج → يرفع إشارة «عميل قديم»', async () => {
    stubRemoteBuild(REMOTE)
    window.sessionStorage.setItem(VERSION_RELOAD_MARK_KEY, versionPairKey(LOCAL, REMOTE))
    await runVersionGuard()
    expect(getStaleClientSnapshot()).toBe(true)
    expect(getUpdateFailedSnapshot()).toBe(false)
  })

  it('نفس الحالة + محاولة قسرية مسجلة لنفس البناء البعيد → يرفع «فشل التحديث» أيضاً (مخرج MR-D34)', async () => {
    stubRemoteBuild(REMOTE)
    window.sessionStorage.setItem(VERSION_RELOAD_MARK_KEY, versionPairKey(LOCAL, REMOTE))
    window.sessionStorage.setItem(VERSION_FORCE_MARK_KEY, REMOTE)
    await runVersionGuard()
    expect(getStaleClientSnapshot()).toBe(true)
    expect(getUpdateFailedSnapshot()).toBe(true)
  })

  it('محاولة قسرية لبناء بعيد آخر أقدم → إشارة فقط بلا «فشل تحديث»', async () => {
    stubRemoteBuild(REMOTE)
    window.sessionStorage.setItem(VERSION_RELOAD_MARK_KEY, versionPairKey(LOCAL, REMOTE))
    window.sessionStorage.setItem(VERSION_FORCE_MARK_KEY, '2026-11-21T00:00:00Z')
    await runVersionGuard()
    expect(getStaleClientSnapshot()).toBe(true)
    expect(getUpdateFailedSnapshot()).toBe(false)
  })

  it('نفس البناء → لا إشارة', async () => {
    stubRemoteBuild(LOCAL)
    await runVersionGuard()
    expect(getStaleClientSnapshot()).toBe(false)
  })

  it('بناء مختلف ولم نعد التحميل بعد → شفاء صامت (علامة + إعادة تحميل) بلا إشارة', async () => {
    stubRemoteBuild(REMOTE)
    await runVersionGuard()
    expect(getStaleClientSnapshot()).toBe(false)
    expect(window.sessionStorage.getItem(VERSION_RELOAD_MARK_KEY)).toBe(
      versionPairKey(LOCAL, REMOTE),
    )
  })
})

describe('checkForAppUpdate — فحص التحديث أثناء الجلسة', () => {
  const LOCAL = '2026-12-01T00:00:00Z'
  const REMOTE = '2026-12-01T01:00:00Z'

  beforeEach(() => {
    resetUpdateAvailableForTests()
    vi.stubGlobal('__BUILD_TIME__', LOCAL)
  })

  afterEach(() => {
    vi.unstubAllGlobals()
    resetUpdateAvailableForTests()
  })

  function stubRemoteBuild(buildTime: string | null) {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () =>
        buildTime === null
          ? { ok: false, json: async () => ({}) }
          : { ok: true, json: async () => ({ buildTime }) },
      ),
    )
  }

  it('نفس البناء → false وبلا إشارة', async () => {
    stubRemoteBuild(LOCAL)
    await expect(checkForAppUpdate()).resolves.toBe(false)
    expect(getUpdateAvailableSnapshot()).toBe(false)
  })

  it('بناء خادم أحدث → true + إشارة «نسخة جديدة جاهزة» — وبلا أي إعادة تحميل', async () => {
    stubRemoteBuild(REMOTE)
    await expect(checkForAppUpdate()).resolves.toBe(true)
    expect(getUpdateAvailableSnapshot()).toBe(true)
  })

  it('فشل جلب الختم (خادم بلا version.json) → false وبلا إشارة', async () => {
    stubRemoteBuild(null)
    await expect(checkForAppUpdate()).resolves.toBe(false)
    expect(getUpdateAvailableSnapshot()).toBe(false)
  })
})

describe('startUpdateWatcher — المراقب الساعي', () => {
  const LOCAL = '2026-12-01T00:00:00Z'

  beforeEach(() => {
    resetUpdateAvailableForTests()
    vi.stubGlobal('__BUILD_TIME__', LOCAL)
    vi.useFakeTimers()
  })

  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
    resetUpdateAvailableForTests()
  })

  it('يفحص كل فترة، وعند العودة للواجهة، ويتوقف بدالة الإيقاف', async () => {
    const fetchMock = vi.fn(async () => ({
      ok: true,
      json: async () => ({ buildTime: LOCAL }),
    }))
    vi.stubGlobal('fetch', fetchMock)
    const stop = startUpdateWatcher(1000)
    // لا فحص فوريًا عند البدء (فحص الإقلاع مسؤولية حارس النسخة)
    expect(fetchMock).not.toHaveBeenCalled()
    await vi.advanceTimersByTimeAsync(1000)
    expect(fetchMock).toHaveBeenCalledTimes(1)
    await vi.advanceTimersByTimeAsync(2000)
    expect(fetchMock).toHaveBeenCalledTimes(3)
    // العودة للواجهة تفحص فورًا
    Object.defineProperty(document, 'visibilityState', {
      value: 'visible',
      configurable: true,
    })
    document.dispatchEvent(new Event('visibilitychange'))
    await vi.advanceTimersByTimeAsync(0)
    expect(fetchMock).toHaveBeenCalledTimes(4)
    stop()
    await vi.advanceTimersByTimeAsync(5000)
    expect(fetchMock).toHaveBeenCalledTimes(4)
  })
})
