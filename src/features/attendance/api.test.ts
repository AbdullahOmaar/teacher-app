import { describe, expect, it, vi } from 'vitest'
import {
  arrivalMessage,
  arrivalWaUrl,
  departureMessage,
  departureWaUrl,
  fetchSessionById,
  markAllPresentEntries,
  resolveGuardian,
  type ArrivalWaContext,
  type AttendanceValue,
  type RosterStudent,
} from './api'

const h = vi.hoisted(() => ({ row: null as unknown }))

vi.mock('../../lib/supabase', () => {
  // سلسلة استعلام وهمية لاختبار حارس fetchSessionById فقط: maybeSingle
  // تحلّ بالصف المضبوط من الاختبار.
  function makeChain() {
    const chain: Record<string, unknown> = {}
    chain.select = () => chain
    chain.eq = () => chain
    chain.gte = () => chain
    chain.lte = () => chain
    chain.order = () => chain
    chain.maybeSingle = async () => ({ data: h.row, error: null })
    chain.then = (resolve: (v: { data: unknown; error: null }) => void) => {
      resolve({ data: h.row, error: null })
    }
    return chain
  }
  return { db: () => ({ from: () => makeChain() }) }
})

// اختبارات بنّائي رسائل واتساب للوصول/المغادرة (PAT-4أ): النصوص من
// قاموس attendance حرفياً، والرقم بترتيب resolveGuardian (المرتبط ←
// guardian_phone ← موبايل الطالب)، وnull عند غياب أي رقم صالح.
const student: RosterStudent = {
  id: 's1',
  name: 'أحمد سمير',
  public_code: 'ST-1',
  phone: '01001234567',
  guardian_name: 'محمد سمير',
  guardian_phone: '01112223334',
}

const ctx: ArrivalWaContext = {
  sessionDate: '2026-11-22',
  groupName: 'مجموعة السبت',
  centreName: 'سنتر النور',
}

const textOf = (url: string | null): string =>
  decodeURIComponent((url ?? '').split('?text=')[1] ?? '')

describe('arrivalMessage / departureMessage — نصا الوصول والمغادرة', () => {
  it('الوصول باسم السنتر عند وجوده', () => {
    expect(arrivalMessage(student, undefined, ctx)).toBe(
      'أهلاً محمد سمير، نحيطكم علماً بوصول الطالب أحمد سمير إلى سنتر النور — حصة مجموعة السبت بتاريخ 2026-11-22.',
    )
  })
  it('المغادرة باسم السنتر عند وجوده', () => {
    expect(departureMessage(student, undefined, ctx)).toBe(
      'أهلاً محمد سمير، نحيطكم علماً بمغادرة الطالب أحمد سمير من سنتر النور — حصة مجموعة السبت بتاريخ 2026-11-22.',
    )
  })
  it('بلا اسم سنتر تسقط عبارة المكان كاملة', () => {
    const noCentre = { ...ctx, centreName: null }
    expect(arrivalMessage(student, undefined, noCentre)).toBe(
      'أهلاً محمد سمير، نحيطكم علماً بوصول الطالب أحمد سمير — حصة مجموعة السبت بتاريخ 2026-11-22.',
    )
    expect(departureMessage(student, undefined, noCentre)).toBe(
      'أهلاً محمد سمير، نحيطكم علماً بمغادرة الطالب أحمد سمير — حصة مجموعة السبت بتاريخ 2026-11-22.',
    )
  })
  it('اسم ولي الأمر المرتبط (guardians) يتقدّم على حقول الطالب', () => {
    const contact = { name: 'فاطمة علي', phone: '01099998888' }
    expect(arrivalMessage(student, contact, ctx)).toContain('أهلاً فاطمة علي،')
  })
  it('غياب اسم ولي الأمر: «ولي أمر {الاسم الأول}»', () => {
    const anon: RosterStudent = { ...student, guardian_name: null }
    expect(arrivalMessage(anon, undefined, ctx)).toContain('أهلاً ولي أمر أحمد،')
  })
})

describe('arrivalWaUrl / departureWaUrl — روابط wa.me', () => {
  it('الرقم من guardian_phone ويُحوَّل للصيغة الدولية', () => {
    const url = arrivalWaUrl(student, undefined, ctx)
    expect(url?.startsWith('https://wa.me/201112223334?text=')).toBe(true)
    expect(textOf(url)).toBe(arrivalMessage(student, undefined, ctx))
  })
  it('رقم جهة الاتصال المرتبطة يتقدّم على guardian_phone', () => {
    const url = departureWaUrl(student, { name: null, phone: '01099998888' }, ctx)
    expect(url?.startsWith('https://wa.me/201099998888?text=')).toBe(true)
    expect(textOf(url)).toBe(departureMessage(student, { name: null, phone: '01099998888' }, ctx))
  })
  it('يسقط لموبايل الطالب نفسه عند غياب رقمي ولي الأمر', () => {
    const noGuardian: RosterStudent = { ...student, guardian_phone: null }
    expect(arrivalWaUrl(noGuardian, undefined, ctx)?.startsWith('https://wa.me/201001234567?text=')).toBe(true)
  })
  it('null عند غياب أي رقم صالح', () => {
    const noPhones: RosterStudent = { ...student, guardian_phone: null, phone: null }
    expect(arrivalWaUrl(noPhones, undefined, ctx)).toBeNull()
    expect(departureWaUrl(noPhones, { name: null, phone: null }, ctx)).toBeNull()
    expect(arrivalWaUrl(noPhones, { name: null, phone: '  ' }, ctx)).toBeNull()
  })
})

