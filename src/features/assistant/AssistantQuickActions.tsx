import { useState, type ComponentType } from 'react'
import { useQuery } from '@tanstack/react-query'
import {
  BookOpen,
  CalendarDays,
  CalendarPlus,
  CalendarX2,
  ReceiptText,
  UserPlus,
  Users,
  Wallet,
} from 'lucide-react'
import { t } from '../../i18n'
import { fetchAssistantGroups } from './apiAssistant'

// ============================================================================
// إجراءات سريعة للمساعد (3A-924 — مرحلة الأساس الحتمي الأولى: قوائم
// واختيارات بمعاملات مختارة بدل الاعتماد على الصياغة الحرة). الاختيارات
// ترسل عبارات عربية منمّطة يفهمها المخطط الحتمي ومخطط المزوّد معاً،
// أو تملأ صندوق الكتابة بقالب قابل للتحرير قبل الإرسال (إضافة طالب/
// توليد حصص). لا تنفيذ من الاختيار نفسه أبداً: كل إرسال يمر بمسار
// المحادثة وآلة التأكيد نفسها (القراءات مباشرة، والكتابات اقتراح).
//
// العرض (إعادة التصميم المدمجة 2026-11-30 — قرار المالك بالمرجع
// البصري النهائي: شاشة Gemini الرئيسية): تحية قصيرة وسؤال واحد،
// وتحتّها الاقتراحات حبوباً صغيرة مدوّرة بعرض محتواها بس (أيقونة
// صغيرة + نص قصير) متراكبة عمودياً تحت رسالة المساعد — لا بطاقات
// بعرض الشاشة ولا صفوف ملفوفة. والإجراءات اللي محتاجة مجموعة بتفتح
// خطوة موجّهة جوّه المحادثة نفسها: سؤال واحد (اختار المجموعة)
// بمؤشر تقدّم أعلى الخطوة (لغة الستيبر الموحّدة: مقاطع + «الخطوة
// ك من ن»)، والاختيارات حبوب بنفس الحجم، وسطر «إلغاء» نصي بسيط
// بيرجع للاقتراحات.
// ============================================================================

type GroupPickerKind = 'homework' | 'sessions' | 'generate'

interface AssistantQuickActionsProps {
  teacherId: string
  disabled: boolean
  onSend: (text: string) => void
  onPrefill: (text: string) => void
}

interface QuickAction {
  key: string
  icon: ComponentType<{ size?: number | string; className?: string }>
  label: string
  run: () => void
}

/** مؤشر تقدّم الخطوات الموحّد: مقاطع بسيطة (منجز/حالي بلون الأساسي،
 * قادم بلون خافت) + نص «الخطوة ك من ن» — نفس لغة تدفقات التطبيق
 * متعددة الخطوات، بلا أي زخرفة إضافية. */
function FlowProgress({ current, total }: { current: number; total: number }) {
  return (
    <div className="flex items-center gap-2" data-testid="assistant-flow-progress">
      <span className="flex gap-1" aria-hidden="true">
        {Array.from({ length: total }, (_, i) => (
          <span
            key={i}
            data-step-segment={i < current - 1 ? 'done' : i === current - 1 ? 'current' : 'todo'}
            className={`h-1 w-6 rounded-full ${i < current ? 'bg-primary' : 'bg-soft'}`}
          />
        ))}
      </span>
      <span className="text-muted text-[12.5px]">
        {t('assistant.flowStep', { current, total })}
      </span>
    </div>
  )
}

/** حبة اختيار صغيرة مدوّرة بعرض محتواها بس (نمط مرجع المالك):
 * أيقونة صغيرة اختيارية + نص قصير — لا عرض كامل ولا بطاقة */
function ChoicePill({
  icon: Icon,
  children,
  onClick,
  disabled,
}: {
  icon?: ComponentType<{ size?: number | string; className?: string }>
  children: string
  onClick: () => void
  disabled?: boolean
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      onClick={onClick}
      className="inline-flex items-center gap-1.5 rounded-full bg-soft px-3 min-h-[36px] text-[13.5px] cursor-pointer transition-opacity hover:opacity-90 disabled:opacity-50 disabled:cursor-not-allowed"
    >
      {Icon && <Icon size={15} className="text-primary shrink-0" />}
      {children}
    </button>
  )
}

