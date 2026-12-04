import { Link } from 'react-router-dom'
import { ChevronLeft, SlidersHorizontal, Trash2 } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { useAuth } from '../../lib/useAuth'
import { DEMO_EMAIL } from '../auth/api'
import { t } from '../../i18n'
import { useManagedCentre } from './useManagedCentre'

/**
 * سلسلة دخول «حذف الحساب» (أمر مالك 2026-11-30 + تعميقه 2026-12-04):
 * فعل مدمّر لا يجلس مكشوفاً لا في قائمة الإعدادات ولا في صفحة
 * رئيسية — من الصفحة الشخصية صفّ هادئ «إعدادات متقدمة» بس، وجوّه
 * شاشته الفرعية يعيش مدخل الحذف في «منطقة الخطر»، ومنه لصفحة الحذف
 * نفسها. الدخول فقط هو اللي بيتنقل كل مرة: المسار والصفحة وتدفق
 * الحذف نفسه (تأكيدات/نصوص/خطوات/نداءات) بلا أي تغيير، وشروط الظهور
 * في كل خطوة هي نفس الشروط حرفياً: مساحة مالك + بريد غير تجريبي
 * (وبوابة صفحة الحذف نفسها ownerOnly + حارس الديمو قائمان).
 */

/** شروط ظهور سلسلة الدخول كلها — مصدر واحد للرابط والمدخل معاً */
function useDeleteEntryVisible() {
  const { user } = useAuth()
  const { isOwnerWorkspace } = useManagedCentre()
  return Boolean(isOwnerWorkspace && user?.email && user.email !== DEMO_EMAIL)
}

/**
 * صفّ «إعدادات متقدمة» الهادئ في أسفل الصفحة الشخصية (طلب مالك
 * 2026-12-04): بلا لون خطر وبلا أي ذكر للحذف — مجرد باب للشاشة
 * الفرعية اللي جوّاها منطقة الخطر.
 */
export function AdvancedSettingsLink() {
  const visible = useDeleteEntryVisible()
  if (!visible) return null

  return (
    <div className="mt-10 border-t border-border pt-5">
      <Link
        to="/settings/advanced"
        className="flex items-center gap-3 px-1 min-h-[48px] text-muted hover:text-text transition"
      >
        <SlidersHorizontal size={20} />
        <span className="flex-1 font-semibold text-[15px]">{t('settings.advancedTitle')}</span>
        <ChevronLeft size={20} />
      </Link>
    </div>
  )
}

/** مدخل الحذف نفسه — يعيش دلوقتي جوّه شاشة «إعدادات متقدمة» */
export function DeleteAccountEntry() {
  const visible = useDeleteEntryVisible()

  if (!visible) return null

  // البطاقة بس — الفصل البصري (حدّ علوي + مسافة) مسؤولية الشاشة
  // المضيفة (قسم «منطقة الخطر» في «إعدادات متقدمة»).
  return (
    <Card>
      <h2 className="type-section mt-0 mb-1 flex items-center gap-2">
        <Trash2 size={22} className="text-bad-text" />
        {t('settings.deleteAccountTitle')}
      </h2>
      <p className="text-[13.5px] text-muted mt-0 mb-3">{t('settings.deleteAccountBody')}</p>
      <Link to="/settings/delete-account">
        <Button variant="danger" full>
          {t('settings.deleteAccountTitle')}
        </Button>
      </Link>
    </Card>
  )
}
