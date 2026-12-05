import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { AssessmentFormSheet } from './sheets'
import type { AssessmentRow, GroupRow, ScoreRow } from '../../types/database'

// خفض النهائية تحت أعلى درجة محفوظة (MR-D81): في وضع التعديل يعرض
// نموذج التقييم خطأ حقل النهائية ويعطّل الحفظ — عبر محاكاة خطافات
// الوحدة (الدرجات المحفوظة تأتي من useAssessmentScores القائم).
const scoresState = { rows: [] as ScoreRow[] }

vi.mock('./hooks', () => ({
  useAssessmentScores: () => ({ data: scoresState.rows, isPending: false }),
  useCreateAssessment: () => ({ mutate: vi.fn(), isPending: false, isError: false }),
  useUpdateAssessment: () => ({ mutate: vi.fn(), isPending: false, isError: false }),
  useDeleteAssessment: () => ({ mutate: vi.fn(), isPending: false, isError: false }),
  useQuestions: () => ({ data: [], isPending: false }),
  useAddQuestion: () => ({ mutate: vi.fn(), isPending: false }),
  useDeleteQuestion: () => ({ mutate: vi.fn(), isPending: false }),
  useUpdateQuestion: () => ({ mutate: vi.fn(), isPending: false }),
}))

vi.mock('../../components/ui/toast', () => ({
  useToast: () => vi.fn(),
}))

const group = {
  id: 'g1',
  teacher_id: 't1',
  name: 'مجموعة السبت',
  archived_at: null,
} as unknown as GroupRow

const initial: AssessmentRow = {
  id: 'a1',
  teacher_id: 't1',
  group_id: 'g1',
  title: 'امتحان تجريبي',
  type: 'exam',
  assess_date: '2026-11-17',
  max_score: 20,
  pass_score: 10,
  created_at: '2026-11-17T00:00:00.000Z',
  updated_at: '2026-11-17T00:00:00.000Z',
}

const scoreRow = (score: number): ScoreRow =>
  ({
    teacher_id: 't1',
    assessment_id: 'a1',
    student_id: `s-${score}`,
    score,
    source: 'manual',
    exam_attempt_id: null,
    created_at: '2026-11-17T00:00:00.000Z',
    updated_at: '2026-11-17T00:00:00.000Z',
  }) as ScoreRow

function maxInput(): HTMLElement {
  return screen.getByLabelText(t('grades.formMaxLabel'))
}

function saveButton(): HTMLButtonElement {
  return screen.getByRole('button', {
    name: new RegExp(t('grades.formSaveEdit')),
  }) as HTMLButtonElement
}

describe('AssessmentFormSheet — النهائية لا تنزل تحت أعلى درجة محفوظة (MR-D81)', () => {
  afterEach(() => cleanup())

  beforeEach(() => {
    scoresState.rows = [scoreRow(12), scoreRow(18)]
  })

  it('خفض النهائية 20 ← 15 وأعلى درجة محفوظة 18: خطأ الحقل يظهر والحفظ يتعطّل', () => {
    render(
      <AssessmentFormSheet teacherId="t1" groups={[group]} initial={initial} onClose={() => {}} />,
    )
    fireEvent.change(maxInput(), { target: { value: '15' } })
    expect(
      screen.getByText(t('grades.maxBelowRecordedScore', { top: '18', max: '15' })),
    ).toBeTruthy()
    expect(saveButton().disabled).toBe(true)
  })

  it('نهائية 20 فوق أعلى درجة محفوظة: لا خطأ والحفظ متاح', () => {
    render(
      <AssessmentFormSheet teacherId="t1" groups={[group]} initial={initial} onClose={() => {}} />,
    )
    expect(screen.queryByText(/أقل من أعلى درجة محفوظة/)).toBeNull()
    expect(saveButton().disabled).toBe(false)
  })

  it('بلا درجات محفوظة: خفض النهائية حر وبلا خطأ', () => {
    scoresState.rows = []
    render(
      <AssessmentFormSheet teacherId="t1" groups={[group]} initial={initial} onClose={() => {}} />,
    )
    fireEvent.change(maxInput(), { target: { value: '15' } })
    expect(screen.queryByText(/أقل من أعلى درجة محفوظة/)).toBeNull()
    expect(saveButton().disabled).toBe(false)
  })

  it('وضع الإنشاء لا يتأثر: نهائية 15 مع درجات تقييم آخر لا تُظهر الخطأ', () => {
    render(<AssessmentFormSheet teacherId="t1" groups={[group]} onClose={() => {}} />)
    fireEvent.change(screen.getByLabelText(t('grades.formTitleLabel')), {
      target: { value: 'امتحان جديد' },
    })
    fireEvent.change(maxInput(), { target: { value: '15' } })
    expect(screen.queryByText(/أقل من أعلى درجة محفوظة/)).toBeNull()
    const createBtn = screen.getByRole('button', {
      name: new RegExp(t('grades.formCreate')),
    }) as HTMLButtonElement
    expect(createBtn.disabled).toBe(false)
  })
})

describe('AssessmentFormSheet — عنوان فاضي له رسالته (MR-D109)', () => {
  afterEach(() => cleanup())

  beforeEach(() => {
    scoresState.rows = []
  })

  it('قبل لمس الحقل: لا رسالة خطأ رغم فراغ العنوان', () => {
    render(<AssessmentFormSheet teacherId="t1" groups={[group]} onClose={() => {}} />)
    expect(screen.queryByText(t('grades.formTitleRequired'))).toBeNull()
  })

  it('بعد لمس الحقل وتركه فاضياً: رسالة «العنوان مطلوب» تظهر', () => {
    render(<AssessmentFormSheet teacherId="t1" groups={[group]} onClose={() => {}} />)
    const titleInput = screen.getByLabelText(t('grades.formTitleLabel'))
    fireEvent.focus(titleInput)
    fireEvent.blur(titleInput)
    expect(screen.getByText(t('grades.formTitleRequired'))).toBeTruthy()
  })

  it('كتابة عنوان بعد اللمس تزيل الرسالة', () => {
    render(<AssessmentFormSheet teacherId="t1" groups={[group]} onClose={() => {}} />)
    const titleInput = screen.getByLabelText(t('grades.formTitleLabel'))
    fireEvent.blur(titleInput)
    fireEvent.change(titleInput, { target: { value: 'امتحان' } })
    expect(screen.queryByText(t('grades.formTitleRequired'))).toBeNull()
  })
})
