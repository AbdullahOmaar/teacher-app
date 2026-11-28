import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'

/**
 * سياق السنتر المُدار في صفحات الإعدادات (MR-D28 — صفحات مستقلة):
 * الاشتقاق نفسه الذي كانت صفحة الإعدادات المجمّعة تحسبه inline —
 * السنتر المُدار هو السنتر النشط إن كان مملوكاً، وإلا السنتر الأساسي،
 * فعند العمل كمساعد عند مدرس آخر تبقى إعدادات سنترك الخاص معروضة
 * وقابلة للتحرير كما قبل 0016. كل صفحة فرعية تستدعي هذا الهوك بنفسها
 * (الكاش واحد عبر react-query فلا جلب مكرّر).
 */
export function useManagedCentre() {
  const teacher = useCurrentTeacher()
  const ready = teacher.status === 'ready'
  const ownTeacher = ready ? teacher.ownTeacher : null
  const ownTeachers = ready ? teacher.ownTeachers : []
  const memberships = ready ? teacher.memberships : []
  const activeCentreId = ready ? teacher.teacherId : null
  const isOwnerWorkspace = ready && teacher.role === 'owner'
  const managedCentre = ready && teacher.role === 'owner' ? teacher.teacher : ownTeacher
  return {
    teacher,
    ready,
    ownTeacher,
    ownTeachers,
    memberships,
    activeCentreId,
    isOwnerWorkspace,
    managedCentre,
    managedCentreId: managedCentre?.id ?? '',
  }
}
