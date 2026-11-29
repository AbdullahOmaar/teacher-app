import { useNavigate } from 'react-router-dom'
import { ShieldCheck } from 'lucide-react'
import { t } from '../../i18n'
import { useAuth } from '../../lib/useAuth'
import { useIsPlatformAdmin } from './hooks'

/**
 * زر «إدارة المنصة» في الشريط العلوي (مواصفة 23:26 — يُبنى مع
 * الدفعة 1 من توسيع الأدمن 3A-949): درع + التسمية، بجوار الجرس
 * والصورة، يذهب مباشرة إلى /admin. يُرسم فقط عندما يكون المستخدم
 * أدمن منصة فعلاً — بنفس خطاف/استعلام بوابة الأدمن نفسه
 * (useIsPlatformAdmin)؛ لغير الأدمن غائب تماماً من الشجرة، لا
 * معطّل ولا مخفي بصرياً. أثناء تحميل الاستعلام لا يُرسم (لا وميض
 * زر لغير مستحقيه).
 */
export function AdminBarButton() {
  const { session } = useAuth()
  const navigate = useNavigate()
  const isAdminQ = useIsPlatformAdmin(Boolean(session))

  if (isAdminQ.data !== true) return null

  return (
    <button
      type="button"
      onClick={() => navigate('/admin')}
      aria-label={t('settings.platformAdminEntry')}
      className="flex items-center gap-1.5 rounded-full px-2.5 py-2 text-[13px] font-bold text-primary hover:bg-primary/10"
    >
      <ShieldCheck size={19} />
      <span className="hidden sm:inline">
        {t('settings.platformAdminEntry')}
      </span>
    </button>
  )
}
