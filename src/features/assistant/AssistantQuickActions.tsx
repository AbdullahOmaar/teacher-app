import { useState, type ComponentType } from 'react'
import { useQuery } from '@tanstack/react-query'
import {
  BookOpen,
  CalendarDays,
  CalendarPlus,
  CalendarX2,
  ReceiptText,
  UserPlus,
  Wallet,
} from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { t } from '../../i18n'
import { fetchAssistantGroups } from './apiAssistant'

// ============================================================================
// إجراءات سريعة للمساعد (3A-924 — مرحلة الأساس الحتمي الأولى: قوائم
// وأزرار بمعاملات مختارة بدل الاعتماد على الصياغة الحرة). الأزرار
// ترسل عبارات عربية منمّطة يفهمها المخطط الحتمي ومخطط المزوّد معاً،
// أو تملأ صندوق الكتابة بقالب قابل للتحرير قبل الإرسال (إضافة طالب/
// توليد حصص). لا تنفيذ من الزر نفسه أبداً: كل إرسال يمر بمسار
// المحادثة وآلة التأكيد نفسها (القراءات مباشرة، والكتابات اقتراح).
//
// العرض (3A-949 — تجربة محادثة حديثة): نمطان من نفس قائمة الإجراءات —
// «cards» بطاقات اقتراحات كبيرة بأيقونة وسطر السؤال الجاهز (حالة فراغ
// المحادثة، بنمط مساعدات المحادثة الحديثة)، و«pills» حبوب مدمجة فوق
// صندوق الكتابة أثناء المحادثة. البطاقات/الحبوب عناصر اقتراح لا أزرار
// أوامر قياسية، فتُرسم بعنصر button مباشر بتوكنات التصميم نفسها
// (سابقة InstallButton) — ومنتقي المجموعات يبقى بأزرار Button الموحّدة.
// ============================================================================

type GroupPickerKind = 'homework' | 'sessions' | 'generate'

interface AssistantQuickActionsProps {
  teacherId: string
  disabled: boolean
  /** cards = بطاقات اقتراحات (فراغ المحادثة)؛ pills = حبوب مدمجة (أثناء المحادثة) */
  variant?: 'cards' | 'pills'
  onSend: (text: string) => void
  onPrefill: (text: string) => void
}

interface QuickAction {
  key: string
  icon: ComponentType<{ size?: number | string; className?: string }>
  label: string
  /** سطر السؤال الجاهز — للقراءات المباشرة بس (تظهر في البطاقات) */
  hint?: string
  run: () => void
}

export function AssistantQuickActions({
  teacherId,
  disabled,
  variant = 'pills',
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
      hint: t('assistant.quickUnpaidText'),
      run: () => onSend(t('assistant.quickUnpaidText')),
    },
    {
      key: 'absence',
      icon: CalendarX2,
      label: t('assistant.quickAbsence'),
      hint: t('assistant.quickAbsenceText'),
      run: () => onSend(t('assistant.quickAbsenceText')),
    },
    {
      key: 'collection',
      icon: Wallet,
      label: t('assistant.quickCollection'),
      hint: t('assistant.quickCollectionText'),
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
  ]

  return (
    <div className="flex flex-col gap-2">
      {variant === 'cards' ? (
        <>
          <p className="text-muted text-[12.5px] mt-0 mb-0">
            {t('assistant.suggestionsTitle')}
          </p>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
            {actions.map((a) => (
              <button
                key={a.key}
                type="button"
                disabled={disabled}
                onClick={a.run}
                className="flex items-center gap-3 rounded-2xl border border-border bg-card px-3 py-3 text-start cursor-pointer transition-colors hover:bg-soft disabled:opacity-50 disabled:cursor-not-allowed"
              >
                <span className="bg-soft text-primary rounded-xl p-2 shrink-0">
                  <a.icon size={18} />
                </span>
                <span className="min-w-0">
                  <span className="block font-semibold text-[14px]">{a.label}</span>
                  {a.hint && (
                    <span className="block text-muted text-[12.5px] truncate">{a.hint}</span>
                  )}
                </span>
              </button>
            ))}
          </div>
        </>
      ) : (
        <>
          <p className="text-muted text-[12.5px] mt-0 mb-0">{t('assistant.quickTitle')}</p>
          <div className="flex flex-wrap gap-2">
            {actions.map((a) => (
              <button
                key={a.key}
                type="button"
                disabled={disabled}
                onClick={a.run}
                className="inline-flex items-center gap-1.5 rounded-full border-0 bg-soft text-primary px-3 min-h-[36px] text-[13.5px] font-semibold cursor-pointer transition-opacity hover:opacity-90 disabled:opacity-50 disabled:cursor-not-allowed"
              >
                <a.icon size={15} />
                {a.label}
              </button>
            ))}
          </div>
        </>
      )}
      {picker !== null && (
        <div className="flex flex-col gap-2 bg-soft rounded-xl px-3 py-2">
          <p className="text-[12.5px] text-muted mt-0 mb-0">{t('assistant.quickPickGroup')}</p>
          {groupsQ.isLoading ? (
            <p className="text-[13px] mt-0 mb-0">{t('assistant.keyLoading')}</p>
          ) : groups.length === 0 ? (
            <p className="text-[13px] mt-0 mb-0">{t('assistant.quickNoGroups')}</p>
          ) : (
            <div className="flex flex-wrap gap-2">
              {groups.map((g) => (
                <Button
                  key={g.id}
                  size="sm"
                  variant="soft"
                  disabled={disabled}
                  onClick={() => pickGroup(g.name)}
                >
                  {g.name}
                </Button>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  )
}
