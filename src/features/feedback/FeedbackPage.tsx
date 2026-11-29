import { useQueryClient } from '@tanstack/react-query'
import { t } from '../../i18n'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import {
  LoadingState,
  NoTeacherProfile,
  SignInRequired,
} from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { invalidatePrefixes } from '../../lib/invalidate'
import { FEEDBACK } from './hooks'
import { FeedbackSection } from './FeedbackSection'
import { FeatureIntro } from '../newFeatures/FeatureIntro'

/**
 * قناة ملاحظات المدرس (مهمة 11 — 0052): صفحة مستقلة رفيعة — الحراسة
 * والتحديث والمقدمة هنا، والمحتوى كله في `FeedbackSection` (نفس
 * المكوّن المعروض في صفحة «الدعم والملاحظات» المدمجة — 3A-955).
 */
export function FeedbackPage() {
  const teacher = useCurrentTeacher()
  const qc = useQueryClient()

  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  return (
    <PullToRefresh onRefresh={() => invalidatePrefixes(qc, [FEEDBACK])}>
      <div>
        <FeatureIntro featureId="teacher-feedback" />
        <p className="text-muted text-[13.5px] leading-[1.8] mb-3 mt-0 rise-in">
          {t('feedback.intro')}
        </p>

        <FeedbackSection teacherId={teacherId} isOwner={isOwner} />
      </div>
    </PullToRefresh>
  )
}