describe('resolveGuardian — سلسلتا الأسبقية مباشرة (تعميق PAT-4)', () => {
  it('جهة الاتصال المرتبطة تتقدّم في الاسم والرقم معاً', () => {
    expect(resolveGuardian(student, { name: 'فاطمة علي', phone: '01099998888' })).toEqual({
      name: 'فاطمة علي',
      phone: '01099998888',
    })
  })
  it('جهة اتصال بلا اسم ولا رقم ترجع لحقول الطالب', () => {
    expect(resolveGuardian(student, { name: null, phone: null })).toEqual({
      name: 'محمد سمير',
      phone: '01112223334',
    })
  })
  it('اسم ولي أمر من مسافات فقط يُعامل غائباً → صيغة الاسم الأول', () => {
    const blank: RosterStudent = { ...student, guardian_name: '   ' }
    expect(resolveGuardian(blank, undefined).name).toBe('ولي أمر أحمد')
  })
  it('الرقم يسقط لموبايل الطالب عند غياب رقم ولي الأمر', () => {
    const noGuardianPhone: RosterStudent = { ...student, guardian_phone: null }
    expect(resolveGuardian(noGuardianPhone, undefined).phone).toBe('01001234567')
  })
  it('الاسم الأول يُستخرج رغم مسافات زائدة في اسم الطالب', () => {
    const spaced: RosterStudent = { ...student, name: 'أحمد  سمير  حسن', guardian_name: null }
    expect(resolveGuardian(spaced, undefined).name).toBe('ولي أمر أحمد')
  })
})

describe('اسم سنتر فارغ نصياً (تعميق PAT-4)', () => {
  it('centreName = "" يسقط عبارة المكان كالغائب تماماً', () => {
    const emptyCentre = { ...ctx, centreName: '' }
    expect(arrivalMessage(student, undefined, emptyCentre)).toBe(
      arrivalMessage(student, undefined, { ...ctx, centreName: null }),
    )
  })
})

describe('markAllPresentEntries — «الكل حاضر» لمن لا حالة لهم فقط (3A-925 بند ٣)', () => {
  const roster = [{ id: 's1' }, { id: 's2' }, { id: 's3' }, { id: 's4' }]
  const values: Record<string, AttendanceValue> = {
    s1: { status: null, homework_done: true, starred: false },
    s2: { status: 'a', homework_done: false, starred: false },
    s3: { status: 'p', homework_done: false, starred: true },
    s4: { status: null, homework_done: false, starred: false },
  }
  const valueOf = (id: string): AttendanceValue =>
    values[id] ?? { status: null, homework_done: false, starred: false }

  it('يعلّم غير المُعلَّمين فقط — الغائب والحاضر القائمان لا يُمَسّان', () => {
    const entries = markAllPresentEntries(roster, valueOf)
    expect(entries.map((e) => e.studentId)).toEqual(['s1', 's4'])
  })

  it('القيمة المبنية تحفظ الواجب/التمييز وتبدّل الحالة وحدها لحاضر', () => {
    const entries = markAllPresentEntries(roster, valueOf)
    expect(entries[0].value).toEqual({ status: 'p', homework_done: true, starred: false })
  })

  it('الكل مُعلَّم = لا مدخلات (لا كتابة ولا قائمة مزامنة)', () => {
    const allMarked = (_id: string): AttendanceValue => ({ status: 'l', homework_done: false, starred: false })
    expect(markAllPresentEntries(roster, allMarked)).toEqual([])
  })

  it('قائمة فارغة = لا مدخلات', () => {
    expect(markAllPresentEntries([], valueOf)).toEqual([])
  })
})

describe('fetchSessionById — حصة قبل إنشاء المجموعة لا تُفتح (MR-D25)', () => {
  it('يرجع null لحصة 2 أكتوبر في مجموعة أُنشئت 28 نوفمبر', async () => {
    h.row = {
      id: 's1', kind: 'regular',
      session_date: '2026-10-02',
      groups: { name: 'TEST5', room: null, created_at: '2026-11-28T15:14:57+00:00' },
    }
    await expect(fetchSessionById('t1', 's1')).resolves.toBeNull()
  })
  it('opens a manually added session before group creation', async () => {
    h.row = {
      id: 'extra1', kind: 'extra', session_date: '2026-12-10',
      groups: { name: 'QA', room: null, created_at: '2026-12-17T14:00:00Z' },
    }
    await expect(fetchSessionById('t1', 'extra1')).resolves.toMatchObject({ id: 'extra1' })
  })
  it('يرجع الحصة حين تكون في عمر المجموعة', async () => {
    h.row = {
      id: 's2',
      session_date: '2026-11-29',
      groups: { name: 'TEST5', room: null, created_at: '2026-11-28T15:14:57+00:00' },
    }
    const res = await fetchSessionById('t1', 's2')
    expect(res?.id).toBe('s2')
    expect(res?.group_name).toBe('TEST5')
  })
})
