import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { cleanup, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { GradesPage } from './GradesPage'
import type { AssessmentListItem } from './api'

// تنظيم بطاقة الامتحان (بند مالك 2026-12-01): سطر أول شهر الامتحان
// («امتحان نوفمبر») وقصاده شارة النسبة — سطر تانٍ المادة (عنوان
// الامتحان نفسه) وقصادها الدرجة النهائية — والباقي تحت، والعناوين
// ما بتتقصّش. (أصل تقسيم العنوان سطرين: توجيه مالك 2026-11-30.)
const listState = { items: [] as AssessmentListItem[] }

vi.mock('../../hooks/useCurrentTeacher', () => ({
  useCurrentTeacher: () => ({ status: 'ready', teacherId: 'teacher-1', role: 'owner' }),
}))
vi.mock('./hooks', () => ({
  GRADES: 'grades',
  useAssessments: () => ({ data: listState.items, isPending: false, error: null }),
}))
vi.mock('../groups/hooks', () => ({
  useGroups: () => ({ data: [], isPending: false, error: null }),
}))
vi.mock('../students/hooks', () => ({ SG: 'students' }))
vi.mock('./sheets', () => ({ AssessmentFormSheet: () => null }))

function item(partial: Partial<AssessmentListItem>): AssessmentListItem {
  return {
    id: 'a1',
    teacher_id: 'teacher-1',
    group_id: 'g1',
    title: 'امتحان نوفمبر — الشغل والطاقة',
    type: 'exam',
    assess_date: '2026-11-17',
    max_score: 20,
    pass_score: 10,
    created_at: '2026-11-17T00:00:00.000Z',
    updated_at: '2026-11-17T00:00:00.000Z',
    group_name: 'مجموعة السبت',
    scored_count: 5,
    avg_pct: 85,
    questions_count: 0,
    ...partial,
  }
}

function renderPage() {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter>
        <GradesPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('GradesPage — بطاقة الامتحان بتنظيم بند المالك 2026-12-01', () => {
  afterEach(() => cleanup())

  it('الشهر سطر أول والمادة سطر تانٍ — صفّان منفصلان لا كتلة واحدة', () => {
    listState.items = [item({})]
    renderPage()
    const head = screen.getByText('امتحان نوفمبر')
    const rest = screen.getByText('الشغل والطاقة')
    expect(head).not.toBe(rest)
    expect(rest.parentElement).not.toBe(head.parentElement)
    expect(screen.queryByText('امتحان نوفمبر — الشغل والطاقة')).toBeNull()
  })

  it('النسبة قصاد الشهر في سطره، والدرجة النهائية قصاد المادة في سطرها', () => {
    listState.items = [item({})]
    renderPage()
    const head = screen.getByText('امتحان نوفمبر')
    const badge = screen.getByText('متوسط 85%')
    expect(badge.parentElement).toBe(head.parentElement)
    const rest = screen.getByText('الشغل والطاقة')
    const max = screen.getByText('النهائية 20')
    expect(max.parentElement).toBe(rest.parentElement)
  })

  it('سطر البيانات تحت بلا الدرجة النهائية (مكانها السطر التاني)', () => {
    listState.items = [item({})]
    renderPage()
    const meta = screen.getByText(/مجموعة السبت/)
    expect(meta.textContent).not.toContain('النهائية')
  })

  it('بلا فاصل مكتوب: السطر الثاني يبدأ بعد اسم الشهر («امتحان نوفمبر الشامل»)', () => {
    listState.items = [item({ id: 'a2', title: 'امتحان نوفمبر الشامل' })]
    renderPage()
    expect(screen.getByText('امتحان نوفمبر')).toBeTruthy()
    expect(screen.getByText('الشامل')).toBeTruthy()
    expect(screen.queryByText('امتحان نوفمبر الشامل')).toBeNull()
  })

  it('«شهر أكتوبر»: السطر الأول يشمل كلمة شهر', () => {
    listState.items = [item({ id: 'a5', title: 'امتحان شهر أكتوبر — التيار الكهربي', assess_date: '2026-10-25' })]
    renderPage()
    expect(screen.getByText('امتحان شهر أكتوبر')).toBeTruthy()
    expect(screen.getByText('التيار الكهربي')).toBeTruthy()
  })

  it('واجب بلا شهر: السطر الثاني بعد الفاصل الصريح', () => {
    listState.items = [item({ id: 'a6', title: 'واجب — قوانين نيوتن', type: 'homework' })]
    renderPage()
    expect(screen.getByText('واجب')).toBeTruthy()
    expect(screen.getByText('قوانين نيوتن')).toBeTruthy()
  })

  it('عنوان بلا موضوع = سطر واحد، وبلا شارة متوسط عند غياب الدرجات', () => {
    listState.items = [item({ id: 'a3', title: 'امتحان نوفمبر', avg_pct: null, scored_count: 0 })]
    renderPage()
    expect(screen.getByText('امتحان نوفمبر')).toBeTruthy()
    expect(screen.queryByText(/متوسط/)).toBeNull()
  })

  it('عنوان طويل في السطر الثاني يظهر كاملاً بلا قصّ (لا truncate ولا line-clamp)', () => {
    const topic = 'مراجعة شاملة على قوانين نيوتن والشغل والطاقة والقدرة والحركة الدورانية'
    listState.items = [item({ id: 'a4', title: `امتحان نوفمبر — ${topic}` })]
    renderPage()
    const rest = screen.getByText(topic)
    expect(rest.textContent).toBe(topic)
    expect(rest.className).not.toContain('truncate')
    expect(rest.className).not.toContain('line-clamp')
  })
})
