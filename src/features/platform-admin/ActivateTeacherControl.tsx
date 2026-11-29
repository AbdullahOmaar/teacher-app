import { useState } from 'react'
import { t } from '../../i18n'
import { Button } from '../../components/ui/Button'
import { Field, FormError, Select, TextInput } from '../../components/ui/form'
import { ACTIVATION_CHOICES, type ActivationChoice } from './dashboard'
import { useActivateTeacher } from './hooks'
import { activationChoiceLabel } from './labels'

/**
 * زر تفعيل حساب مدرس بنموذج 3A-956 (قرار مالك 2026-11-29): التفعيل
 * ليس مفتاحاً عارياً — الزر يفتح مؤكِّداً صغيراً فيه اختيار الباقة
 * (مجاني / برو / سنتر / تجربة برو 30 يوماً) وسبب اختياري، والتأكيد
 * ينفّذ الاعتماد + تعيين الباقة في فعل خادمي واحد موثّق بسطر تدقيق
 * يحمل الباقة (platform_activate_teacher — 0090). مكوّن واحد مشترك
 * بين بطاقة «طلبات تفعيل معلّقة» في لوحة القيادة وكتلة التفعيل في
 * إدارة مساحة العمل — لا نسختان من التدفق.
 * الخيار الافتراضي «تجربة برو 30 يوماً»: مسار الإقلاع المعتمد في
 * هيكل الباقات (تجربة كاملة ثم قرار)، ويبقى القرار للأدمن كل مرة.
 */
export function ActivateTeacherControl({
  teacherId,
  compact = false,
}: {
  teacherId: string
  compact?: boolean
}) {
  const [open, setOpen] = useState(false)
  const [choice, setChoice] = useState<ActivationChoice>('pro_trial')
  const [reason, setReason] = useState('')
  const mutation = useActivateTeacher()

  if (!open) {
    return (
      <Button
        size="sm"
        onClick={() => {
          mutation.reset()
          setOpen(true)
        }}
      >
        {compact
          ? t('platformAdmin.activateShort')
          : t('platformAdmin.activate')}
      </Button>
    )
  }

  return (
    <div className="space-y-3">
      <Field label={t('platformAdmin.activationPlanLabel')}>
        <Select
          value={choice}
          onChange={(e) => setChoice(e.target.value as ActivationChoice)}
        >
          {ACTIVATION_CHOICES.map((c) => (
            <option key={c} value={c}>
              {activationChoiceLabel(c)}
            </option>
          ))}
        </Select>
      </Field>
      <Field label={t('platformAdmin.reasonActivateLabel')}>
        <TextInput
          value={reason}
          onChange={(e) => setReason(e.target.value)}
        />
      </Field>
      {mutation.isError && (
        <FormError message={t('platformAdmin.actionError')} />
      )}
      <div className="flex gap-2">
        <Button
          size="sm"
          disabled={mutation.isPending}
          onClick={() =>
            mutation.mutate(
              { teacherId, choice, reason },
              {
                onSuccess: () => {
                  setOpen(false)
                  setReason('')
                },
              },
            )
          }
        >
          {t('platformAdmin.confirm')}
        </Button>
        <Button size="sm" variant="ghost" onClick={() => setOpen(false)}>
          {t('platformAdmin.cancel')}
        </Button>
      </div>
    </div>
  )
}
