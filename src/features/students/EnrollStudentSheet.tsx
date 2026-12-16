import { useMemo, useState } from 'react'
import { UserPlus } from 'lucide-react'
import { Sheet } from '../../components/ui/Sheet'
import { Button } from '../../components/ui/Button'
import { Field, FormError, Select, TextInput } from '../../components/ui/form'
import type { GroupRow, StudentRow } from '../../types/database'
import { useCreateStudentWithEnrollments, useUpsertEnrollment } from './hooks'
import { t } from '../../i18n'
import { normalizeArabicNumberText } from '../../lib/digits'

/** (QA-1) رقم من نص قد يكون بأرقام مشرقية — تطبيع ثم تحليل */
const numOf = (v: string) => Number(normalizeArabicNumberText(v).trim())

interface EnrollStudentSheetProps {
  onClose: () => void
  teacherId: string
  groups: GroupRow[]
  students: StudentRow[]
  /** مثبّت من ملف الطالب: نسجّل هذا الطالب في مجموعة نختارها */
  fixedStudentId?: string
  /** مثبّت من تفاصيل المجموعة: نضيف طالباً نختاره لهذه المجموعة */
  fixedGroupId?: string
  /** معرّفات مستبعدة من الاختيار (مسجلون بالفعل) */
  excludeGroupIds?: Set<string>
  excludeStudentIds?: Set<string>
}

/**
 * تسجيل طالب في مجموعة مع سعر خاص اختياري (enrollments.price_override)
 * وعدد حصص مدفوعة مسبقاً لمجموعات per_session_prepaid فقط.
 */
