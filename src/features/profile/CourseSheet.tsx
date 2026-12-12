import { useState } from 'react'
import { Sheet } from '../../components/ui/Sheet'
import { t } from '../../i18n'
import type { PublicProfileLesson } from './api'
import { ContentMedia } from './ContentMedia'
import {
  LESSON_KIND_ICONS,
  LESSON_KIND_LABELS,
  totalDurationLabel,
} from './lessons'
import { YouTubeEmbed } from './YouTubeEmbed'

/**
 * مشغّل الكورس للزائر (0113): شيت بعنوان الكورس — منطقة تشغيل
 * للدرس المختار (فيديو يوتيوب مدمج / PDF ببطاقة ومعاينة / مقال
 * بنصه) وقائمة الدروس المنشورة بترتيبها تحتها، والاختيار
 * الافتراضي أول درس فيديو وإلا أول درس. سطر الوصف: عدد الدروس
 * + إجمالي المدة من التسميات القابلة للفهم فقط (lessons.ts).
 */

export function ArticleBody({ body }: { body: string }) {
  return (
    <>
      {body
        .split(/\n{2,}/)
        .map((para) => para.trim())
        .filter(Boolean)
        .map((para, i) => (
          <p key={i} className="type-body whitespace-pre-line mb-3 last:mb-0">
            {para}
          </p>
        ))}
    </>
  )
}

export function CourseSheet({
  open,
  onClose,
  title,
  lessons,
}: {
  open: boolean
  onClose: () => void
  title: string
  lessons: PublicProfileLesson[]
}) {
  const [pickedId, setPickedId] = useState<string | null>(null)

  // الاختيار الفعال: اختيار المستخدم إن وُجد في القائمة، وإلا
  // الافتراضي — أول درس فيديو وإلا أول درس (يُشتق وقت الرندر)
  const selected =
    lessons.find((l) => l.id === pickedId) ??
    lessons.find((l) => l.kind === 'video') ??
    lessons[0] ??
    null
  const total = totalDurationLabel(
    lessons.map((l) => ({ durationLabel: l.durationLabel })),
  )

  return (
    <Sheet open={open} title={title} onClose={onClose}>
      {/* (طلب المالك 2026-12-11 — «الفيديو صغير جدا») المشغّل أول حاجة
          في الشيت وفوق عنوان الدرس، ومن الحرف للحرف: بيخرج عن حشوة
          الشيت (-mx-4) بلا حواف مدوّرة، والمشغّل نفسه بنسبة 16/9
          وبعرض كامل. القائمة وحدها تحت. */}
      {selected?.kind === 'video' && selected.externalUrl ? (
        <div className="-mx-4 mb-3">
          <YouTubeEmbed
            key={selected.id}
            url={selected.externalUrl}
            title={selected.title}
            flush
          />
        </div>
      ) : null}

      <p className="text-muted text-[13px] mt-0 mb-4">
        {t('profile.courseLessonsCount', { count: lessons.length })}
        {total ? <span dir="ltr">{` · ${total}`}</span> : null}
      </p>

      {selected ? (
        <div className="mb-4">
          <div className="type-section mb-2">{selected.title}</div>
          {selected.kind === 'pdf' && selected.externalUrl ? (
            <ContentMedia url={selected.externalUrl} title={selected.title} />
          ) : null}
          {selected.kind === 'article' && selected.body ? (
            <ArticleBody body={selected.body} />
          ) : null}
        </div>
      ) : null}

      <div>
        {lessons.map((lesson, i) => {
          const Icon = LESSON_KIND_ICONS[lesson.kind]
          const isSelected = selected?.id === lesson.id
          return (
            <button
              key={lesson.id}
              type="button"
              onClick={() => setPickedId(lesson.id)}
              aria-current={isSelected ? 'true' : undefined}
              className={`flex w-full items-center gap-3 rounded-xl border-0 px-3 py-2.5 mb-1.5 text-start cursor-pointer ${
                isSelected ? 'bg-primary/10' : 'bg-soft'
              }`}
            >
              <span className="text-muted text-[13px] font-bold w-5 text-center shrink-0">
                {i + 1}
              </span>
              <Icon size={17} className="text-primary shrink-0" />
              <span className="flex-1 min-w-0">
                <span className="block font-semibold text-[14px] truncate">
                  {lesson.title}
                </span>
                <span className="block text-muted text-[12px]">
                  {LESSON_KIND_LABELS[lesson.kind]}
                </span>
              </span>
              {lesson.durationLabel ? (
                <span className="text-muted text-[12.5px] shrink-0" dir="ltr">
                  {lesson.durationLabel}
                </span>
              ) : null}
            </button>
          )
        })}
      </div>
    </Sheet>
  )
}
