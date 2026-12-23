import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { EnrolPage } from './EnrolPage'

// اختبارات نموذج صفحة الحجز العامة (ملاحظتا مالك 2026-11-28):
// ١) حالة النموذج الحالية موثقة كما هي — تقليص الحقول للثلاثة المطلوبة
//    (اسم ولي الأمر + موبايله + موبايل الطالب) محجوب بعقد الخادم الحالي
//    (لا أعمدة/وسائط لها في group_waitlist وenrolment_submit_by_token)
//    ويحتاج مهاجرة — انظر جسم الـ PR.
// ٢) التحقق على مستوى الحقل: خطأ الرقم الناقص يظهر تحت خانة الرقم نفسها
//    مع aria-invalid، لا رسالة نموذج عامة.

const fetchEnrolPage = vi.fn()
const submitBooking = vi.fn()

vi.mock('./api', async (importActual) => {
  const actual = await importActual<typeof import('./api')>()
  return {
    ...actual,
    fetchEnrolPage: (...args: unknown[]) => fetchEnrolPage(...args),
    submitBooking: (...args: unknown[]) => submitBooking(...args),
  }
})

const PAGE_DATA = {
  brand: { name: 'سنتر النور', logo_url: null, accent: null },
  groups: [
    { id: 'g1', name: 'مجموعة السبت', days: [6], start_time: '17:00', duration_minutes: 60 },
    { id: 'g2', name: 'مجموعة الاثنين', days: [1], start_time: '19:00', duration_minutes: 90 },
  ],
}

function renderPage(entry = '/book?t=tok123') {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
      <MemoryRouter initialEntries={[entry]}>
        <EnrolPage />
      </MemoryRouter>
    </QueryClientProvider>,
  )
}

async function renderForm() {
  renderPage()
  return {
    name: await screen.findByLabelText(t('enrol.pageStudentNameLabel')),
    phone: screen.getByLabelText(t('enrol.pageGuardianPhoneLabel')),
    group: screen.getByLabelText(t('enrol.pageGroupLabel')),
  }
}

function submit() {
  fireEvent.click(screen.getByRole('button', { name: new RegExp(t('enrol.pageSubmitAction')) }))
}

afterEach(() => {
  cleanup()
})

beforeEach(() => {
  fetchEnrolPage.mockReset().mockResolvedValue(PAGE_DATA)
  submitBooking.mockReset().mockResolvedValue(undefined)
})

describe('EnrolPage — حقول النموذج الحالية (توثيق ما قبل التقليص المحجوب)', () => {
  it('يعرض اسم الطالب وموبايل ولي الأمر والمجموعة والحصة التجريبية والملاحظات', async () => {
    const { name, phone, group } = await renderForm()
    expect(name).toBeInTheDocument()
    expect(phone).toBeInTheDocument()
    expect(group).toBeInTheDocument()
    expect(screen.getByLabelText(new RegExp(t('enrol.pageTrialLabel')))).toBeInTheDocument()
    expect(screen.getByLabelText(t('enrol.pageNoteLabel'))).toBeInTheDocument()
    // خيارات المجموعات تأتي من سياق الصفحة (رمز السنتر)
    expect(screen.getByRole('option', { name: /مجموعة السبت/ })).toBeInTheDocument()
    expect(screen.getByRole('option', { name: /مجموعة الاثنين/ })).toBeInTheDocument()
  })
})

describe('EnrolPage — رابط مجموعة مخصص (بند المالك 29)', () => {
  it('‏?g= بيظبّط المجموعة ويقفل حقلها مع ملحوظة التخصيص', async () => {
    renderPage('/book?t=tok123&g=g2')
    const group = (await screen.findByLabelText(
      t('enrol.pageGroupLabel'),
    )) as HTMLSelectElement
    await waitFor(() => expect(group.value).toBe('g2'))
    expect(group).toBeDisabled()
    expect(screen.getByText(t('enrol.pageGroupLockedNote'))).toBeInTheDocument()
  })

  it('معرّف مجموعة غريب بيُتجاهل: الحقل مفتوح وبلا اختيار', async () => {
    renderPage('/book?t=tok123&g=nope')
    const group = (await screen.findByLabelText(
      t('enrol.pageGroupLabel'),
    )) as HTMLSelectElement
    await waitFor(() =>
      expect(screen.getByRole('option', { name: /مجموعة السبت/ })).toBeInTheDocument(),
    )
    expect(group.value).toBe('')
    expect(group).not.toBeDisabled()
    expect(screen.queryByText(t('enrol.pageGroupLockedNote'))).not.toBeInTheDocument()
  })
})

