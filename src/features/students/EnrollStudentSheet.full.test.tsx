import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import type { GroupRow, StudentRow } from '../../types/database'
import { EnrollStudentSheet } from './EnrollStudentSheet'

// عيب e2e ١١ ديسمبر: «مجموعة سعتها ٢ وفيها ٢، تضيف طالب تالت → الحوار
// بيقفل ومفيش رسالة». الحارس الخادمي (0147) بقى يرفض على الجدول نفسه،
// والاختبار ده بيقفل الطبقة التانية: الشيت لازم يعرض الرسالة ويفضل مفتوح.

const group = {
  id: 'g-1',
  teacher_id: 't-1',
  name: 'مجموعة السبت',
  capacity: 2,
  price: 300,
  billing_type: 'monthly_fixed',
  archived_at: null,
} as unknown as GroupRow

const student = { id: 's-1', name: 'طالب جديد', public_code: 'ABC123', paused: false } as unknown as StudentRow

const upsert = vi.hoisted(() => ({ mutateAsync: vi.fn(), isPending: false }))
// 12 Dec 2026: الشيت بقى بينشئ طالب جديد ويسجّله في نفس الخطوة، فبيستدعي
// useCreateStudentWithEnrollments كمان. الموك لازم يوفّر كل export بيستخدمه
// المكوّن، وإلا vitest بيرمي عند التحميل. مفيش أي تغيير في كود التطبيق.
const createStudent = vi.hoisted(() => ({ mutateAsync: vi.fn(), isPending: false }))

vi.mock('./hooks', () => ({
  useUpsertEnrollment: () => upsert,
  useCreateStudentWithEnrollments: () => createStudent,
}))

afterEach(() => {
  cleanup()
  upsert.mutateAsync.mockReset()
})

describe('EnrollStudentSheet — مجموعة ممتلئة (عيب ١١ ديسمبر)', () => {
  it('رفض السعة بيظهر كرسالة والشيت ما بيقفلش', async () => {
    const message = t('students.enrollGroupFull', { capacity: 2 })
    upsert.mutateAsync.mockRejectedValue(new Error(message))
    const onClose = vi.fn()
    render(
      <EnrollStudentSheet
        onClose={onClose}
        teacherId="t-1"
        groups={[group]}
        students={[student]}
        fixedGroupId="g-1"
        fixedStudentId="s-1"
      />,
    )
    fireEvent.click(screen.getByRole('button', { name: t('students.enrollSubmit') }))
    await waitFor(() => expect(screen.getByText(message)).toBeTruthy())
    expect(onClose).not.toHaveBeenCalled()
  })

  it('نجاح التسجيل بيقفل الشيت', async () => {
    upsert.mutateAsync.mockResolvedValue({ id: 'e-1' })
    const onClose = vi.fn()
    render(
      <EnrollStudentSheet
        onClose={onClose}
        teacherId="t-1"
        groups={[group]}
        students={[student]}
        fixedGroupId="g-1"
        fixedStudentId="s-1"
      />,
    )
    fireEvent.click(screen.getByRole('button', { name: t('students.enrollSubmit') }))
    await waitFor(() => expect(onClose).toHaveBeenCalled())
  })
})
