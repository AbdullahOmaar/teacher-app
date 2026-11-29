import { describe, expect, it, vi } from 'vitest'
import { t } from '../i18n'
import {
  guardWrite,
  isActivationError,
  resolveActivationState,
} from './activationGate'

// بوابة التفعيل (0091 — 3A-956): منطق العميل الخالص — التفعيل الحاكم
// هو تفعيل مالك مساحة العمل النشطة، والحارس الاستباقي يقف عند رسالة
// التصميم الواحدة بلا أي تنفيذ.
describe('resolveActivationState — حلّ حالة التفعيل من الدور والمصدر', () => {
  it('مالك مفعّل: معروفة ومفعّلة من صف مدرّسه', () => {
    expect(
      resolveActivationState({ role: 'owner', ownAccountActivated: true }),
    ).toEqual({ known: true, activated: true })
  })

  it('مالك غير مفعّل: معروفة وغير مفعّلة', () => {
    expect(
      resolveActivationState({ role: 'owner', ownAccountActivated: false }),
    ).toEqual({ known: true, activated: false })
  })

  it('مالك بلا قيمة بعد (تحميل): غير معروفة', () => {
    expect(
      resolveActivationState({ role: 'owner', ownAccountActivated: null }),
    ).toEqual({ known: false, activated: false })
  })

  it('مساعد: تفعيل المضيف يحكم — مفعّل', () => {
    expect(
      resolveActivationState({ role: 'assistant', hostActivated: true }),
    ).toEqual({ known: true, activated: true })
  })

  it('مساعد تحت مالك غير مفعّل: غير مفعّلة ولو كان حسابه هو مفعّلاً', () => {
    expect(
      resolveActivationState({
        role: 'assistant',
        ownAccountActivated: true,
        hostActivated: false,
      }),
    ).toEqual({ known: true, activated: false })
  })

  it('مساعد بلا رد RPC بعد: غير معروفة', () => {
    expect(
      resolveActivationState({ role: 'assistant', hostActivated: null }),
    ).toEqual({ known: false, activated: false })
  })

  it('بلا دور (لا مساحة): غير معروفة', () => {
    expect(resolveActivationState({ role: null })).toEqual({
      known: false,
      activated: false,
    })
  })
})

describe('guardWrite — حارس الكتابة الاستباقي', () => {
  it('مفعّل: ينفّذ ولا يُظهر شيئاً', () => {
    const notify = vi.fn()
    expect(guardWrite({ known: true, activated: true }, notify)).toBe(true)
    expect(notify).not.toHaveBeenCalled()
  })

  it('غير مفعّل: لا تنفيذ + رسالة التصميم الواحدة من القاموس', () => {
    const notify = vi.fn()
    expect(guardWrite({ known: true, activated: false }, notify)).toBe(false)
    expect(notify).toHaveBeenCalledTimes(1)
    expect(notify).toHaveBeenCalledWith(t('common.accountNotActivated'))
    expect(notify.mock.calls[0][0]).toBe(
      'حسابك لسه مش مفعّل — في انتظار موافقة الإدارة',
    )
  })

  it('حالة غير معروفة (تحميل): يمرّ بلا إشعار — الخادم هو الحارس الأخير', () => {
    const notify = vi.fn()
    expect(guardWrite({ known: false, activated: false }, notify)).toBe(true)
    expect(notify).not.toHaveBeenCalled()
  })
})

describe('isActivationError — تمييز رفض البوابة القادم من الخادم', () => {
  it('Error برسالة العلّامة = رفض بوابة', () => {
    expect(isActivationError(new Error('account_not_activated'))).toBe(true)
  })

  it('كائن PostgREST بسيط برسالة العلّامة = رفض بوابة', () => {
    expect(
      isActivationError({ code: 'P0001', message: 'account_not_activated' }),
    ).toBe(true)
  })

  it('أخطاء أخرى ليست رفض بوابة', () => {
    expect(isActivationError(new Error('network unreachable'))).toBe(false)
    expect(isActivationError({ code: '23503', message: 'foreign key' })).toBe(false)
    expect(isActivationError(null)).toBe(false)
    expect(isActivationError(undefined)).toBe(false)
  })
})
