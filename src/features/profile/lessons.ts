import { AlignLeft, FileText, Play } from 'lucide-react'
import { t } from '../../i18n'
import type { ProfileLessonKind } from '../../types/database'

// ===========================================================================
// مساعدات مدة الدروس النقية (0113): ‏duration_label نص حر للعرض
// («12:30» أو «١٥ دقيقة») — الدوال هنا بتفهم صيغ الساعة بس
// (M:SS وH:MM:SS، بأرقام ASCII أو عربية مشرقية) عشان تحسب إجمالي
// مدة الكورس المعروض للطالب؛ أي نص تاني بيرجع null ويُعرض كما هو
// في صف الدرس نفسه من غير ما يدخل الإجمالي.
// ===========================================================================

/** تحويل الأرقام العربية المشرقية (U+0660–U+0669) لمقابلاتها اللاتينية */
function toAsciiDigits(s: string): string {
  return s.replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x660))
}

const CLOCK_RE = /^(\d{1,3}):([0-5]\d)(?::([0-5]\d))?$/

/**
 * فهم تسمية مدة بصيغة ساعة: «M:SS» أو «H:MM:SS» — يرجع الثواني
 * أو null لأي شكل تاني (نص حر/فارغ/أجزاء خارج 00–59).
 */
export function parseDurationLabelSeconds(
  label: string | null | undefined,
): number | null {
  if (!label) return null
  const m = CLOCK_RE.exec(toAsciiDigits(label.trim()))
  if (!m) return null
  const first = Number(m[1])
  const second = Number(m[2])
  const third = m[3] === undefined ? null : Number(m[3])
  return third === null ? first * 60 + second : first * 3600 + second * 60 + third
}

/** أيقونة كل نوع درس في قوائم العرض والإدارة */
export const LESSON_KIND_ICONS: Record<ProfileLessonKind, typeof Play> = {
  video: Play,
  pdf: FileText,
  article: AlignLeft,
}

/** تسمية كل نوع درس من القاموس */
export const LESSON_KIND_LABELS: Record<ProfileLessonKind, string> = {
  video: t('profile.lessonKindVideo'),
  pdf: t('profile.lessonKindPdf'),
  article: t('profile.lessonKindArticle'),
}

function pad2(n: number): string {
  return String(n).padStart(2, '0')
}

/** تنسيق ثوانٍ لتسمية ساعة: «M:SS» تحت الساعة و«H:MM:SS» فوقها */
export function formatDurationSeconds(totalSeconds: number): string {
  const h = Math.floor(totalSeconds / 3600)
  const m = Math.floor((totalSeconds % 3600) / 60)
  const s = totalSeconds % 60
  return h > 0 ? `${h}:${pad2(m)}:${pad2(s)}` : `${m}:${pad2(s)}`
}

/**
 * إجمالي مدة مجموعة دروس: مجموع التسميات القابلة للفهم منسّقاً —
 * أو null لو مفيش ولا تسمية واحدة قابلة للفهم (فالإجمالي يُحذف
 * من العرض بدل ما يظهر صفراً مضلّلاً).
 */
export function totalDurationLabel(
  lessons: { durationLabel: string | null }[],
): string | null {
  let total = 0
  let any = false
  for (const lesson of lessons) {
    const secs = parseDurationLabelSeconds(lesson.durationLabel)
    if (secs !== null) {
      total += secs
      any = true
    }
  }
  return any ? formatDurationSeconds(total) : null
}
