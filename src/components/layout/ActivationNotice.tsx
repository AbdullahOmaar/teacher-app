import { useNavigate } from 'react-router-dom'
import { Lock } from 'lucide-react'
import { useActivationGate } from '../../hooks/useActivationGate'
import { t } from '../../i18n'

/**
 * شريط «الحساب مش مفعّل» (MR-D122): كل حساب جديد يُنشأ بـ
 * account_activated = false بانتظار اعتماد الإدارة (0057 + 0090)،
 * والقراءة مفتوحة والكتابة مرفوضة خادمياً (0091). الإيضاح الوحيد
 * قبل هذا الشريط كان توست 3.5 ثانية عند الضغط على زر إنشاء — أي
 * مستخدم جديد يقف على طريق مسدود بلا سبب ظاهر ولا خطوة تالية.
 *
 * الشريط يثبّت الحالة فوق كل شاشات القشرة: السبب، وما يعمل وما لا
 * يعمل، والخطوة التالية (الدعم). الحالة تأتي من نفس مصدر حارس
 * الكتابة (useActivationGate) فلا تتناقض معه أبداً، ويختفي تلقائياً
 * لحظة التفعيل.
 */
export function ActivationNotice({ containerCls }: { containerCls: string }) {
  const activation = useActivationGate()
  const navigate = useNavigate()

  if (!activation.known || activation.activated) return null

  return (
    <div
      role="status"
      data-testid="activation-notice"
      className="bg-warn-soft border-b border-warn/50 text-warn-text"
    >
      <div className={`mx-auto ${containerCls} px-4 py-2 flex items-start gap-2`}>
        <Lock size={18} className="shrink-0 mt-0.5" aria-hidden="true" />
        <div className="flex-1 min-w-0">
          <div className="type-secondary font-semibold">{t('shell.activation.title')}</div>
          <p className="type-badge m-0">{t('shell.activation.body')}</p>
          <button
            type="button"
            onClick={() => navigate('/feedback')}
            className="type-badge font-semibold underline underline-offset-2 bg-transparent border-0 p-0 mt-1 cursor-pointer text-inherit"
          >
            {t('shell.activation.cta')}
          </button>
        </div>
      </div>
    </div>
  )
}
