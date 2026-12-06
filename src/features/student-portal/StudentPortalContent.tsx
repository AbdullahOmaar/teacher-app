import { useState } from 'react'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { t } from '../../i18n'
import { ContentMedia } from '../profile/ContentMedia'
import { CourseSheet } from '../profile/CourseSheet'
import type { PublicProfileLinkItem } from '../profile/api'
import { totalDurationLabel } from '../profile/lessons'
import type { StudentPortalContent } from './api'

/**
 * قسم المحتوى في بوابة الطالب (0133): كورسات وقوائم تشغيل المدرّس
 * المنشورة بروابط خارجية — نفس بنية بطاقة العنصر في الصفحة العامة
 * (LinkItemCard) ونفس المشغّل (CourseSheet): عنصر بدروس منشورة
 * يفتح مشغّل الكورس، وعنصر بلا دروس يعرض وسيطه نفسه (يوتيوب
 * بالمصغّرة / بطاقة PDF / معاينة رابط). بلا أي كتابة من البوابة —
 * قراءة فقط ككل أقسامها.
 */
function ContentItemCard({ item }: { item: PublicProfileLinkItem }) {
  const [courseOpen, setCourseOpen] = useState(false)
  const hasLessons = item.lessons.length > 0
  const total = hasLessons
    ? totalDurationLabel(item.lessons.map((l) => ({ durationLabel: l.durationLabel })))
    : null
  return (
    <Card className="rise-in">
      <div className="type-section mb-1">{item.title}</div>
      {item.description ? (
        <p className="text-muted type-secondary mb-3">{item.description}</p>
      ) : null}
      {hasLessons ? (
        <>
          <p className="text-muted type-secondary mb-3">
            {t('profile.courseLessonsCount', { count: item.lessons.length })}
            {total ? <span dir="ltr">{` · ${total}`}</span> : null}
          </p>
          <Button variant="soft" size="sm" onClick={() => setCourseOpen(true)}>
            {t('profile.courseOpen')}
          </Button>
          <CourseSheet
            open={courseOpen}
            onClose={() => setCourseOpen(false)}
            title={item.title}
            lessons={item.lessons}
          />
        </>
      ) : (
        <ContentMedia url={item.externalUrl} title={item.title} />
      )}
    </Card>
  )
}

export function StudentPortalContentSection({ content }: { content: StudentPortalContent }) {
  return (
    <>
      {content.courses.map((item) => (
        <ContentItemCard key={`course-${item.id}`} item={item} />
      ))}
      {content.playlists.map((item) => (
        <ContentItemCard key={`playlist-${item.id}`} item={item} />
      ))}
    </>
  )
}
