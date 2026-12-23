import { useMemo, useRef, useState } from 'react'
import { Save } from 'lucide-react'
import { GuardianPhoneField } from '../../components/ui/GuardianPhoneField'
import { normalizeGuardianPhone } from '../../lib/guardianPhone'
import { Sheet } from '../../components/ui/Sheet'
import { Button } from '../../components/ui/Button'
import { Field, FormError, TextInput } from '../../components/ui/form'
import type { EnrollmentRow, GroupRow, StudentInput, StudentRow } from '../../types/database'
import {
  useCreateStudentWithEnrollments,
  useDeleteEnrollment,
  useUpdateStudent,
  useUpsertEnrollment,
} from './hooks'
import { findStudentPhoneClash, validateStudentName, validateStudentPhones, type AtomicEnrollmentInput, type StudentPhoneClash } from './api'
import { t } from '../../i18n'
import { normalizeArabicNumberText } from '../../lib/digits'

/** (QA-1) رقم من نص قد يكون بأرقام مشرقية — تطبيع ثم تحليل */
const numOf = (v: string) => Number(normalizeArabicNumberText(v).trim())

interface StudentFormSheetProps {
  onClose: () => void
  teacherId: string
  groups: GroupRow[]
  /** null = طالب جديد */
  initial: StudentRow | null
  initialEnrollments: EnrollmentRow[]
}

interface GroupDraft {
  checked: boolean
  price: string
  prepaid: string
}

/** توكن تكرار لكل فتح للفورم (MR-D116) — يوحّد الضغطتين في نداء واحد */
const newCreateToken = () =>
  typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
    ? crypto.randomUUID()
    : `${Date.now()}-${Math.random().toString(36).slice(2)}`

const emptyToNull = (v: string) => {
  const tok = v.trim()
  return tok === '' ? null : tok
}

/**
 * فورم طالب (جديد/تعديل) — حقول المواصفات §4 مودال student:
 * الاسم (إلزامي)، الصف، المدرسة، موبايل الطالب، ولي الأمر وموبايله،
 * ملاحظات المستوى، ولكل مجموعة: تفعيل + سعر خاص + حصص مدفوعة مسبقاً
 * (الأخير لمجموعات per_session_prepaid فقط).
 */
