import { describe, expect, it } from 'vitest'
import { pickActiveTeacher } from './useCurrentTeacher'

// QA-3: مالك السنتر اللي عنده عضوية فعّالة عند مدرّس آخر كان بيفتح على
// مساحة المساعد افتراضياً، فتختفي صفحات المالك («للمالك فقط» في حذف
// الحساب، و«إعدادات متقدمة» فاضية). الافتراضي الآن: السنتر المملوك،
// والاختيار المحفوظ من مبدّل المساحات يفضل يفوز عشان يبدّل لعضيته.
const UID = 'owner-uid'
const OWN = { id: UID }
const OWNER_ID = 'owner-qa1128a'
const MEMBERSHIP = { teacher_id: OWNER_ID }
const OTHER_MEMBERSHIP = { teacher_id: 'owner-second' }

describe('pickActiveTeacher — اختيار السنتر النشط', () => {
  it('مالك عنده عضوية بلا اختيار محفوظ يفتح على سنتره هو (QA-3)', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], null)
    expect(choice).toEqual({
      teacherId: UID,
      teacher: OWN,
      role: 'owner',
      member: null,
    })
    // الدور مالك ⇒ صفحات المالك ظاهرة (حذف الحساب، إعدادات متقدمة)
    expect(choice?.role).toBe('owner')
  })

  it('المالك الخالص بلا عضويات يفتح على سنتره هو', () => {
    const choice = pickActiveTeacher(UID, [OWN], [], null)
    expect(choice).toEqual({
      teacherId: UID,
      teacher: OWN,
      role: 'owner',
      member: null,
    })
  })

  it('المساعد الخالص بلا سنتر مملوك يفتح على أول عضوية', () => {
    const choice = pickActiveTeacher(UID, [], [MEMBERSHIP], null)
    expect(choice).toEqual({
      teacherId: OWNER_ID,
      teacher: null,
      role: 'assistant',
      member: MEMBERSHIP,
    })
  })

  it('الاختيار المحفوظ لسنتره الخاص يُحترم رغم وجود عضوية', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], UID)
    expect(choice).toEqual({
      teacherId: UID,
      teacher: OWN,
      role: 'owner',
      member: null,
    })
  })

  it('سنتر مملوك فاضي + عضوية فعّالة: يفتح على سنتر اللي دعاه (مساعد مدعوّ)', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], null, false)
    expect(choice).toEqual({
      teacherId: OWNER_ID,
      teacher: null,
      role: 'assistant',
      member: MEMBERSHIP,
    })
  })

  it('سنتر مملوك فاضي بلا عضويات: يفتح على سنتره هو', () => {
    const choice = pickActiveTeacher(UID, [OWN], [], null, false)
    expect(choice?.teacherId).toBe(UID)
    expect(choice?.role).toBe('owner')
  })

  it('الاختيار المحفوظ لعضوية يُحترم (المالك يقدر يبدّل لعضيته)', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], OWNER_ID)
    expect(choice).toEqual({
      teacherId: OWNER_ID,
      teacher: null,
      role: 'assistant',
      member: MEMBERSHIP,
    })
  })

  it('اختيار محفوظ لم يعد صالحاً يسقط على السنتر المملوك', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], 'deleted-centre')
    expect(choice).toEqual({
      teacherId: UID,
      teacher: OWN,
      role: 'owner',
      member: null,
    })
  })

  it('عضويات متعددة بلا سنتر مملوك: الأولى (الأقدم) تفوز', () => {
    const choice = pickActiveTeacher(UID, [], [MEMBERSHIP, OTHER_MEMBERSHIP], null)
    expect(choice?.teacherId).toBe(OWNER_ID)
    expect(choice?.member).toBe(MEMBERSHIP)
  })

  it('لا سنتر مملوك ولا عضوية: null (شاشة إعداد الحساب)', () => {
    expect(pickActiveTeacher(UID, [], [], null)).toBe(null)
  })

  it('سنتر مملوك ليس id = uid وبلا عضوية: الأقدم المملوك', () => {
    const second = { id: 'second-centre' }
    const choice = pickActiveTeacher(UID, [second], [], null)
    expect(choice).toEqual({
      teacherId: 'second-centre',
      teacher: second,
      role: 'owner',
      member: null,
    })
  })

  it('سنتر مملوك ليس id = uid مع عضوية: السنتر المملوك يفوز افتراضياً', () => {
    const second = { id: 'second-centre' }
    const choice = pickActiveTeacher(UID, [second], [MEMBERSHIP], null)
    expect(choice?.teacherId).toBe('second-centre')
    expect(choice?.role).toBe('owner')
  })
})
