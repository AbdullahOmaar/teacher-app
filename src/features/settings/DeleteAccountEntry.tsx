import { Link } from 'react-router-dom'
import { Trash2 } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { useAuth } from '../../lib/useAuth'
import { DEMO_EMAIL } from '../auth/api'
import { t } from '../../i18n'
import { useManagedCentre } from './useManagedCentre'

/**
 * نقطة دخول «حذف الحساب» في أسفل الصفحة الشخصية (أمر مالك
 * 2026-11-30): فعل مدمّر لا يجلس صفاً مكشوفاً في قائمة الإعدادات —
 * يعيش خطوة بالداخل في آخر صفحة إدارة الهوية، منفصلاً بصرياً.
 * الدخول فقط هو اللي اتنقل: المسار والصفحة وتدفق الحذف نفسه
 * (تأكيدات/نصوص/خطوات/نداءات) بلا أي تغيير، وشروط الظهور هي نفس
 * شروط صفّ الفهرس القديم حرفياً: مساحة مالك + بريد غير تجريبي
 * (وبوابة صفحة الحذف نفسها ownerOnly + حارس الديمو قائمان).
 */
export function DeleteAccountEntry() {
  const { user } = useAuth()
  const { isOwnerWorkspace } = useManagedCentre()

  if (!isOwnerWorkspace || !user?.email || user.email === DEMO_EMAIL) return null

  return (
    <div className="mt-10 border-t border-border pt-5">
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
    </div>
  )
}