export function AssistantQuickActions({
  teacherId,
  disabled,
  onSend,
  onPrefill,
}: AssistantQuickActionsProps) {
  const [picker, setPicker] = useState<GroupPickerKind | null>(null)

  const groupsQ = useQuery({
    queryKey: ['assistant-groups', teacherId],
    queryFn: () => fetchAssistantGroups(teacherId),
    enabled: Boolean(teacherId) && picker !== null,
    staleTime: 60_000,
    retry: false,
  })
  const groups = groupsQ.data ?? []

  const togglePicker = (kind: GroupPickerKind) =>
    setPicker((prev) => (prev === kind ? null : kind))

  const pickGroup = (name: string) => {
    if (picker === 'homework') onSend(t('assistant.quickHomeworkText', { name }))
    else if (picker === 'sessions') onSend(t('assistant.quickSessionsText', { name }))
    else if (picker === 'generate') onPrefill(t('assistant.quickGenerateText', { name }))
    setPicker(null)
  }

  const actions: QuickAction[] = [
    {
      key: 'unpaid',
      icon: ReceiptText,
      label: t('assistant.quickUnpaid'),
      run: () => onSend(t('assistant.quickUnpaidText')),
    },
    {
      key: 'absence',
      icon: CalendarX2,
      label: t('assistant.quickAbsence'),
      run: () => onSend(t('assistant.quickAbsenceText')),
    },
    {
      key: 'collection',
      icon: Wallet,
      label: t('assistant.quickCollection'),
      run: () => onSend(t('assistant.quickCollectionText')),
    },
    {
      key: 'homework',
      icon: BookOpen,
      label: t('assistant.quickHomework'),
      run: () => togglePicker('homework'),
    },
    {
      key: 'sessions',
      icon: CalendarDays,
      label: t('assistant.quickSessions'),
      run: () => togglePicker('sessions'),
    },
    {
      key: 'generate',
      icon: CalendarPlus,
      label: t('assistant.quickGenerate'),
      run: () => togglePicker('generate'),
    },
    {
      key: 'add-student',
      icon: UserPlus,
      label: t('assistant.quickAddStudent'),
      run: () => onPrefill(t('assistant.quickAddStudentPrefix')),
    },
    {
      // إنشاء مجموعة: قالب في الملّحن (الاسم نص حر) وبعده التدفق
      // الموجّه بالخيارات في الدالة (أيام/موعد/مدة/دفع/سعر أزراراً)
      key: 'create-group',
      icon: Users,
      label: t('assistant.quickCreateGroup'),
      run: () => onPrefill(t('assistant.quickCreateGroupPrefix')),
    },
  ]

  // خطوة موجّهة مفتوحة: سؤال واحد بس في المحادثة (اختيار المجموعة)
  // — الاقتراحات بتختفي لحد ما الخطوة تتحسم أو تتلغي.
  if (picker !== null) {
    return (
      <div className="flex flex-col items-start gap-2 min-w-0">
        <FlowProgress current={2} total={2} />
        <p className="text-[14.5px] mt-0 mb-0">{t('assistant.quickPickGroup')}</p>
        {groupsQ.isLoading ? (
          <p className="text-[13.5px] text-muted mt-0 mb-0">{t('assistant.keyLoading')}</p>
        ) : groups.length === 0 ? (
          <p className="text-[13.5px] mt-0 mb-0">{t('assistant.quickNoGroups')}</p>
        ) : (
          groups.map((g) => (
            <ChoicePill key={g.id} disabled={disabled} onClick={() => pickGroup(g.name)}>
              {g.name}
            </ChoicePill>
          ))
        )}
        <button
          type="button"
          onClick={() => setPicker(null)}
          className="text-muted text-[13.5px] py-1 cursor-pointer"
        >
          {t('assistant.cancel')}
        </button>
      </div>
    )
  }

  return (
    <div className="flex flex-col items-start gap-2 min-w-0">
      {actions.map((a) => (
        <ChoicePill key={a.key} icon={a.icon} disabled={disabled} onClick={a.run}>
          {a.label}
        </ChoicePill>
      ))}
    </div>
  )
}
