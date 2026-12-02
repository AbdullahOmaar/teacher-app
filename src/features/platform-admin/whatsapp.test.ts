import { describe, expect, it } from 'vitest'
import {
  capUsageState,
  effectiveMonthlyCap,
  parseMonthlyCapInput,
  parsePlatformWhatsappOverview,
  validateWhatsappNumberInput,
} from './whatsapp'

describe('parsePlatformWhatsappOverview — تحويل حمولة 0119', () => {
  it('يحلّل الإعدادات والسناتر ويُسقط الصفوف المشوّهة', () => {
    const parsed = parsePlatformWhatsappOverview({
      settings: {
        registered: true,
        display_number: '+20 100 000 0000',
        phone_number_id: '15551230000',
        waba_id: 'WABA123',
        channel_enabled: true,
        auto_send_enabled: false,
        updated_at: '2026-12-02T00:00:00Z',
      },
      centres: [
        {
          teacher_id: 't1',
          display_name: 'سنتر أ',
          handle: 'centrea',
          channel_enabled: false,
          monthly_cap: 100,
          plan_messages_limit: 1000,
          messages_used: 42,
          own_number_configured: true,
          own_channel_enabled: true,
        },
        { teacher_id: 7, display_name: 'مشوّه' },
        { display_name: 'بلا معرّف' },
      ],
    })
    expect(parsed.settings).toEqual({
      registered: true,
      displayNumber: '+20 100 000 0000',
      phoneNumberId: '15551230000',
      wabaId: 'WABA123',
      channelEnabled: true,
      autoSendEnabled: false,
      updatedAt: '2026-12-02T00:00:00Z',
    })
    expect(parsed.centres).toHaveLength(1)
    expect(parsed.centres[0]).toEqual({
      teacherId: 't1',
      displayName: 'سنتر أ',
      handle: 'centrea',
      channelEnabled: false,
      monthlyCap: 100,
      planMessagesLimit: 1000,
      messagesUsed: 42,
      ownNumberConfigured: true,
      ownChannelEnabled: true,
    })
  })

  it('حمولة فارغة/غائبة تسقط إلى إعدادات غير مسجّلة وسناتر فارغة', () => {
    const empty = {
      settings: {
        registered: false,
        displayNumber: null,
        phoneNumberId: null,
        wabaId: null,
        channelEnabled: false,
        autoSendEnabled: false,
        updatedAt: null,
      },
      centres: [],
    }
    expect(parsePlatformWhatsappOverview(null)).toEqual(empty)
    expect(parsePlatformWhatsappOverview({})).toEqual(empty)
    expect(parsePlatformWhatsappOverview('x')).toEqual(empty)
  })

  it('قيم مشوّهة في العدّادات تسقط إلى null/0 لا أرقام مخترعة', () => {
    const parsed = parsePlatformWhatsappOverview({
      settings: {},
      centres: [
        {
          teacher_id: 't2',
          display_name: 'سنتر ب',
          monthly_cap: -5,
          plan_messages_limit: 'ألف',
          messages_used: 'كثير',
        },
      ],
    })
    expect(parsed.centres[0].monthlyCap).toBeNull()
    expect(parsed.centres[0].planMessagesLimit).toBeNull()
    expect(parsed.centres[0].messagesUsed).toBe(0)
    expect(parsed.centres[0].channelEnabled).toBe(false)
  })
})

describe('effectiveMonthlyCap — السقف الإداري فوق الباقة لا بديلاً عنها', () => {
  it('الأدنى بين السقفين هو الملزم', () => {
    expect(
      effectiveMonthlyCap({ monthlyCap: 100, planMessagesLimit: 1000 }),
    ).toBe(100)
    expect(
      effectiveMonthlyCap({ monthlyCap: 5000, planMessagesLimit: 1000 }),
    ).toBe(1000)
  })

  it('سقف واحد قائم يكفي؛ وغيابهما = بلا سقف', () => {
    expect(
      effectiveMonthlyCap({ monthlyCap: 250, planMessagesLimit: null }),
    ).toBe(250)
    expect(
      effectiveMonthlyCap({ monthlyCap: null, planMessagesLimit: 300 }),
    ).toBe(300)
    expect(
      effectiveMonthlyCap({ monthlyCap: null, planMessagesLimit: null }),
    ).toBeNull()
  })
})

describe('capUsageState — عتبتا 80% و100%', () => {
  it('تحت 80% سليم، وعندها تنبيه، وعند السقف بلوغ', () => {
    expect(capUsageState({ messagesUsed: 79, cap: 100 })).toEqual({
      percent: 79,
      level: 'ok',
    })
    expect(capUsageState({ messagesUsed: 80, cap: 100 })).toEqual({
      percent: 80,
      level: 'warn',
    })
    expect(capUsageState({ messagesUsed: 100, cap: 100 }).level).toBe('full')
    expect(capUsageState({ messagesUsed: 130, cap: 100 })).toEqual({
      percent: 130,
      level: 'full',
    })
  })

  it('بلا سقف: لا نسبة ولا مستوى خطر', () => {
    expect(capUsageState({ messagesUsed: 9999, cap: null })).toEqual({
      percent: null,
      level: 'ok',
    })
  })
})

describe('validateWhatsappNumberInput — الزوج يأتي معاً أو يُمسح معاً', () => {
  it('زوج كامل أو إفراغ كامل = صالح', () => {
    expect(
      validateWhatsappNumberInput({
        displayNumber: '+20 100',
        phoneNumberId: '123',
      }),
    ).toBe('ok')
    expect(
      validateWhatsappNumberInput({ displayNumber: '', phoneNumberId: '' }),
    ).toBe('ok')
    expect(
      validateWhatsappNumberInput({ displayNumber: '  ', phoneNumberId: ' ' }),
    ).toBe('ok')
  })

  it('نصف زوج يُرفض باتجاه النقص', () => {
    expect(
      validateWhatsappNumberInput({ displayNumber: '+20 100', phoneNumberId: '' }),
    ).toBe('phone-id-required')
    expect(
      validateWhatsappNumberInput({ displayNumber: '', phoneNumberId: '123' }),
    ).toBe('display-required')
  })
})

describe('parseMonthlyCapInput — نص الحقل إلى قيمة الإرسال', () => {
  it('فارغ = بلا سقف؛ رقم صحيح موجب = سقف', () => {
    expect(parseMonthlyCapInput('')).toEqual({ ok: true, value: null })
    expect(parseMonthlyCapInput('  ')).toEqual({ ok: true, value: null })
    expect(parseMonthlyCapInput('250')).toEqual({ ok: true, value: 250 })
    expect(parseMonthlyCapInput(' 1000000 ')).toEqual({
      ok: true,
      value: 1000000,
    })
  })

  it('صفر وسالب وكسور ونصوص وأكثر من الحد تُرفض', () => {
    expect(parseMonthlyCapInput('0')).toEqual({ ok: false })
    expect(parseMonthlyCapInput('-3')).toEqual({ ok: false })
    expect(parseMonthlyCapInput('2.5')).toEqual({ ok: false })
    expect(parseMonthlyCapInput('abc')).toEqual({ ok: false })
    expect(parseMonthlyCapInput('1000001')).toEqual({ ok: false })
  })
})
