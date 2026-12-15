import { beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { fmtScore, maxBelowRecordedScoreError, parseScoreRaw, passPctOf, pctOf, pctTone, questionInputError, scoreWaUrl, updateAssessment, updateQuestion, validateAssessmentFields, validateAssessmentInput, validateQuestionInput, validateScoreEntries } from './api'
import type { RosterStudent } from '../attendance/api'
import type { AssessmentInput, AssessmentQuestionRow, QuestionInput } from '../../types/database'

describe('نسب الدرجات', () => {
  it('pctOf يقرب للنسبة الصحيحة، وnull عند نهاية صفرية', () => {
    expect(pctOf(50, 100)).toBe(50)
    expect(pctOf(1, 3)).toBe(33)
    expect(pctOf(10, 0)).toBeNull()
    expect(pctOf(10, -5)).toBeNull()
  })
  it('passPctOf', () => {
    expect(passPctOf({ max_score: 100, pass_score: 60 })).toBe(60)
    expect(passPctOf({ max_score: 0, pass_score: 0 })).toBe(0)
  })
  it('pctTone: نجاح/تحذير/منخفض/بلا', () => {
    const a = { max_score: 100, pass_score: 60 }
    expect(pctTone(75, a)).toBe('ok')
    expect(pctTone(55, a)).toBe('warn')
    expect(pctTone(40, a)).toBe('bad')
    expect(pctTone(null, a)).toBe('none')
  })
  it('fmtScore بلا كسور زائدة', () => {
    expect(fmtScore(20)).toBe('20')
    expect(fmtScore(12.5)).toBe('12.5')
    expect(fmtScore(12.25)).toBe('12.25')
  })
})

describe('scoreWaUrl — رابط درجة واتساب (PAT-4أ)', () => {
  const student: RosterStudent = {
    id: 's1',
    name: 'أحمد سمير',
    public_code: 'ST-1',
    phone: '01001234567',
    guardian_name: 'محمد سمير',
    guardian_phone: '01112223334',
  }
  const assessment = { title: 'اختبار نوفمبر', max_score: 20 }
  const textOf = (url: string | null): string =>
    decodeURIComponent((url ?? '').split('?text=')[1] ?? '')

  it('النص الحرفي §5.6: الدرجة والنهائية والنسبة', () => {
    const url = scoreWaUrl(student, undefined, assessment, 15)
    expect(url?.startsWith('https://wa.me/201112223334?text=')).toBe(true)
    expect(textOf(url)).toBe('أهلاً محمد سمير، درجة أحمد سمير في اختبار نوفمبر هي 15 من 20 (75%).')
  })
  it('درجة كسرية تُنسّق بلا أصفار زائدة ونسبتها مقربة', () => {
    expect(textOf(scoreWaUrl(student, undefined, assessment, 12.5))).toBe(
      'أهلاً محمد سمير، درجة أحمد سمير في اختبار نوفمبر هي 12.5 من 20 (63%).',
    )
  })
  it('رقم جهة الاتصال المرتبطة يتقدّم', () => {
    const url = scoreWaUrl(student, { name: 'فاطمة علي', phone: '01099998888' }, assessment, 20)
    expect(url?.startsWith('https://wa.me/201099998888?text=')).toBe(true)
    expect(textOf(url)).toContain('أهلاً فاطمة علي،')
    expect(textOf(url)).toContain('(100%)')
  })
  it('null عند غياب أي رقم صالح', () => {
    const noPhones: RosterStudent = { ...student, guardian_phone: null, phone: null }
    expect(scoreWaUrl(noPhones, undefined, assessment, 15)).toBeNull()
  })
  it('نهائية صفر: النسبة تسقط لصفر ولا تنكسر الرسالة — تعميق PAT-4', () => {
    expect(textOf(scoreWaUrl(student, undefined, { title: 'اختبار', max_score: 0 }, 0))).toContain(
      '(0%)',
    )
  })
})

describe('parseScoreRaw — تحليل خام حقل الدرجة (MR-D26)', () => {
  it('فارغ = مسح صالح، ورقم عادي وعشري يمرّان', () => {
    expect(parseScoreRaw('')).toEqual({ score: null, valid: true })
    expect(parseScoreRaw('   ')).toEqual({ score: null, valid: true })
    expect(parseScoreRaw('25')).toEqual({ score: 25, valid: true })
    expect(parseScoreRaw(' 12.5 ')).toEqual({ score: 12.5, valid: true })
    expect(parseScoreRaw('0')).toEqual({ score: 0, valid: true })
  })
  it('شرطة وحيدة وسالب = غير صالح (لا يُقرأ مسحاً أبداً)', () => {
    expect(parseScoreRaw('-')).toEqual({ score: null, valid: false })
    expect(parseScoreRaw('-5')).toEqual({ score: null, valid: false })
    expect(parseScoreRaw('abc')).toEqual({ score: null, valid: false })
  })
  it('أرقام عربية مشرقية تُقبل: «١٨» = 18 و«١٢٫٥» = 12.5 (MR-D80)', () => {
    expect(parseScoreRaw('١٨')).toEqual({ score: 18, valid: true })
    expect(parseScoreRaw('١٢٫٥')).toEqual({ score: 12.5, valid: true })
    expect(parseScoreRaw('٠')).toEqual({ score: 0, valid: true })
  })
  it('أرقام ممتدة/فارسية تُقبل، وخليط لاتيني/عربي يُقرأ كاملاً (MR-D80)', () => {
    expect(parseScoreRaw('۱۸')).toEqual({ score: 18, valid: true })
    expect(parseScoreRaw('۱۲٫۵')).toEqual({ score: 12.5, valid: true })
    expect(parseScoreRaw('1٨')).toEqual({ score: 18, valid: true })
  })
  it('فاصلة آلاف عربية تُحذف، وقيم فاسدة/سالبة بالأرقام العربية لسه مرفوضة (MR-D80)', () => {
    expect(parseScoreRaw('١٬٢٥٠')).toEqual({ score: 1250, valid: true })
    expect(parseScoreRaw('-٥')).toEqual({ score: null, valid: false })
    expect(parseScoreRaw('١٨ درجة')).toEqual({ score: null, valid: false })
  })
  it('1e3 يُقرأ 1000 حرفياً — فيُرفض برسالة النهائية عند الحفظ لا بصمت', () => {
    expect(parseScoreRaw('1e3')).toEqual({ score: 1000, valid: true })
    expect(validateScoreEntries([{ studentId: 'a', score: 1000 }], 20)).toEqual({
      studentId: 'a',
      score: 1000,
    })
  })
})

describe('validateScoreEntries — حد النهائية (3A-913)', () => {
  it('درجات داخل الحد + مسح (null) تمر', () => {
    expect(
      validateScoreEntries(
        [
          { studentId: 'a', score: 20 },
          { studentId: 'b', score: 0 },
          { studentId: 'c', score: 12.5 },
          { studentId: 'd', score: null },
        ],
        20,
      ),
    ).toBeNull()
  })
  it('30/20 تُرفض — أول مخالف يُعاد', () => {
    expect(
      validateScoreEntries(
        [
          { studentId: 'a', score: 15 },
          { studentId: 'b', score: 30 },
        ],
        20,
      ),
    ).toEqual({ studentId: 'b', score: 30 })
  })
  it('25/20 تُرفض (الحالة المرصودة: عرض 125٪)', () => {
    expect(validateScoreEntries([{ studentId: 'a', score: 25 }], 20)).toEqual({
      studentId: 'a',
      score: 25,
    })
  })
  it('سالب وNaN مرفوضان', () => {
    expect(validateScoreEntries([{ studentId: 'a', score: -1 }], 20)).toEqual({
      studentId: 'a',
      score: -1,
    })
    expect(validateScoreEntries([{ studentId: 'a', score: Number.NaN }], 20)).toEqual({
      studentId: 'a',
      score: Number.NaN,
    })
  })
})

describe('validateAssessmentInput — درجة النجاح ≤ النهائية (3A-928)', () => {
  it('الحالة المرصودة حية: نهائية 20 ونجاح 30 تُرفض برسالة واضحة', () => {
    expect(validateAssessmentInput({ max_score: 20, pass_score: 30 })).toBe(
      t('grades.passAboveMax', { pass: '30', max: '20' }),
    )
  })
  it('نجاح مساوٍ للنهائية أو أقل منها يمر', () => {
    expect(validateAssessmentInput({ max_score: 20, pass_score: 20 })).toBeNull()
    expect(validateAssessmentInput({ max_score: 20, pass_score: 10 })).toBeNull()
    expect(validateAssessmentInput({ max_score: 20, pass_score: 0 })).toBeNull()
  })
  it('نهائية صفر/سالبة/NaN مرفوضة', () => {
    expect(validateAssessmentInput({ max_score: 0, pass_score: 0 })).toBe(t('grades.maxScoreInvalid'))
    expect(validateAssessmentInput({ max_score: -5, pass_score: 0 })).toBe(t('grades.maxScoreInvalid'))
    expect(validateAssessmentInput({ max_score: Number.NaN, pass_score: 0 })).toBe(t('grades.maxScoreInvalid'))
  })
  it('نجاح سالب/NaN مرفوض', () => {
    expect(validateAssessmentInput({ max_score: 20, pass_score: -1 })).toBe(t('grades.passScoreInvalid'))
    expect(validateAssessmentInput({ max_score: 20, pass_score: Number.NaN })).toBe(t('grades.passScoreInvalid'))
  })
  it('نهائية ضخمة مرفوضة قبل أي كتابة (MR-D24): العمود numeric(8,2) كان يفشل بخطأ حفظ عام', () => {
    expect(validateAssessmentInput({ max_score: 1000000000, pass_score: 10 })).toBe(
      t('grades.maxScoreTooLarge', { max: '1000' }),
    )
    expect(validateAssessmentInput({ max_score: 1001, pass_score: 10 })).toBe(
      t('grades.maxScoreTooLarge', { max: '1000' }),
    )
    // (QA-3) ١٠٬٠٠٠ كان بيتقبل قبل كده — دلوقتي مرفوض
    expect(validateAssessmentInput({ max_score: 10000, pass_score: 10 })).toBe(
      t('grades.maxScoreTooLarge', { max: '1000' }),
    )
    expect(validateAssessmentInput({ max_score: 1000, pass_score: 10 })).toBeNull()
  })
})

describe('validateAssessmentFields — خطأ كل حقل على حدة (MR-D24)', () => {
  it('نهائية سالبة تظهر في حقل النهائية فقط، والنجاح سليم', () => {
    expect(validateAssessmentFields({ max_score: -5, pass_score: 0 })).toEqual({
      maxError: t('grades.maxScoreInvalid'),
      passError: null,
    })
  })
  it('نجاح سالب يظهر في حقل النجاح فقط، والنهائية سليمة', () => {
    expect(validateAssessmentFields({ max_score: 20, pass_score: -1 })).toEqual({
      maxError: null,
      passError: t('grades.passScoreInvalid'),
    })
  })
  it('نهائية ضخمة تظهر في حقل النهائية فقط', () => {
    expect(validateAssessmentFields({ max_score: 999999, pass_score: 10 })).toEqual({
      maxError: t('grades.maxScoreTooLarge', { max: '1000' }),
      passError: null,
    })
  })
  it('قيم سليمة: لا أخطاء', () => {
    expect(validateAssessmentFields({ max_score: 20, pass_score: 10 })).toEqual({
      maxError: null,
      passError: null,
    })
  })
})

describe('validateQuestionInput — قواعد نموذج السؤال (3A-952)', () => {
  it('سؤال صالح (mcq وessay) بلا أخطاء — ودرجة 0 صالحة', () => {
    expect(validateQuestionInput({ text: 'ما عاصمة مصر؟', points: 2 })).toEqual({})
    expect(validateQuestionInput({ text: 'اشرح الدرس', points: 0 })).toEqual({})
  })
  it('نص فارغ أو مسافات فقط = خطأ حقل النص', () => {
    expect(validateQuestionInput({ text: '', points: 1 })).toEqual({
      text: t('grades.builderTextRequired'),
    })
    expect(validateQuestionInput({ text: '   ', points: 1 })).toEqual({
      text: t('grades.builderTextRequired'),
    })
  })
  it('درجة سالبة أو NaN = خطأ حقل الدرجة', () => {
    expect(validateQuestionInput({ text: 'س؟', points: -1 })).toEqual({
      points: t('grades.builderPointsInvalid'),
    })
    expect(validateQuestionInput({ text: 'س؟', points: Number.NaN })).toEqual({
      points: t('grades.builderPointsInvalid'),
    })
  })
  it('خطآن معاً يُعادان معاً — كل حقل على حدة', () => {
    expect(validateQuestionInput({ text: '', points: -1 })).toEqual({
      text: t('grades.builderTextRequired'),
      points: t('grades.builderPointsInvalid'),
    })
  })
})

describe('questionInputError — أول خطأ حقل', () => {
  it('بلا أخطاء = null', () => {
    expect(questionInputError({})).toBeNull()
  })
  it('النص يتقدّم على الدرجة', () => {
    expect(questionInputError({ text: 'نص', points: 'درجة' })).toBe('نص')
    expect(questionInputError({ points: 'درجة' })).toBe('درجة')
  })
})

// --- تعديل سؤال في مكانه (3A-952): محاكاة سلسلة postgrest لـ update ---
const h = vi.hoisted(() => ({
  updateCalls: 0,
  updatePayload: null as Record<string, unknown> | null,
  updateRow: null as Record<string, unknown> | null,
  updateError: null as unknown,
  eqCalls: [] as Array<[string, unknown]>,
  scoreRows: [] as Array<Record<string, unknown>>,
  scoresError: null as unknown,
  scoreEqCalls: [] as Array<[string, unknown]>,
}))

vi.mock('../../lib/supabase', () => {
  function chain() {
    const c: Record<string, unknown> = {}
    c.update = (payload: Record<string, unknown>) => {
      h.updateCalls++
      h.updatePayload = payload
      return c
    }
    c.select = () => c
    c.eq = (col: string, val: unknown) => {
      h.eqCalls.push([col, val])
      return c
    }
    c.single = async () => ({ data: h.updateRow, error: h.updateError })
    return c
  }
  // قراءة scores في updateAssessment (MR-D81): السلسلة تُنتَظر مباشرة
  // (thenable) كما في supabase-js — بلا .single()
  function scoresChain() {
    const c: Record<string, unknown> = {}
    c.select = () => c
    c.eq = (col: string, val: unknown) => {
      h.scoreEqCalls.push([col, val])
      return c
    }
    c.then = (resolve: (v: { data: unknown; error: unknown }) => unknown) =>
      resolve({ data: h.scoreRows, error: h.scoresError })
    return c
  }
  return {
    db: () => ({
      from: (table: string) => (table === 'scores' ? scoresChain() : chain()),
    }),
  }
})

describe('updateQuestion — تعديل في مكانه (3A-952)', () => {
  const row = (overrides: Partial<AssessmentQuestionRow> = {}): Record<string, unknown> => ({
    id: 'q1',
    teacher_id: 't1',
    assessment_id: 'a1',
    position: 2,
    type: 'mcq',
    text: 'نص جديد',
    options: ['أ', 'ب', 'ج'],
    correct_answer: 'ب',
    points: 3,
    created_at: '2026-11-01T00:00:00.000Z',
    ...overrides,
  })
  const validInput: QuestionInput = {
    type: 'mcq',
    text: 'نص جديد',
    options: ['أ', 'ب', 'ج'],
    correct_answer: 'ب',
    points: 3,
  }

  beforeEach(() => {
    h.updateCalls = 0
    h.updatePayload = null
    h.updateRow = row()
    h.updateError = null
    h.eqCalls = []
  })

  it('يحدّث الصف نفسه: نفس الـ id والـ position، والحمولة هي المدخل فقط', async () => {
    const out = await updateQuestion('t1', 'q1', validInput)
    expect(out.id).toBe('q1')
    expect(out.position).toBe(2)
    expect(out.text).toBe('نص جديد')
    expect(out.points).toBe(3)
    expect(out.options).toEqual(['أ', 'ب', 'ج'])
    // الحمولة لا تحمل id ولا position ولا teacher_id — لا حذف ولا إعادة إضافة
    expect(h.updatePayload).toEqual(validInput)
    expect(h.eqCalls).toContainEqual(['teacher_id', 't1'])
    expect(h.eqCalls).toContainEqual(['id', 'q1'])
  })

  it('مدخل غير صالح يُرفض قبل أي استدعاء للقاعدة', async () => {
    await expect(
      updateQuestion('t1', 'q1', { ...validInput, text: '   ' }),
    ).rejects.toThrow(t('grades.builderTextRequired'))
    await expect(
      updateQuestion('t1', 'q1', { ...validInput, points: -2 }),
    ).rejects.toThrow(t('grades.builderPointsInvalid'))
    expect(h.updateCalls).toBe(0)
  })

  it('خطأ القاعدة يُرمى (بلا ابتلاع صامت)', async () => {
    h.updateError = { code: '42501', message: 'permission denied' }
    await expect(updateQuestion('t1', 'q1', validInput)).rejects.toThrow()
    expect(h.updateCalls).toBe(1)
  })
})

describe('maxBelowRecordedScoreError — قاعدة النهائية فوق الدرجات المحفوظة (MR-D81)', () => {
  it('نهائية أقل من أعلى درجة محفوظة = رسالة تذكر القيمتين', () => {
    expect(maxBelowRecordedScoreError(15, 18)).toBe(
      t('grades.maxBelowRecordedScore', { top: '18', max: '15' }),
    )
  })
  it('نهائية تساوي أعلى درجة أو تتجاوزها = لا خطأ', () => {
    expect(maxBelowRecordedScoreError(18, 18)).toBeNull()
    expect(maxBelowRecordedScoreError(20, 18)).toBeNull()
  })
  it('بلا درجات محفوظة (null) = لا خطأ مهما كانت النهائية', () => {
    expect(maxBelowRecordedScoreError(5, null)).toBeNull()
  })
})

describe('updateAssessment — خفض النهائية تحت درجة محفوظة ممنوع (MR-D81)', () => {
  const assessmentRow = (max: number): Record<string, unknown> => ({
    id: 'a1',
    teacher_id: 't1',
    group_id: 'g1',
    title: 'امتحان تجريبي',
    type: 'exam',
    assess_date: '2026-11-17',
    max_score: max,
    pass_score: 10,
    created_at: '2026-11-17T00:00:00.000Z',
    updated_at: '2026-11-17T00:00:00.000Z',
  })
  const input = (max: number): AssessmentInput => ({
    group_id: 'g1',
    title: 'امتحان تجريبي',
    type: 'exam',
    assess_date: '2026-11-17',
    max_score: max,
    pass_score: 10,
  })

  beforeEach(() => {
    h.updateCalls = 0
    h.updatePayload = null
    h.updateRow = assessmentRow(20)
    h.updateError = null
    h.eqCalls = []
    h.scoreRows = []
    h.scoresError = null
    h.scoreEqCalls = []
  })

  it('الحالة المرصودة حية: أعلى درجة 18 ونهائية جديدة 15 تُرفض بالرسالة وبلا أي تحديث', async () => {
    h.scoreRows = [{ score: 12 }, { score: 18 }, { score: 9 }]
    await expect(updateAssessment('t1', 'a1', input(15))).rejects.toThrow(
      t('grades.maxBelowRecordedScore', { top: '18', max: '15' }),
    )
    expect(h.updateCalls).toBe(0)
    // القراءة مقيدة بالمدرس والتقييم معاً
    expect(h.scoreEqCalls).toContainEqual(['teacher_id', 't1'])
    expect(h.scoreEqCalls).toContainEqual(['assessment_id', 'a1'])
  })

  it('نهائية 18 تساوي أعلى درجة محفوظة: تُحفظ', async () => {
    h.scoreRows = [{ score: 18 }, { score: 7 }]
    h.updateRow = assessmentRow(18)
    const out = await updateAssessment('t1', 'a1', input(18))
    expect(h.updateCalls).toBe(1)
    expect(out.max_score).toBe(18)
  })

  it('لا درجات محفوظة أصلاً: خفض النهائية حر', async () => {
    h.scoreRows = []
    h.updateRow = assessmentRow(15)
    const out = await updateAssessment('t1', 'a1', input(15))
    expect(h.updateCalls).toBe(1)
    expect(out.max_score).toBe(15)
  })

  it('خطأ قراءة الدرجات يُرمى ولا يمرّ التحديث بصمت', async () => {
    h.scoresError = { code: '42501', message: 'permission denied' }
    await expect(updateAssessment('t1', 'a1', input(15))).rejects.toThrow()
    expect(h.updateCalls).toBe(0)
  })
})

describe('validateQuestionInput — درجة السؤال مقابل الدرجة النهائية (QA-3)', () => {
  it('سؤال بدرجة أكبر من النهائية مرفوض بالرقمين', () => {
    expect(validateQuestionInput({ text: 'س1', points: 30, max_score: 20 })).toEqual({
      points: t('grades.builderPointsAboveMax', { points: '30', max: '20' }),
    })
  })
  it('سؤال بدرجة = النهائية مقبول', () => {
    expect(validateQuestionInput({ text: 'س1', points: 20, max_score: 20 })).toEqual({})
  })
  it('لو الدرجة النهائية لسه صفر (مش متحددة) مفيش قفل', () => {
    expect(validateQuestionInput({ text: 'س1', points: 30, max_score: 0 })).toEqual({})
  })
  it('لو الدرجة النهائية مش متمررة أصلًا مفيش قفل', () => {
    expect(validateQuestionInput({ text: 'س1', points: 30 })).toEqual({})
  })
})
