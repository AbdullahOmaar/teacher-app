/**
 * D140 — إضافة طالب من المساعد: مطابقة المجموعة حرفية بلا أي افتراضي،
 * والاسم اللاتيني يفضل زي ما المدرّس كتبه، وحدود الاسم تقف عند
 * «وموبايله/موبايله/في مجموعة»، والمجموعة المش موجودة تترفض بصوت عالي.
 *
 * المصدر: ماتريكس سبع حالات من جولة QA (2026-12-07) + قرار سند:
 * ممنوع أي «افتراضي = أول مجموعة»؛ اسم مجموعة مش متطابق = سؤال اختيار.
 */
import { describe, expect, it } from 'vitest'
import {
  DeterministicPlanner,
  extractAddedStudentName,
} from '../../../supabase/functions/assistant-chat/core'

const GROUPS = [
  { id: 'g3', name: 'TEST-QA-G3' },
  { id: 'phy', name: 'فيزياء — تالتة ثانوي (الاثنين والخميس)' },
]

const plan = (message: string) =>
  new DeterministicPlanner({ loadGroups: async () => GROUPS }).plan({
    message,
    teacherId: 't1',
    history: [],
  })

describe('D140 — اسم الطالب من النص الأصلي', () => {
  it('يقف عند «وموبايله» ويحفظ اللاتيني', () => {
    expect(extractAddedStudentName('ضيف طالب اسمه TEST-QA-A1 وموبايله 01099990021 في مجموعة TEST-QA-G3')).toBe('TEST-QA-A1')
  })

  it('يقف عند «موبايله» بلا واو', () => {
    expect(extractAddedStudentName('ضيف طالب TEST-QA-A3 موبايله 01099990023 في مجموعة TEST-QA-G3')).toBe('TEST-QA-A3')
  })

  it('يحفظ الجزء اللاتيني بعد اسم عربي', () => {
    expect(extractAddedStudentName('ضيف طالب أحمد TEST-QA-A5 وموبايله 01099990025 في مجموعة TEST-QA-G3')).toBe('أحمد TEST-QA-A5')
  })

  it('يقرأ الصيغة القصيرة بلا كلمة «طالب»', () => {
    expect(extractAddedStudentName('TEST-QA-A4 موبايل 01099990024 في TEST-QA-G3')).toBe('TEST-QA-A4')
  })
})

