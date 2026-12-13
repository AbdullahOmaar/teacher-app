import { Link } from 'react-router-dom'
import { ArrowRight } from 'lucide-react'
import { t } from '../../i18n'
import { Onboarding } from '../auth/Onboarding'

/**
 * صفحة «ملف المدرس» داخل لوحة الأدمن (قرار المالك 2026-12-13).
 *
 * السبب: منطقة الأدمن تعيش خارج `AppShell`، وشاشة إعداد الحساب
 * (`Onboarding`) مركّبة جوه `AppShell` فقط — فأي حساب أدمن منصة بلا صف
 * مدرس (زي حساب إيميل الشركة) كان **مستحيل** يوصل لشاشة الإنشاء أصلًا.
 *
 * الحل: نفس شاشة الإعداد بالحرف (اسم · رقم · اسم مستخدم، بلا أي أزرار
 * دخول اجتماعي وبلا أي منطق جديد) معروضة هنا كصفحة داخل اللوحة،
 * وبعد الإنشاء الصف يبقى `account_activated = false` — التفعيل من
 * `ActivateTeacherControl` زي أي حساب جديد.
 */
export function AdminTeacherProfilePage() {
  return (
    <div className="mx-auto max-w-xl space-y-4">
      <div className="space-y-1">
        <h1 className="type-section m-0">{t('platformAdmin.createProfileTitle')}</h1>
        <p className="text-muted type-secondary m-0">
          {t('platformAdmin.createProfileHint')}
        </p>
      </div>

      <Onboarding />

      <Link
        to="/admin"
        className="inline-flex items-center gap-1.5 min-h-[44px] text-[13.5px] font-semibold text-primary no-underline"
      >
        <ArrowRight size={16} />
        {t('platformAdmin.createProfileBack')}
      </Link>
    </div>
  )
}
