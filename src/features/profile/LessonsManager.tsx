import { useEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import {
  ArrowDown,
  ArrowUp,
  ChevronRight,
  EllipsisVertical,
  Eye,
  EyeOff,
  FileText,
  Pencil,
  Play,
  Plus,
  Trash2,
  Upload,
} from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { DangerConfirmSheet } from '../../components/ui/DangerConfirmSheet'
import { Field, FormError, Select, TextArea, TextInput } from '../../components/ui/form'
import { Sheet } from '../../components/ui/Sheet'
import { ErrorState, LoadingState } from '../../components/ui/states'
import { useToast } from '../../components/ui/toast'
import { t } from '../../i18n'
import { lockBodyScroll } from '../../lib/scrollLock'
import type {
  ProfileLessonKind,
  TeacherProfileContentRow,
  TeacherProfileLessonRow,
} from '../../types/database'
import {
  isProfileSchemaMissing,
  uploadLessonPdf,
  validateBookPdfFile,
  validateLessonInput,
  type LessonInput,
} from './api'
import { ContentMedia } from './ContentMedia'
import { ArticleBody } from './CourseSheet'
import { LESSON_KIND_LABELS } from './lessons'
import { YouTubeEmbed } from './YouTubeEmbed'
import { parseYouTubeUrl, youTubeThumbnailUrl } from './youtube'
import {
  useCreateLesson,
  useDeleteLesson,
  useMyLessons,
  useUpdateLesson,
} from './hooks'
import { ProfileComingSoon } from './ManageShell'

/**
 * إدارة دروس كورس/قائمة تشغيل (0113): شيت من زر «إدارة الدروس»
 * في بطاقة العنصر بإدارة المحتوى — صفوف الدروس بأنواعها ومددها
 * وحالة نشرها، مع إضافة/تعديل (نموذج بنفس نمط نموذج المحتوى:
 * فيديو يوتيوب / PDF برابط أو رفع ملف / مقال بنص)، وترتيب
 * أعلى/أسفل بتبديل sort_order، وحذف بتأكيد خطر (تنضيف ملف الـPDF
 * المرفوع بيحصل جوه deleteLesson). غياب 0113 = «قريباً» المصممة.
 *
 * كارت الدرس (ملاحظة مالك حية 2026-12-03 18:15 — «ايه التلوث البصري
 * دا ثم فين الدرس اصلا»): الإجراءات الخمسة ما عادتش أزرارًا نصية
 * مصفوفة تحت الكارت — أيقونة إجراءات واحدة أعلى الكارت تفتح قائمة
 * بنفس الإجراءات والشروط والتأكيدات (نفس قاعدة بند 4 لكروت
 * المحتوى)، والضغط على جسم الكارت نفسه بيفتح معاينة لمحتوى الدرس
 * الفعلي بنفس مكوّنات عرض الزائر (YouTubeEmbed / ContentMedia /
 * ArticleBody) — لا مشغّل تاني.
 */

const ALL_KINDS: ProfileLessonKind[] = ['video', 'pdf', 'article']

/** صف إجراء في قائمة إجراءات الكارت (ورقة سفلية بنمط التطبيق) */
const MENU_ROW_CLASS =
  'flex w-full items-center gap-3 rounded-xl border-0 bg-transparent px-3 py-3 text-start text-[15px] font-semibold cursor-pointer hover:bg-soft disabled:opacity-50 disabled:cursor-not-allowed'

function inputFromRow(
  row: TeacherProfileLessonRow,
  patch: Partial<LessonInput>,
): LessonInput {
  return {
    courseId: row.course_id,
    title: row.title,
    lessonKind: row.lesson_kind,
    externalUrl: row.external_url,
    body: row.body,
    durationLabel: row.duration_label,
    isPublished: row.is_published,
    sortOrder: row.sort_order,
    ...patch,
  }
}

export function LessonsManager({
  teacherId,
  parent,
  onClose,
}: {
  teacherId: string
  parent: TeacherProfileContentRow
  onClose: () => void
}) {
  const toast = useToast()
  const lessonsQ = useMyLessons(teacherId, true)
  const create = useCreateLesson(teacherId)
  const update = useUpdateLesson()
  const del = useDeleteLesson()

  const [editing, setEditing] = useState<TeacherProfileLessonRow | null>(null)
  const [creating, setCreating] = useState(false)
  const [kind, setKind] = useState<ProfileLessonKind>('video')
  const [title, setTitle] = useState('')
  const [url, setUrl] = useState('')
  const [body, setBody] = useState('')
  const [duration, setDuration] = useState('')
  const [published, setPublished] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [deleting, setDeleting] = useState<TeacherProfileLessonRow | null>(null)
  const [menuLesson, setMenuLesson] = useState<TeacherProfileLessonRow | null>(null)
  const [preview, setPreview] = useState<TeacherProfileLessonRow | null>(null)
  const [uploadingPdf, setUploadingPdf] = useState(false)
  // (تصحيح المالك 2026-12-11 2:58) الصفحة تفتح تحت الـapp bar: بنقيس
  // ارتفاع الهيدر والشريط السفلي الفعليين بدل أرقام ثابتة.
  const [topOffset, setTopOffset] = useState(49)
  const [bottomOffset, setBottomOffset] = useState(0)
  const [uploadedName, setUploadedName] = useState<string | null>(null)
  const pdfInputRef = useRef<HTMLInputElement | null>(null)

  useEffect(() => {
    const header = document.querySelector('header')
    const nav = document.querySelector('nav.fixed.bottom-0')
    setTopOffset(header ? Math.round(header.getBoundingClientRect().height) : 49)
    setBottomOffset(nav ? Math.round(nav.getBoundingClientRect().height) : 0)
  }, [])

  // قفل تمرير الصفحة اللي تحتها والصفحة مفتوحة — مايفضلش فيه محتوى
  // بيتحرك ورا الصفحة وانت بتقلّب.
  useEffect(() => lockBodyScroll(), [])

  const lessons = (lessonsQ.data ?? []).filter((l) => l.course_id === parent.id)
  // (طلب المالك 2026-12-11) المشغّل بيفتح على أول درس فيديو وإلا أول درس،
  // والضغط على أي صف في القايمة بيبدّله فوق من غير خروج من الصفحة.
  const playerLesson =
    preview ?? lessons.find((l) => l.lesson_kind === 'video') ?? lessons[0] ?? null
  // وقت قراءة تقديري للمقال (~200 كلمة/دقيقة) — بيتحسب من النص نفسه
  const readingMinutes = (() => {
    if (!playerLesson || playerLesson.lesson_kind !== 'article') return 0
    const words = (playerLesson.body ?? '')
      .replace(/<[^>]*>/g, ' ')
      .trim()
      .split(/\s+/)
      .filter(Boolean).length
    return words ? Math.max(1, Math.round(words / 200)) : 0
  })()
  // (طلب المالك 2026-12-11) «التالي»: لما الفيديو يخلص بننقل للدرس اللي
  // بعده في نفس الصفحة، والمشغّل بيبدأ لوحده. الدرس اللي اتخطّى له
  // بنحفظ معرّفه عشان المشغّل الجديد يعرف يبدأ تلقائيًا.
  const [autoNextId, setAutoNextId] = useState<string | null>(null)
  const goToNextLesson = () => {
    if (!playerLesson) return
    const i = lessons.findIndex((l) => l.id === playerLesson.id)
    const next = i >= 0 ? lessons[i + 1] : undefined
    if (!next) return
    setAutoNextId(next.id)
    setPreview(next)
  }
  const menuIndex = menuLesson
    ? lessons.findIndex((l) => l.id === menuLesson.id)
    : -1
  const kindOptions =
    parent.kind === 'playlist' ? (['video'] as ProfileLessonKind[]) : ALL_KINDS

  const openCreate = () => {
    setKind('video')
    setTitle('')
    setUrl('')
    setBody('')
    setDuration('')
    setPublished(false)
    setError(null)
    setUploadedName(null)
    setCreating(true)
  }

  const openEdit = (lesson: TeacherProfileLessonRow) => {
    setKind(lesson.lesson_kind)
    setTitle(lesson.title)
    setUrl(lesson.external_url ?? '')
    setBody(lesson.body ?? '')
    setDuration(lesson.duration_label ?? '')
    setPublished(lesson.is_published)
    setError(null)
    setUploadedName(null)
    setEditing(lesson)
  }

  // رفع PDF لدرس: نفس نمط كتب 0105 — الرفع بيملأ حقل الرابط
  const pickPdf = async (file: File | null) => {
    if (!file) return
    const invalid = validateBookPdfFile(file)
    if (invalid) {
      setError(invalid)
      return
    }
    setError(null)
    setUploadingPdf(true)
    try {
      const publicUrl = await uploadLessonPdf(teacherId, file)
      setUrl(publicUrl)
      setUploadedName(file.name)
    } catch (err) {
      setError(err instanceof Error ? err.message : t('profile.errPdfUploadFailed'))
    } finally {
      setUploadingPdf(false)
    }
  }

  const save = () => {
    const input: LessonInput = {
      courseId: parent.id,
      title: title.trim(),
      lessonKind: kind,
      externalUrl: kind === 'article' ? null : url.trim() === '' ? null : url.trim(),
      body: kind === 'article' ? body.trim() : null,
      durationLabel: duration.trim() === '' ? null : duration.trim(),
      isPublished: published,
      sortOrder: editing
        ? editing.sort_order
        : lessons.reduce((max, l) => Math.max(max, l.sort_order), -1) + 1,
    }
    const problem = validateLessonInput(input, parent.kind)
    setError(problem)
    if (problem) return
    const done = () => {
      setCreating(false)
      setEditing(null)
      toast(t('profile.savedToast'))
    }
    if (editing) {
      update.mutate(
        { id: editing.id, data: input },
        { onSuccess: done, onError: () => setError(t('profile.errSaveGeneric')) },
      )
    } else {
      create.mutate(input, {
        onSuccess: done,
        onError: () => setError(t('profile.errSaveGeneric')),
      })
    }
  }

  const togglePublish = (lesson: TeacherProfileLessonRow) => {
    update.mutate(
      { id: lesson.id, data: inputFromRow(lesson, { isPublished: !lesson.is_published }) },
      { onError: () => toast(t('profile.errSaveGeneric')) },
    )
  }

  // الترتيب: تبديل موضعين متجاورين ثم تطبيع sort_order على
  // المواضع الجديدة (بيغطي تساوي القيم المخزّنة كمان)
  const move = (index: number, dir: -1 | 1) => {
    const next = [...lessons]
    const other = index + dir
    if (other < 0 || other >= next.length) return
    const a = next[index]
    const b = next[other]
    if (!a || !b) return
    next[index] = b
    next[other] = a
    next.forEach((row, i) => {
      if (row.sort_order !== i) {
        update.mutate(
          { id: row.id, data: inputFromRow(row, { sortOrder: i }) },
          { onError: () => toast(t('profile.errSaveGeneric')) },
        )
      }
    })
  }

  return createPortal(
    // (طلب المالك 2026-12-11 — «يفتح صفحة فيها البلاي ليست زي يوتيوب»)
    // صفحة كاملة بدل الشيت السفلي: هيدر رجوع + «درس جديد»، مشغّل ثابت
    // فوق بعرض الشاشة من الحرف للحرف و16/9، وقايمة دروس بتصغّرات تحته.
    //
    // (تصحيح المالك 2026-12-11 2:58) الصفحة تفتح **تحت الـapp bar**
    // مش فوقه: بتترسم في بوابة على body (زي Sheet) ومقصوصة بين ارتفاع
    // الهيدر وارتفاع الشريط السفلي المقاسين فعليًا — فيفضل الـapp bar
    // وشريط التبويبات ظاهرين زي أي صفحة، وخلفيتها معتمة تمامًا
    // (bg-bg صريح) مع قفل تمرير الصفحة اللي تحتها فمافيش حاجة بتعدّي.
    <div
      data-testid="lessons-page"
      className="fixed inset-x-0 z-30 flex flex-col overflow-hidden bg-bg"
      style={{ top: topOffset, bottom: bottomOffset }}
    >
      <div className="flex shrink-0 items-center gap-2 border-b border-border bg-card px-2 py-1.5">
        <button
          type="button"
          onClick={onClose}
          aria-label={t('profile.lessonsBack')}
          className="flex h-11 w-11 shrink-0 cursor-pointer items-center justify-center rounded-full border-0 bg-transparent text-text hover:bg-soft"
        >
          <ChevronRight size={24} />
        </button>
        <h2 className="type-section m-0 min-w-0 flex-1 truncate">
          {t('profile.lessonsTitle', { title: parent.title })}
        </h2>
        <Button size="sm" onClick={openCreate}>
          <Plus size={18} />
          {t('profile.lessonNew')}
        </Button>
      </div>

      {playerLesson ? (
        playerLesson.lesson_kind === 'video' && playerLesson.external_url ? (
          // المشغّل للفيديو بس (تصحيح المالك 2026-12-11 2:58)
          <div className="shrink-0 bg-black">
            <YouTubeEmbed
              key={playerLesson.id}
              url={playerLesson.external_url}
              title={playerLesson.title}
              flush
              autoStart={autoNextId === playerLesson.id}
              onEnded={goToNextLesson}
            />
          </div>
        ) : playerLesson.lesson_kind === 'article' ? (
          // المقال مساحة قراءة، مش صندوق فيديو: عنوان + وقت قراءة + النص
          <article className="shrink-0 border-b border-border bg-card">
            <div className="flex items-center gap-2 px-4 pt-3">
              <FileText size={18} className="shrink-0 text-primary" />
              <span className="rounded-full bg-primary/10 px-2 py-0.5 text-[12px] font-bold text-primary">
                {LESSON_KIND_LABELS.article}
              </span>
              {/* وقت القراءة: مدة الدرس اللي كتبها المدرس لو موجودة
                  (نفس اللي في الصف) وإلا تقدير من عدد الكلمات */}
              {playerLesson.duration_label ? (
                <span className="text-muted text-[12px]" dir="auto">
                  {playerLesson.duration_label}
                </span>
              ) : readingMinutes ? (
                <span className="text-muted text-[12px]">
                  {t('profile.readingTime', { n: readingMinutes })}
                </span>
              ) : null}
            </div>
            <h3 className="mt-1 mb-0 px-4 text-[16px] font-semibold">
              {playerLesson.title}
            </h3>
            <div className="max-h-[38vh] overflow-y-auto px-4 pb-4 pt-2">
              {playerLesson.body ? (
                <ArticleBody body={playerLesson.body} />
              ) : (
                <p className="text-muted type-secondary mb-0">
                  {t('profile.lessonNoBody')}
                </p>
              )}
            </div>
          </article>
        ) : playerLesson.external_url ? (
          <div className="shrink-0 bg-card p-4">
            <ContentMedia url={playerLesson.external_url} title={playerLesson.title} />
          </div>
        ) : null
      ) : null}

      {/* (طلب المالك 2026-12-11 3:25) اسم الدرس/الفيديو تحت المشغّل
          مباشرة — مش فوقه ولا جوّه القايمة بس. */}
      {playerLesson ? (
        <div className="shrink-0 border-b border-border bg-card px-4 py-2.5">
          <p className="m-0 text-[15px] font-semibold leading-snug">
            {playerLesson.title}
          </p>
          <p className="m-0 mt-1 flex flex-wrap items-center gap-1.5 text-muted text-[12px]">
            <span className="rounded-full bg-soft px-2 py-0.5 font-bold">
              {LESSON_KIND_LABELS[playerLesson.lesson_kind]}
            </span>
            {playerLesson.duration_label ? (
              <span dir="auto">{playerLesson.duration_label}</span>
            ) : null}
          </p>
        </div>
      ) : null}

      <div className="min-h-0 flex-1 overflow-y-auto px-3 py-3">
      {lessonsQ.isPending ? (
        <LoadingState />
      ) : lessonsQ.isError ? (
        isProfileSchemaMissing(lessonsQ.error) ? (
          <ProfileComingSoon />
        ) : (
          <ErrorState
            message={t('profile.errSaveGeneric')}
            onRetry={() => void lessonsQ.refetch()}
          />
        )
      ) : (
        <>
          {lessons.length === 0 ? (
            <Card className="text-center py-6">
              <p className="text-muted type-secondary mb-0">
                {t('profile.lessonsEmpty')}
              </p>
            </Card>
          ) : (
            lessons.map((lesson) => {
              const active = playerLesson?.id === lesson.id
              const isVideo = lesson.lesson_kind === 'video'
              const yt = lesson.external_url
                ? parseYouTubeUrl(lesson.external_url)
                : null
              const thumb = yt ? youTubeThumbnailUrl(yt) : null
              return (
                <div
                  key={lesson.id}
                  className={`mb-1.5 flex items-center gap-1 rounded-xl ${
                    active ? 'bg-primary/10' : ''
                  }`}
                >
                  <button
                    type="button"
                    onClick={() => setPreview(lesson)}
                    aria-current={active ? 'true' : undefined}
                    aria-label={`${t('profile.lessonPreview')}: ${lesson.title}`}
                    className={`flex min-w-0 flex-1 cursor-pointer items-center gap-3 rounded-xl border-0 bg-transparent p-2 text-start ${
                      active ? 'border-s-4 border-primary' : ''
                    }`}
                  >
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-[14.5px] font-semibold">
                        {lesson.title}
                      </span>
                      <span className="mt-1 flex flex-wrap items-center gap-1.5">
                        <span className="text-[12px] font-bold bg-soft text-muted rounded-full px-2 py-0.5">
                          {LESSON_KIND_LABELS[lesson.lesson_kind]}
                        </span>
                        <span className="text-[12px] font-bold bg-soft text-muted rounded-full px-2 py-0.5">
                          {lesson.is_published
                            ? t('profile.publishedChip')
                            : t('profile.draftChip')}
                        </span>
                        {lesson.duration_label ? (
                          <span className="text-muted type-secondary" dir="ltr">
                            {lesson.duration_label}
                          </span>
                        ) : null}
                      </span>
                    </span>
                    {/* المصغّرة على الشمال (ترتيب RTL: آخر عنصر) — من يوتيوب
                        لما اللينك يوتيوب، وإلا أيقونة النوع لا صورة مكسورة */}
                    <span
                      className={`relative flex h-[62px] w-[110px] shrink-0 items-center justify-center overflow-hidden rounded-lg ${
                        isVideo ? 'bg-soft' : 'bg-primary/10'
                      }`}
                    >
                      {thumb ? (
                        <img
                          src={thumb}
                          alt=""
                          loading="lazy"
                          className="h-full w-full object-cover"
                        />
                      ) : isVideo ? (
                        <Play size={20} className="text-muted" />
                      ) : (
                        <FileText size={22} className="text-primary" />
                      )}
                      {active && isVideo ? (
                        <span className="absolute inset-0 flex items-center justify-center bg-black/35 text-white">
                          <Play size={18} />
                        </span>
                      ) : null}
                    </span>
                  </button>
                  <button
                    type="button"
                    onClick={() => setMenuLesson(lesson)}
                    aria-label={t('profile.lessonActions')}
                    className="flex h-10 w-10 shrink-0 cursor-pointer items-center justify-center rounded-full border-0 bg-transparent text-muted hover:bg-soft"
                  >
                    <EllipsisVertical size={20} />
                  </button>
                </div>
              )
            })
          )}
        </>
      )}

      <Sheet
        open={creating || editing !== null}
        title={editing ? t('profile.lessonEdit') : t('profile.lessonNew')}
        onClose={() => {
          setCreating(false)
          setEditing(null)
        }}
      >
        <Field label={t('profile.kindLabel')}>
          <Select
            value={kind}
            onChange={(e) => setKind(e.target.value as ProfileLessonKind)}
          >
            {kindOptions.map((k) => (
              <option key={k} value={k}>
                {LESSON_KIND_LABELS[k]}
              </option>
            ))}
          </Select>
        </Field>
        <Field label={t('profile.lessonTitleLabel')}>
          <TextInput value={title} maxLength={160} onChange={(e) => setTitle(e.target.value)} />
        </Field>
        {kind === 'article' ? (
          <Field label={t('profile.lessonBodyLabel')}>
            <TextArea value={body} rows={8} maxLength={40000} onChange={(e) => setBody(e.target.value)} />
          </Field>
        ) : (
          <>
            <Field label={t('profile.lessonUrlLabel')}>
              <TextInput
                dir="ltr"
                value={url}
                onChange={(e) => {
                  setUrl(e.target.value)
                  setUploadedName(null)
                }}
                placeholder="https://…"
              />
            </Field>
            {kind === 'video' ? (
              <p className="text-muted text-[12.5px] mt-1 mb-4">
                {t('profile.lessonUrlHintVideo')}
              </p>
            ) : (
              <div className="mb-4">
                <input
                  ref={pdfInputRef}
                  type="file"
                  accept="application/pdf,.pdf"
                  className="hidden"
                  onChange={(e) => {
                    void pickPdf(e.target.files?.[0] ?? null)
                    e.target.value = ''
                  }}
                />
                <Button
                  variant="soft"
                  onClick={() => pdfInputRef.current?.click()}
                  disabled={uploadingPdf}
                  className="min-h-[48px] px-3 text-[13.5px]"
                >
                  <Upload size={18} />
                  {uploadingPdf ? t('profile.bookUploading') : t('profile.bookUploadAction')}
                </Button>
                {uploadedName ? (
                  <p className="text-[12.5px] mt-2 mb-0 font-semibold">
                    {t('profile.bookUploaded', { name: uploadedName })}
                  </p>
                ) : null}
              </div>
            )}
          </>
        )}
        <Field label={t('profile.lessonDurationLabel')}>
          <TextInput
            dir="ltr"
            value={duration}
            maxLength={40}
            onChange={(e) => setDuration(e.target.value)}
            placeholder="12:30"
          />
        </Field>
        <p className="text-muted text-[12.5px] mt-1 mb-4">
          {t('profile.lessonDurationHint')}
        </p>
        <label className="flex items-center justify-between gap-3 mb-4 cursor-pointer">
          <span className="text-[14px] font-semibold">{t('profile.publishAction')}</span>
          <input
            type="checkbox"
            className="h-6 w-6 shrink-0 accent-primary"
            checked={published}
            onChange={(e) => setPublished(e.target.checked)}
          />
        </label>
        {error ? <FormError message={error} /> : null}
        <Button full onClick={save} disabled={create.isPending || update.isPending || uploadingPdf}>
          {t('profile.saveAction')}
        </Button>
      </Sheet>

      <Sheet
        open={menuLesson !== null}
        title={menuLesson?.title}
        onClose={() => setMenuLesson(null)}
      >
        {menuLesson ? (
          <div className="flex flex-col gap-1">
            <button
              type="button"
              className={MENU_ROW_CLASS}
              onClick={() => {
                const l = menuLesson
                setMenuLesson(null)
                openEdit(l)
              }}
            >
              <Pencil size={18} />
              {t('profile.editAction')}
            </button>
            <button
              type="button"
              className={MENU_ROW_CLASS}
              onClick={() => {
                const l = menuLesson
                setMenuLesson(null)
                togglePublish(l)
              }}
            >
              {menuLesson.is_published ? <EyeOff size={18} /> : <Eye size={18} />}
              {menuLesson.is_published
                ? t('profile.unpublishAction')
                : t('profile.publishAction')}
            </button>
            <button
              type="button"
              className={MENU_ROW_CLASS}
              disabled={menuIndex <= 0}
              onClick={() => {
                setMenuLesson(null)
                move(menuIndex, -1)
              }}
            >
              <ArrowUp size={18} />
              {t('profile.moveUp')}
            </button>
            <button
              type="button"
              className={MENU_ROW_CLASS}
              disabled={menuIndex < 0 || menuIndex >= lessons.length - 1}
              onClick={() => {
                setMenuLesson(null)
                move(menuIndex, 1)
              }}
            >
              <ArrowDown size={18} />
              {t('profile.moveDown')}
            </button>
            <button
              type="button"
              className={`${MENU_ROW_CLASS} text-bad-text`}
              onClick={() => {
                const l = menuLesson
                setMenuLesson(null)
                setDeleting(l)
              }}
            >
              <Trash2 size={18} />
              {t('profile.deleteAction')}
            </button>
          </div>
        ) : null}
      </Sheet>

      <DangerConfirmSheet
        open={deleting !== null}
        title={t('profile.lessonDeleteConfirmTitle')}
        entityName={deleting?.title ?? ''}
        lines={[t('profile.lessonDeleteConfirmBody')]}
        mode="delete"
        confirmLabel={t('profile.deleteAction')}
        pending={del.isPending}
        onConfirm={() => {
          if (!deleting) return
          del.mutate(deleting.id, {
            onSuccess: () => {
              setDeleting(null)
              toast(t('profile.savedToast'))
            },
          })
        }}
        onClose={() => setDeleting(null)}
      />
      </div>
    </div>,
    document.body,
  )
}