export function StudentFormSheet({
  onClose,
  teacherId,
  groups,
  initial,
  initialEnrollments,
}: StudentFormSheetProps) {
  const [name, setName] = useState(initial?.name ?? '')
  const [grade, setGrade] = useState(initial?.grade ?? '')
  const [school, setSchool] = useState(initial?.school ?? '')
  const [phone, setPhone] = useState(initial?.phone ?? '')
  const [guardianName, setGuardianName] = useState(initial?.guardian_name ?? '')
  const [guardianPhone, setGuardianPhone] = useState(initial?.guardian_phone ?? '')
  const [guardianCountry, setGuardianCountry] = useState('20')
  const [levelNote, setLevelNote] = useState(initial?.level_note ?? '')
  const [error, setError] = useState<string | null>(null)
  const [nameError, setNameError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  // (MR-D124) تحذير الرقم المكرر: بيتعرض مرة واحدة قبل الحفظ، والضغط
  // على «متأكد» بيكمّل — أي تغيير في الرقمين يرجع التحذير من جديد.
  const [phoneClash, setPhoneClash] = useState<StudentPhoneClash | null>(null)
  const confirmedClashKeyRef = useRef('')
  // حارس الضغطة المزدوجة (MR-D116): مرجع متزامن لا ينتظر إعادة العرض —
  // ضغطتان في نفس اللحظة تدخلان save معاً قبل أن يتعطّل الزر بـ saving،
  // فيسدّه هذا الحارس قبل أي كتابة، ويوحّدهما توكن التكرار أيضاً.
  const inFlightRef = useRef(false)
  const requestTokenRef = useRef<string>(newCreateToken())

  const [drafts, setDrafts] = useState<Record<string, GroupDraft>>(() => {
    const map: Record<string, GroupDraft> = {}
    for (const g of groups) {
      const enr = initialEnrollments.find((e) => e.group_id === g.id)
      map[g.id] = {
        checked: Boolean(enr),
        price: enr?.price_override != null ? String(enr.price_override) : '',
        prepaid: enr?.prepaid_sessions != null ? String(enr.prepaid_sessions) : '',
      }
    }
    return map
  })

  const createStudentWithEnrollments = useCreateStudentWithEnrollments(teacherId)
  const updateStudent = useUpdateStudent(teacherId)
  const upsertEnrollment = useUpsertEnrollment(teacherId)
  const deleteEnrollment = useDeleteEnrollment(teacherId)

  const existingByGroup = useMemo(
    () => new Map(initialEnrollments.map((e) => [e.group_id, e])),
    [initialEnrollments],
  )

  const patchDraft = (gid: string, patch: Partial<GroupDraft>) =>
    setDrafts((prev) => ({ ...prev, [gid]: { ...prev[gid], ...patch } }))

  const normalizedGuardian = normalizeGuardianPhone(guardianPhone, guardianCountry)
  const clashKey = `${emptyToNull(phone) ?? ''}|${normalizedGuardian ?? ''}`

  const save = async () => {
    setError(null)
    setNameError(null)
    if (!name.trim()) return setNameError(t('students.formNameRequired'))
    // طول الاسم له رسالته الخاصة (MR-D107): الخادم يرفض فوق 200 حرف
    // بإشارة مستقلة — والفحص هنا قبل أي طلب حتى لا تظهر «إلزامي» لاسم
    // موجود لكنه أطول من الحد.
    if (name.trim().length > 200) return setNameError(t('students.formNameTooLong'))
    // (طلب المالك 2026-12-11) أرقام/رموز بس في الاسم مرفوضة — كانت بتتحفظ
    const nameIssue = validateStudentName(name)
    if (nameIssue) return setNameError(nameIssue)
    if (guardianPhone.trim() && !normalizedGuardian) return setError(t('students.formGuardianPhoneError'))
    const input: StudentInput = {
      name: name.trim(),
      grade: emptyToNull(grade),
      school: emptyToNull(school),
      phone: emptyToNull(phone),
      guardian_name: emptyToNull(guardianName),
      guardian_phone: normalizedGuardian,
      level_note: emptyToNull(levelNote),
      paused: initial?.paused ?? false,
    }
    // تحقق فوري قبل أي طلب شبكة — نفس قاعدة واجهة الحفظ البرمجية.
    const phoneError = validateStudentPhones(input)
    if (phoneError) return setError(phoneError)
    // (MR-D124) الرقم المكرر كان بيتقبل بصمت — هنا تحذير صريح باسم
    // الطالب التاني وقرار للمدرس (مش منع: إخوات بيشاركوا رقم ولي الأمر).
    if (confirmedClashKeyRef.current !== clashKey) {
      const clash = await findStudentPhoneClash(teacherId, input, initial?.id)
      if (clash) {
        setPhoneClash(clash)
        return
      }
    }
    // تحقق الأسعار/الحصص قبل أي كتابة (كان داخل حلقة الحفظ بعد إنشاء
    // الطالب — فيُحفظ جزئياً قبل الرفض؛ الآن الرفض قبل أي كتابة).
    const enrolments: AtomicEnrollmentInput[] = []
    for (const g of groups) {
      const draft = drafts[g.id]
      if (!draft?.checked) continue
      const priceNum = draft.price.trim() === '' ? null : numOf(draft.price)
      if (priceNum !== null && (!Number.isFinite(priceNum) || priceNum < 0))
        return setError(t('students.formSpecialPriceError', { name: g.name }))
      const prepaidNum = draft.prepaid.trim() === '' ? null : numOf(draft.prepaid)
      if (prepaidNum !== null && (!Number.isInteger(prepaidNum) || prepaidNum < 0))
        return setError(t('students.formPrepaidError', { name: g.name }))
      enrolments.push({
        group_id: g.id,
        price_override: priceNum,
        prepaid_sessions: g.billing_type === 'per_session_prepaid' ? prepaidNum : null,
      })
    }
    // الحارس قبل أي كتابة: الضغطة الثانية في نفس اللحظة تخرج من هنا
    if (inFlightRef.current) return
    inFlightRef.current = true
    setSaving(true)
    try {
      if (initial) {
        // حماية تفاؤلية (MR-D15): الرفض عند تغيّر الصف في تبويب آخر.
        await updateStudent.mutateAsync({
          studentId: initial.id,
          input,
          expectedUpdatedAt: initial.updated_at,
        })
        // مزامنة التسجيلات مع حالة الـ checkboxes (تعديل طالب قائم —
        // الطالب موجود أصلاً فلا يتيم هنا).
        for (const g of groups) {
          const draft = drafts[g.id]
          const existing = existingByGroup.get(g.id)
          const enrolment = enrolments.find((e) => e.group_id === g.id)
          if (draft?.checked && enrolment) {
            await upsertEnrollment.mutateAsync({
              student_id: initial.id,
              ...enrolment,
            })
          } else if (existing) {
            await deleteEnrollment.mutateAsync(existing.id)
          }
        }
      } else {
        // إنشاء + تسجيل ذري (0082 — MR-D16): أي رفض يتراجع عن الكل.
        await createStudentWithEnrollments.mutateAsync({
          input,
          enrollments: enrolments,
          requestToken: requestTokenRef.current,
        })
      }
      onClose()
    } catch (e) {
      setError(e instanceof Error ? e.message : t('groups.formSaveError'))
    } finally {
      inFlightRef.current = false
      setSaving(false)
    }
  }

  return (
    <Sheet
      open
      title={initial ? t('students.formEditTitle') : t('students.fabNew')}
      onClose={onClose}
      footer={
        <div className="flex gap-2">
          <Button full onClick={save} disabled={saving}>
            <Save size={18} />
            {saving ? t('groups.saving') : t('groups.formSave')}
          </Button>
          <Button variant="ghost" onClick={onClose}>
            {t('groups.cancel')}
          </Button>
        </div>
      }
    >
      <h4 className="type-section mb-2">{t('students.formDataTitle')}</h4>
      <Field label={t('students.formNameLabel')} error={nameError}>
        <TextInput value={name} onChange={(e) => setName(e.target.value)} placeholder={t('students.formNamePlaceholder')} />
      </Field>
      <div className="grid grid-cols-2 gap-3">
        <Field label={t('students.gradeLabel')}>
          <TextInput value={grade} onChange={(e) => setGrade(e.target.value)} placeholder={t('students.formGradePlaceholder')} />
        </Field>
        <Field label={t('students.schoolLabel')}>
          <TextInput value={school} onChange={(e) => setSchool(e.target.value)} />
        </Field>
      </div>
      <Field label={t('students.studentPhoneLabel')}>
        <TextInput type="tel" dir="ltr" value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="01xxxxxxxxx" />
      </Field>
      <div className="grid grid-cols-1 gap-x-3 sm:grid-cols-2">
        <Field label={t('students.guardianLabel')}>
          <TextInput value={guardianName} onChange={(e) => setGuardianName(e.target.value)} placeholder={t('students.guardianLabel')} />
        </Field>
        <GuardianPhoneField label={t('students.guardianPhoneLabel')} value={guardianPhone}
          country={guardianCountry} onChange={setGuardianPhone} onCountryChange={setGuardianCountry} />
      </div>
      {phoneClash && (
        <div className="rounded-xl border border-bad/40 bg-bad-soft px-3 py-2 mb-3">
          <p className="text-[13px] font-semibold text-bad-text mt-0 mb-2">
            {t('students.formPhoneDuplicate', { name: phoneClash.name })}
          </p>
          <div className="flex gap-2">
            <Button
              type="button"
              onClick={() => {
                confirmedClashKeyRef.current = clashKey
                setPhoneClash(null)
                void save()
              }}
            >
              {t('students.formPhoneDuplicateConfirm')}
            </Button>
            <Button type="button" variant="ghost" onClick={() => setPhoneClash(null)}>
              {t('students.formPhoneDuplicateBack')}
            </Button>
          </div>
        </div>
      )}
      <Field label={t('students.formLevelNoteLabel')}>
        <TextInput value={levelNote} onChange={(e) => setLevelNote(e.target.value)} />
      </Field>

      {groups.length > 0 && (
        <div className="mb-3">
          <h4 className="type-section mb-2 mt-2">{t('students.formGroupsTitle')}</h4>
          {groups
            .filter(
              // المؤرشفة لا تُعرض كتسجيل جديد (خطوة 10) إلا إن كان الطالب
              // مسجلاً فيها أصلاً — حتى لا يختفي تسجيله القائم من النموذج
              (g) => g.archived_at == null || existingByGroup.has(g.id),
            )
            .map((g) => {
            const draft = drafts[g.id] ?? { checked: false, price: '', prepaid: '' }
            return (
              <div key={g.id} className="border border-border rounded-xl px-3 py-2 mb-2">
                <label className="flex items-center gap-2 cursor-pointer min-h-[48px]">
                  <input
                    type="checkbox"
                    checked={draft.checked}
                    onChange={(e) => patchDraft(g.id, { checked: e.target.checked })}
                    className="w-5 h-5 accent-primary"
                  />
                  <span className="font-semibold text-[15px]">{g.name}</span>
                  {g.archived_at != null && (
                    <span className="text-[12px] font-bold bg-warn/15 text-warn-text border border-warn/40 rounded-full px-2 py-0.5">
                      {t('groups.badgeArchived')}
                    </span>
                  )}
                  <span className="text-muted text-[13.5px]">{t('students.formGroupPrice', { price: g.price })}</span>
                </label>
                {draft.checked && (
                  <div className="grid grid-cols-2 gap-2 mt-1">
                    <TextInput type="text"
                      
                      min={0}
                      inputMode="decimal"
                      value={draft.price}
                      onChange={(e) => patchDraft(g.id, { price: e.target.value })}
                      placeholder={t('students.formSpecialPricePlaceholder')}
                    />
                    {g.billing_type === 'per_session_prepaid' && (
                      <TextInput type="text"
                        
                        min={0}
                        inputMode="numeric"
                        value={draft.prepaid}
                        onChange={(e) => patchDraft(g.id, { prepaid: e.target.value })}
                        placeholder={t('students.formPrepaidPlaceholder')}
                      />
                    )}
                  </div>
                )}
              </div>
            )
          })}
        </div>
      )}

      {error && <FormError message={error} />}
    </Sheet>
  )
}
