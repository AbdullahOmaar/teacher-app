import { Link } from 'react-router-dom'
import { ArrowRight, CheckCircle2 } from 'lucide-react'
import { t } from '../../i18n'
import { Card } from '../../components/ui/Card'
import { LoadingState } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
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
 *
 * الحساب اللي عنده ملف بالفعل **ميشوفش الفورم** — الفورم لغير المحتاج
 * بلبسة، ووجوده مفتوحًا يدعو لإعادة إرسال لا معنى لها (قرار المالك
 * 2026-12-13).
 */
export function AdminTeacherProfilePage() {
  const teacher = useCurrentTeacher()

  return (
    <div className="mx-auto max-w-xl space-y-4">
      <div className="space-y-1">
        <h1 className="type-section m-0">{t('platformAdmin.createProfileTitle')}</h1>
        <p className="text-muted type-secondary m-0">
          {t('platformAdmin.createProfileHint')}
        </p>
      </div>

      {teacher.status === 'loading' ? (
        <LoadingState />
      ) : teacher.status === 'ready' ? (
        <Card className="text-center py-6">
          <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-ok-soft text-ok-text flex items-center justify-center">
            <CheckCircle2 size={28} />
          </div>
          <div className="type-section mb-1">
            {t('platformAdmin.createProfileAlreadyTitle')}
          </div>
          <p className="text-muted type-secondary mb-0">
            {t('platformAdmin.createProfileAlreadyBody')}
          </p>
        </Card>
      ) : (
        <Onboarding />
      )}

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
