import { Lock } from 'lucide-react'
import type { ReactNode } from 'react'
import { Card } from '../../components/ui/Card'
import { LoadingState, NoTeacherProfile, SignInRequired } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { t } from '../../i18n'

/**
 * بوابة المال المشتركة (قاعدة الإعدادات — MR-D28 مطبّقة على المال
 * بأمر المالك 2026-11-30): المالية محجوبة عن المساعد — RLS تمنع
 * القراءة أصلاً، والواجهة تعرض قفلاً بنفس نمط شاشة الفواتير. كانت
 * هذه الفحوص رأس الصفحة المجمّعة القديمة؛ صارت هنا بوابة واحدة
 * للفهرس وصفحات الأقسام الثلاث حتى لا يتغيّر أي شرط ظهور: تحميل/
 * خروج/لا ملف كما هي، وغير المالك يرى بطاقة القفل نفسها حرفياً،
 * والمحتوى لا يُرسم إلا للمالك بمعرّفه.
 */
export function MoneyGate({ children }: { children: (teacherId: string) => ReactNode }) {
  const teacher = useCurrentTeacher()

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  if (teacher.role !== 'owner') {
    return (
      <Card className="text-center py-10">
        <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
          <Lock size={28} />
        </div>
        <div className="type-section mb-1">{t('money.ownerOnlyTitle')}</div>
        <p className="text-muted text-[13.5px] mb-0">{t('money.ownerOnlyBody')}</p>
      </Card>
    )
  }

  return <>{children(teacher.teacherId)}</>
}
