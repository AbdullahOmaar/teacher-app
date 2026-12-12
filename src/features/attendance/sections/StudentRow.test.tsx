import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../../i18n'
import type { AttendanceValue, RosterStudent } from '../api'
import type { QueuedAttendanceItem } from '../offlineQueue'
import { StudentRow } from './StudentRow'

/**
 * تأكيد خطوتين قبل مسح تسجيل الانصراف (3A-911): المسح كان يمحو
 * سجلاً محفوظاً بضغطة واحدة على أيقونة 36px ملاصقة للنجمة، وتنبيه
 * «غادر» لولي الأمر لا يتراجع بالمسح. الضغطة الأولى تُسلّح فقط
 * والثانية على زر التأكيد النصي تنفّذ — وتسجيل الانصراف نفسه يبقى
 * بضغطة واحدة كما هو.
 */

const student: RosterStudent = {
  id: 'student-1',
  name: 'طالب تجريبي',
  public_code: 'ST-0001',
  phone: null,
  guardian_name: null,
  guardian_phone: null,
}

const presentValue: AttendanceValue = { status: 'p', homework_done: false, starred: false }

function renderRow(leftAt: string | undefined, onToggleLeft: (studentId: string) => void) {
  return render(
    <MemoryRouter>
      <StudentRow
        student={student}
        first
        value={presentValue}
        queueItem={undefined}
        leftAt={leftAt}
        flash={false}
        cancelled={false}
        online
        absenceWa={null}
        markLeftPending={false}
        clearLeftPending={false}
        onChangeValue={() => undefined}
        onToggleLeft={onToggleLeft}
      />
    </MemoryRouter>,
  )
}

describe('StudentRow — تأكيد مسح الانصراف بخطوتين (3A-911)', () => {
  afterEach(() => {
    cleanup()
  })

  it('الضغطة الأولى على زر التراجع تُسلّح فقط ولا تمسح', () => {
    const onToggleLeft = vi.fn()
    renderRow('2026-11-27T08:30:00.000Z', onToggleLeft)

    fireEvent.click(screen.getByRole('button', { name: t('attendance.undo') }))

    expect(onToggleLeft.mock.calls.length).toBe(0)
    expect(screen.getByRole('button', { name: t('attendance.undoConfirm') })).toBeTruthy()
  })

  it('الضغطة الثانية على زر التأكيد تمسح الانصراف مرة واحدة', () => {
    const onToggleLeft = vi.fn()
    renderRow('2026-11-27T08:30:00.000Z', onToggleLeft)

    fireEvent.click(screen.getByRole('button', { name: t('attendance.undo') }))
    fireEvent.click(screen.getByRole('button', { name: t('attendance.undoConfirm') }))

    expect(onToggleLeft.mock.calls.length).toBe(1)
    expect(onToggleLeft.mock.calls[0]?.[0]).toBe('student-1')
  })

  it('تسجيل الانصراف (بلا leftAt) يبقى بضغطة واحدة بلا تأكيد', () => {
    const onToggleLeft = vi.fn()
    renderRow(undefined, onToggleLeft)

    fireEvent.click(screen.getByRole('button', { name: t('attendance.markLeft') }))

    expect(onToggleLeft.mock.calls.length).toBe(1)
    expect(screen.queryByRole('button', { name: t('attendance.undoConfirm') })).toBeNull()
  })
})

/**
 * إخفاء «قيد الانتظار» بعد التسجيل (3A-949 بند 7 — قرار المالك):
 * كل تسجيل (حضور/غياب/نجمة) يمرّ بطابور المزامنة المحلي، فكانت
 * الشارة تظهر على الصف فور التسجيل وتبقى حتى اكتمال المزامنة.
 * القيمة المسجلة ظاهرة في مبدّل الحالة نفسه، فلا شارة انتظار على
 * الصف بعد الآن — وشارة «فشل الحفظ» وحدها تبقى لأنها خطأ يستلزم
 * فعلاً. عدّاد الانتظار الجماعي في شريط المزامنة لا يتغيّر.
 */
const queuedItem: QueuedAttendanceItem = {
  key: 'teacher-1:session-1:student-1',
  teacherId: 'teacher-1',
  sessionId: 'session-1',
  studentId: 'student-1',
  value: presentValue,
  queuedAt: 1730000000000,
  attempts: 0,
  lastError: null,
  failed: false,
}

function renderRowWithQueue(queueItem: QueuedAttendanceItem | undefined) {
  return render(
    <MemoryRouter>
      <StudentRow
        student={student}
        first
        value={presentValue}
        queueItem={queueItem}
        leftAt={undefined}
        flash={false}
        cancelled={false}
        online
        absenceWa={null}
        markLeftPending={false}
        clearLeftPending={false}
        onChangeValue={() => undefined}
        onToggleLeft={() => undefined}
      />
    </MemoryRouter>,
  )
}

describe('StudentRow — لا «قيد الانتظار» بعد التسجيل (3A-949)', () => {
  afterEach(() => {
    cleanup()
  })

  it('عنصر معلّق في طابور المزامنة بعد تسجيل الحضور: لا شارة انتظار، والحالة المسجلة ظاهرة في المبدّل', () => {
    renderRowWithQueue(queuedItem)

    expect(screen.queryByText('قيد الانتظار')).toBeNull()
    const presentRadio = screen.getByRole('radio', { name: 'حاضر' })
    expect(presentRadio.getAttribute('aria-checked')).toBe('true')
  })

  it('عنصر فشل حفظه نهائياً: شارة «فشل الحفظ» تبقى ظاهرة', () => {
    renderRowWithQueue({ ...queuedItem, attempts: 3, lastError: 'boom', failed: true })

    expect(screen.getByText(t('attendance.rowFailed'))).toBeTruthy()
    expect(screen.queryByText('قيد الانتظار')).toBeNull()
  })
})

// ===========================================================================
// OS-2016: صف فشل حفظه — زر إعادة محاولة من الصف نفسه بدل نص ساكت
// ===========================================================================
describe('StudentRow — إعادة محاولة الحفظ الفاشل (OS-2016)', () => {
  afterEach(() => {
    cleanup()
  })

  it('الصف الفاشل يعرض زر «إعادة المحاولة» وينادي المعالج', () => {
    const retry = vi.fn()
    render(
      <MemoryRouter>
        <StudentRow
          student={student}
          first
          value={presentValue}
          queueItem={{ ...queuedItem, attempts: 3, lastError: 'boom', failed: true }}
          leftAt={undefined}
          flash={false}
          cancelled={false}
          online
          absenceWa={null}
          markLeftPending={false}
          clearLeftPending={false}
          onChangeValue={() => undefined}
          onToggleLeft={() => undefined}
          onRetryFailed={retry}
        />
      </MemoryRouter>,
    )
    fireEvent.click(screen.getByRole('button', { name: /إعادة محاولة حفظ حضور/ }))
    expect(retry.mock.calls.length).toBe(1)
  })

  it('صف غير فاشل لا يعرض زر إعادة المحاولة', () => {
    renderRowWithQueue({ ...queuedItem, failed: false })
    expect(screen.queryByRole('button', { name: /إعادة محاولة حفظ حضور/ })).toBeNull()
  })
})
