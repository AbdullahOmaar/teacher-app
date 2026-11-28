import { describe, expect, it } from 'vitest'
import { pickActiveTeacher } from './useCurrentTeacher'

// سيناريو 46: مساعد له صف teachers خاص به (id = uid) وعضوية فعّالة
// عند مالك — الافتراضي (بلا اختيار محفوظ) مساحة عمل المالك، لا سنتره هو.
const UID = 'assistant-uid'
const OWN = { id: UID }
const OWNER_ID = 'owner-qa1128a'
const MEMBERSHIP = { teacher_id: OWNER_ID }
const OTHER_MEMBERSHIP = { teacher_id: 'owner-second' }

describe('pickActiveTeacher — اختيار السنتر النشط', () => {
  it('المساعد ذو الدورين بلا اختيار محفوظ يفتح على سنتر المالك (سيناريو 46)', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], null)
    expect(choice).toEqual({
      teacherId: OWNER_ID,
      teacher: null,
      role: 'assistant',
      member: MEMBERSHIP,
    })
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

  it('المساعد الخالص بلا صف خاص يفتح على أول عضوية', () => {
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

  it('الاختيار المحفوظ لعضوية يُحترم', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], OWNER_ID)
    expect(choice).toEqual({
      teacherId: OWNER_ID,
      teacher: null,
      role: 'assistant',
      member: MEMBERSHIP,
    })
  })

  it('اختيار محفوظ لم يعد صالحاً يسقط على عضوية المالك افتراضياً', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP], 'deleted-centre')
    expect(choice).toEqual({
      teacherId: OWNER_ID,
      teacher: null,
      role: 'assistant',
      member: MEMBERSHIP,
    })
  })

  it('عضويات متعددة: الأولى (الأقدم) تفوز', () => {
    const choice = pickActiveTeacher(UID, [OWN], [MEMBERSHIP, OTHER_MEMBERSHIP], null)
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

  it('سنتر مملوك ليس id = uid مع عضوية: العضوية تفوز افتراضياً', () => {
    const second = { id: 'second-centre' }
    const choice = pickActiveTeacher(UID, [second], [MEMBERSHIP], null)
    expect(choice?.teacherId).toBe(OWNER_ID)
    expect(choice?.role).toBe('assistant')
  })

  it('معرّف محفوظ يطابق سنتراً مملوكاً وعضوية معاً: السنتر المملوك أولاً (كما كان)', () => {
    const sameId = { id: OWNER_ID }
    const choice = pickActiveTeacher(UID, [sameId], [MEMBERSHIP], OWNER_ID)
    expect(choice?.role).toBe('owner')
    expect(choice?.teacherId).toBe(OWNER_ID)
  })
})