export function EnrollStudentSheet({
  onClose,
  teacherId,
  groups,
  students,
  fixedStudentId,
  fixedGroupId,
  excludeGroupIds,
  excludeStudentIds,
}: EnrollStudentSheetProps) {
  const [studentId, setStudentId] = useState(fixedStudentId ?? '')
  const [groupId, setGroupId] = useState(fixedGroupId ?? '')
  const [price, setPrice] = useState('')
  const [prepaid, setPrepaid] = useState('')
  const [error, setError] = useState<string | null>(null)
  // 2026-12-12 (طلب المالك): «إضافة طالب» من صفحة المجموعة كانت تعرض
  // الطلاب الموجودين فقط — لا طريق لإنشاء طالب جديد من هنا. صار الشيت
  // ينشئ طالباً ويسجّله في نفس المجموعة بضغطة واحدة.
  const [newMode, setNewMode] = useState(false)
  const [newName, setNewName] = useState('')
  const upsert = useUpsertEnrollment(teacherId)
  const createStudent = useCreateStudentWithEnrollments(teacherId)

  const groupOptions = useMemo(
    () =>
      groups.filter(
        // المجموعة المؤرشفة لا تظهر كخيار تسجيل جديد (خطوة 10) —
        // إلا إن كانت هي المجموعة المثبتة من صفحتها (حالتها تُدار من هناك)
        (g) => !excludeGroupIds?.has(g.id) && (g.archived_at == null || g.id === fixedGroupId),
      ),
    [groups, excludeGroupIds, fixedGroupId],
  )
  const [studentQuery, setStudentQuery] = useState('')
  const studentOptions = useMemo(
    () => students.filter((s) => !s.paused && !excludeStudentIds?.has(s.id)),
    [students, excludeStudentIds],
  )
  // (QA-3 #3) القائمة كانت Select بكل الطلاب بلا بحث — مع عشرات الطلاب
  // الاختيار بيبقى تخمين. البحث بيفلتر بالاسم أو الكود.
  const visibleStudentOptions = useMemo(() => {
    const q = studentQuery.trim().toLowerCase()
    if (!q) return studentOptions
    return studentOptions.filter(
      (s) => s.name.toLowerCase().includes(q) || (s.public_code ?? '').toLowerCase().includes(q),
    )
  }, [studentOptions, studentQuery])
  const selectedGroup = groups.find((g) => g.id === groupId)

  const save = async () => {
    setError(null)
    if (!studentId) return setError(t('students.enrollStudentRequired'))
    if (!groupId) return setError(t('students.enrollGroupRequired'))
    const priceNum = price.trim() === '' ? null : numOf(price)
    if (priceNum !== null && (!Number.isFinite(priceNum) || priceNum < 0))
      return setError(t('students.enrollPriceError'))
    const prepaidNum = prepaid.trim() === '' ? null : numOf(prepaid)
    if (prepaidNum !== null && (!Number.isInteger(prepaidNum) || prepaidNum < 0))
      return setError(t('students.enrollPrepaidError'))
    try {
      await upsert.mutateAsync({
        student_id: studentId,
        group_id: groupId,
        price_override: priceNum,
        prepaid_sessions: selectedGroup?.billing_type === 'per_session_prepaid' ? prepaidNum : null,
      })
      onClose()
    } catch (e) {
      setError(e instanceof Error ? e.message : t('students.enrollError'))
    }
  }

  const saveNewStudent = async () => {
    setError(null)
    if (!newName.trim()) return setError(t('students.enrollNewNameRequired'))
    if (!groupId) return setError(t('students.enrollGroupRequired'))
    const priceNum = price.trim() === '' ? null : numOf(price)
    try {
      await createStudent.mutateAsync({
        input: {
          name: newName.trim(),
          grade: null,
          school: null,
          phone: null,
          guardian_name: null,
          guardian_phone: null,
          level_note: null,
          paused: false,
        },
        enrollments: [
          {
            group_id: groupId,
            price_override: priceNum,
            prepaid_sessions:
              selectedGroup?.billing_type === 'per_session_prepaid'
                ? prepaid.trim() === ''
                  ? null
                  : numOf(prepaid)
                : null,
          },
        ],
        requestToken: `enroll-new-${groupId}-${newName.trim()}`,
      })
      onClose()
    } catch (e) {
      setError(e instanceof Error ? e.message : t('students.enrollError'))
    }
  }

  return (
    <Sheet
      open
      title={t('students.enrollTitle')}
      onClose={onClose}
      footer={
        <div className="flex gap-2">
          <Button
            full
            onClick={newMode ? saveNewStudent : save}
            disabled={upsert.isPending || createStudent.isPending}
          >
            <UserPlus size={18} />
            {upsert.isPending || createStudent.isPending
              ? t('groups.saving')
              : newMode
                ? t('students.enrollNewSubmit')
                : t('students.enrollSubmit')}
          </Button>
          <Button variant="ghost" onClick={onClose}>
            {t('groups.cancel')}
          </Button>
        </div>
      }
    >
      {!fixedStudentId && (
        <>
          <Field label={t('students.enrollStudentLabel')}>
            {newMode ? (
              <TextInput
                autoFocus
                placeholder={t('students.enrollNewNamePlaceholder')}
                value={newName}
                onChange={(e) => setNewName(e.target.value)}
              />
            ) : (
              <>
                <div className="mb-2">
                  <TextInput
                    type="search"
                    placeholder={t('students.enrollStudentSearchPlaceholder')}
                    value={studentQuery}
                    onChange={(e) => setStudentQuery(e.target.value)}
                  />
                </div>
                <Select value={studentId} onChange={(e) => setStudentId(e.target.value)}>
                <option value="">{t('students.enrollStudentPlaceholder')}</option>
                {visibleStudentOptions.map((s) => (
                  <option key={s.id} value={s.id}>
                    {t('students.enrollStudentOption', { name: s.name, code: s.public_code })}
                  </option>
                ))}
                </Select>
              </>
            )}
          </Field>
          <button
            type="button"
            onClick={() => {
              setNewMode((v) => !v)
              setError(null)
            }}
            className="mb-3 bg-transparent border-0 p-0 cursor-pointer text-primary font-bold text-[13.5px]"
          >
            {newMode ? t('students.enrollPickExisting') : t('students.enrollNewStudent')}
          </button>
        </>
      )}
      {!fixedGroupId && (
        <Field label={t('students.enrollGroupLabel')}>
          <Select value={groupId} onChange={(e) => setGroupId(e.target.value)}>
            <option value="">{t('students.enrollGroupPlaceholder')}</option>
            {groupOptions.map((g) => (
              <option key={g.id} value={g.id}>
                {g.name}
              </option>
            ))}
          </Select>
        </Field>
      )}
      <Field label={t('students.enrollPriceLabel')}>
        <TextInput type="text"
          
          min={0}
          inputMode="decimal"
          value={price}
          onChange={(e) => setPrice(e.target.value)}
          placeholder={selectedGroup ? String(selectedGroup.price) : ''}
        />
      </Field>
      {selectedGroup?.billing_type === 'per_session_prepaid' && (
        <Field label={t('students.enrollPrepaidLabel')}>
          <TextInput type="text"
            
            min={0}
            inputMode="numeric"
            value={prepaid}
            onChange={(e) => setPrepaid(e.target.value)}
          />
        </Field>
      )}
      {error && <FormError message={error} />}
    </Sheet>
  )
}