describe('D140 — المجموعة حرفية بلا افتراضي', () => {
  it('الحالة ١: اسم + وموبايله + في مجموعة TEST-QA-G3', async () => {
    const step = await plan('ضيف طالب اسمه TEST-QA-A1 وموبايله 01099990021 في مجموعة TEST-QA-G3')
    expect(step).toMatchObject({
      type: 'action',
      tool: 'add_student',
      payload: { name: 'TEST-QA-A1', group_id: 'g3', phone: '01099990021' },
    })
  })

  it('الحالة ٢: المجموعة الأول وبعدين الاسم', async () => {
    const step = await plan('في مجموعة TEST-QA-G3 ضيف طالب TEST-QA-A2 وموبايله 01099990022')
    expect(step).toMatchObject({ type: 'action', tool: 'add_student', payload: { name: 'TEST-QA-A2', group_id: 'g3' } })
  })

  it('الحالة ٣: بلا «في»', async () => {
    const step = await plan('ضيف طالب TEST-QA-A3 موبايله 01099990023 في مجموعة TEST-QA-G3')
    expect(step).toMatchObject({ type: 'action', tool: 'add_student', payload: { name: 'TEST-QA-A3', group_id: 'g3' } })
  })

  it('الحالة ٤: صيغة قصيرة «اسم موبايل … في TEST-QA-G3»', async () => {
    const step = await plan('TEST-QA-A4 موبايل 01099990024 في TEST-QA-G3')
    expect(step).toMatchObject({ type: 'action', tool: 'add_student', payload: { name: 'TEST-QA-A4', group_id: 'g3' } })
  })

  it('الحالة ٥: اسم عربي + لاتيني', async () => {
    const step = await plan('ضيف طالب أحمد TEST-QA-A5 وموبايله 01099990025 في مجموعة TEST-QA-G3')
    expect(step).toMatchObject({ type: 'action', tool: 'add_student', payload: { name: 'أحمد TEST-QA-A5', group_id: 'g3' } })
  })

  it('الحالة ٦: «في مجموعة اسمها TEST-QA-G3»', async () => {
    const step = await plan('ضيف طالب TEST-QA-A6 وموبايله 01099990026 في مجموعة اسمها TEST-QA-G3')
    expect(step).toMatchObject({ type: 'action', tool: 'add_student', payload: { name: 'TEST-QA-A6', group_id: 'g3' } })
  })

  it('الحالة ٧: مجموعة مش موجودة — رفض بصوت عالي وبأزرار، ومفيش افتراضي', async () => {
    const step = await plan('ضيف طالب TEST-QA-A7 وموبايله 01099990027 في مجموعة TEST-QA-G99')
    expect(step.type).toBe('answer')
    if (step.type !== 'answer') return
    expect(step.text).toContain('مش لاقي المجموعة')
    // الاقتراح ممنوع تماماً: مفيش أداة إضافة ومفيش مجموعة من عند المساعد
    expect(JSON.stringify(step)).not.toContain('add_student')
    const labels = (step.options ?? []).map((o) => o.label)
    expect(labels).toContain('TEST-QA-G3')
  })

  it('رسالة زر الاختيار ترجع لنفس الاسم والمجموعة (من غير تشويه ولا تكرار)', async () => {
    const step = await plan('ضيف طالب TEST-QA-A7 وموبايله 01099990027 في مجموعة TEST-QA-G99')
    expect(step.type).toBe('answer')
    if (step.type !== 'answer') return
    const g3 = (step.options ?? []).find((o) => o.label === 'TEST-QA-G3')
    expect(g3?.message).toBeTruthy()
    const g3Message = g3?.message
    if (!g3Message) throw new Error('زر اختيار بلا رسالة')
    const again = await plan(g3Message)
    expect(again).toMatchObject({
      type: 'action',
      tool: 'add_student',
      payload: { name: 'TEST-QA-A7', group_id: 'g3', phone: '01099990027' },
    })
  })

  it('مجموعة واحدة في السنتر مش كفاية لاختيار افتراضي', async () => {
    const only = new DeterministicPlanner({
      loadGroups: async () => [{ id: 'solo', name: 'مجموعة السبت' }],
    })
    const step = await only.plan({
      message: 'ضيف طالب كريم سامي وموبايله 01099990028',
      teacherId: 't1',
      history: [],
    })
    expect(step.type).toBe('answer')
    expect(JSON.stringify(step)).not.toContain('"group_id":"solo"')
  })
})

describe('D140 — استرداد عربي فقط مع عرض الاستبدال', () => {
  const arabicPlanner = (groups: { id: string; name: string }[]) =>
    new DeterministicPlanner({ loadGroups: async () => groups })

  it('غلطة إملائية عربية واضحة: تسترد بمرشّح واحد وتتعرض كاستبدال صريح', async () => {
    const step = await arabicPlanner([
      { id: 'sat', name: 'مجموعة السبت' },
      { id: 'sun', name: 'مجموعة الأحد' },
    ]).plan({ message: 'اضف طالب كريم سامي في مجوعة السبت', teacherId: 't1', history: [] })
    expect(step).toMatchObject({ type: 'action', tool: 'add_student', payload: { name: 'كريم سامي', group_id: 'sat' } })
    if (step.type !== 'action') return
    // الاستبدال مش مخفي: بيتعرض في البروبوزال
    expect(String(step.payload.group_recovered_from ?? '')).toContain('السبت')
  })

  it('مرشّحان عربيان قريبان: رفض وسؤال، مش اختيار', async () => {
    const step = await arabicPlanner([
      { id: 'sat', name: 'مجموعة السبت' },
      { id: 'sbt', name: 'مجموعة السبب' },
    ]).plan({ message: 'اضف طالب كريم سامي في مجوعة السبت', teacherId: 't1', history: [] })
    expect(JSON.stringify(step)).not.toContain('"group_id"')
  })

  it('الأسماء اللاتينية بلا أي استرداد — G99 مش قريبة من G3', async () => {
    const step = await plan('ضيف طالب TEST-QA-A9 وموبايله 01099990029 في مجموعة TEST-QA-G9')
    expect(JSON.stringify(step)).not.toContain('"group_id"')
  })
})