describe('EnrolPage — كود الدولة على صفحة الحجز (2026-12-18)', () => {
  async function pickCountry(optionName: RegExp) {
    fireEvent.click(screen.getByRole('button', { name: new RegExp(t('students.guardianCountryCode')) }))
    fireEvent.click(await screen.findByRole('option', { name: optionName }))
  }

  it('رقم سعودي: الإرسال بـ +966 (كان بيترفض قبل المنتقي)', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'سارة أحمد' } })
    await pickCountry(/السعودية/)
    fireEvent.change(phone, { target: { value: '512345678' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await waitFor(() => expect(submitBooking).toHaveBeenCalledTimes(1))
    expect(submitBooking).toHaveBeenCalledWith(
      'tok123',
      expect.objectContaining({ guardianPhone: '+966512345678' }),
    )
  })

  it('رقم بريطاني: الإرسال بـ +44', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'سارة أحمد' } })
    await pickCountry(/المملكة المتحدة/)
    fireEvent.change(phone, { target: { value: '7700 900123' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await waitFor(() => expect(submitBooking).toHaveBeenCalledTimes(1))
    expect(submitBooking).toHaveBeenCalledWith(
      'tok123',
      expect.objectContaining({ guardianPhone: '+447700900123' }),
    )
  })

  it('رقم غلط على نفس الدولة: خطأ تحت خانة الرقم وبلا إرسال', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'سارة أحمد' } })
    await pickCountry(/السعودية/)
    fireEvent.change(phone, { target: { value: '123' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await screen.findByText(t('students.formGuardianPhoneError'))
    expect(phone).toHaveAttribute('aria-invalid', 'true')
    expect(submitBooking).not.toHaveBeenCalled()
  })

  it('رقم مصري قديم محلي (بصفر) ما زال يُقبل ويُطبَّع لـ +20', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'أحمد محمد علي' } })
    fireEvent.change(phone, { target: { value: '01001234567' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await waitFor(() => expect(submitBooking).toHaveBeenCalledTimes(1))
    expect(submitBooking).toHaveBeenCalledWith(
      'tok123',
      expect.objectContaining({ guardianPhone: '+201001234567' }),
    )
  })
})

describe('EnrolPage — التحقق على مستوى الحقل (ملاحظة مالك 2026-11-28)', () => {
  it('رقم ناقص: الخطأ تحت خانة الرقم نفسها مع aria-invalid — بلا إرسال وبلا خطأ عام', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'أحمد محمد علي' } })
    fireEvent.change(phone, { target: { value: '0100' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    const alert = await screen.findByText(t('students.formGuardianPhoneError'))
    expect(alert).toBeInTheDocument()
    expect(phone).toHaveAttribute('aria-invalid', 'true')
    expect(name).not.toHaveAttribute('aria-invalid')
    expect(group).not.toHaveAttribute('aria-invalid')
    // تنبيه واحد فقط (خطأ الحقل) — لا رسالة نموذج عامة مكررة
    expect(screen.getAllByRole('alert')).toHaveLength(1)
    expect(submitBooking).not.toHaveBeenCalled()
  })

  it('تعديل الرقم بعد الخطأ يمسح خطأ الحقل فوراً', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'أحمد محمد علي' } })
    fireEvent.change(phone, { target: { value: '0100' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await screen.findByText(t('students.formGuardianPhoneError'))
    fireEvent.change(phone, { target: { value: '01001234567' } })
    expect(screen.queryByText(t('students.formGuardianPhoneError'))).not.toBeInTheDocument()
    expect(phone).not.toHaveAttribute('aria-invalid')
  })

  it('اسم قصير: الخطأ على حقل الاسم نفسه', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'اب' } })
    fireEvent.change(phone, { target: { value: '01001234567' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await screen.findByText(t('enrol.pageNameError'))
    expect(name).toHaveAttribute('aria-invalid', 'true')
    expect(phone).not.toHaveAttribute('aria-invalid')
    expect(submitBooking).not.toHaveBeenCalled()
  })

  it('بلا مجموعة: الخطأ على حقل المجموعة نفسه', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'أحمد محمد علي' } })
    fireEvent.change(phone, { target: { value: '01001234567' } })
    submit()
    await screen.findByText(t('enrol.pageGroupError'))
    expect(group).toHaveAttribute('aria-invalid', 'true')
    expect(submitBooking).not.toHaveBeenCalled()
  })

  it('كل الحقول سليمة: الإرسال يمر للـ RPC بالقيم المُطبَّعة وينتهي بشاشة النجاح', async () => {
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'أحمد محمد علي' } })
    fireEvent.change(phone, { target: { value: '0100 123 4567' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await waitFor(() => expect(submitBooking).toHaveBeenCalledTimes(1))
    expect(submitBooking).toHaveBeenCalledWith(
      'tok123',
      expect.objectContaining({
        studentName: 'أحمد محمد علي',
        guardianPhone: '+201001234567',
        groupId: 'g1',
      }),
    )
    expect(await screen.findByText(t('enrol.pageDoneTitle'))).toBeInTheDocument()
  })

  it('رفض خادمي «invalid phone» يرجع لحقل الرقم لا لرسالة عامة', async () => {
    submitBooking.mockRejectedValue(new Error('invalid phone'))
    const { name, phone, group } = await renderForm()
    fireEvent.change(name, { target: { value: 'أحمد محمد علي' } })
    fireEvent.change(phone, { target: { value: '01001234567' } })
    fireEvent.change(group, { target: { value: 'g1' } })
    submit()
    await screen.findByText(t('students.formGuardianPhoneError'))
    expect(phone).toHaveAttribute('aria-invalid', 'true')
    expect(screen.getAllByRole('alert')).toHaveLength(1)
  })
})
