import { t } from '../../i18n'
import { db } from '../../lib/supabase'
import { friendlyDbError } from '../../lib/supabaseErrors'
import { waLink } from '../../lib/format'
import { normalizeArabicNumberText } from '../../lib/digits'
import type {
  AssessmentInput,
  AssessmentQuestionRow,
  AssessmentRow,
  AssessmentType,
  QuestionInput,
  QuestionType,
  ScoreRow,
  ScoreSource,
  Tables,
} from '../../types/database'
import { todayStr } from '../home/api'
import {
  resolveGuardian,
  type GuardianContact,
  type RosterStudent,
} from '../attendance/api'

export { todayStr }
export type { RosterStudent, GuardianContact }

// ---------------------------------------------------------------------------
// الأنواع — enums المخطط حرفياً: assessment_type ('exam'|'homework')
// و question_type ('mcq'|'essay')
// ---------------------------------------------------------------------------

export const ASSESSMENT_TYPES: { code: AssessmentType; label: string }[] = [
  { code: 'exam', label: t('grades.typeExam') },
  { code: 'homework', label: t('grades.typeHomework') },
]

export const ASSESSMENT_TYPE_LABELS: Record<AssessmentType, string> = {
  exam: t('grades.typeExam'),
  homework: t('grades.typeHomework'),
}

export const QUESTION_TYPES: { code: QuestionType; label: string }[] = [
  { code: 'mcq', label: t('grades.questionMcq') },
  { code: 'essay', label: t('grades.questionEssay') },
]


/** حروف اختيارات الـ MCQ في ورقة الامتحان (المرجع §4 مودال examSheet) */
export const OPTION_LETTERS = [
  t('grades.optionLetterA'),
  t('grades.optionLetterB'),
  t('grades.optionLetterC'),
  t('grades.optionLetterD'),
]

// ---------------------------------------------------------------------------
// النسب والتقدير — المرجع §3.4/§3.11: النسبة = الدرجة ÷ النهائية × 100.
// لون الشارة: أخضر إن كانت النسبة ≥ نسبة النجاح (pass ÷ max)، أحمر إن < 50%،
// وإلا كهرماني؛ وبلا درجة = رمادي.
// ---------------------------------------------------------------------------

export function pctOf(score: number, max: number): number | null {
  if (!(max > 0)) return null
  return Math.round((score / max) * 100)
}

export function passPctOf(a: Pick<AssessmentRow, 'max_score' | 'pass_score'>): number {
  if (!(a.max_score > 0)) return 0
  return (a.pass_score / a.max_score) * 100
}

export type PctTone = 'ok' | 'warn' | 'bad' | 'none'

export function pctTone(
  pct: number | null,
  a: Pick<AssessmentRow, 'max_score' | 'pass_score'>,
): PctTone {
  if (pct == null) return 'none'
  if (pct >= passPctOf(a)) return 'ok'
  if (pct < 50) return 'bad'
  return 'warn'
}

export const TONE_BADGE: Record<PctTone, string> = {
  ok: 'bg-ok text-white',
  warn: 'bg-warn text-white',
  bad: 'bg-bad text-white',
  none: 'bg-muted/15 text-muted border border-border',
}

/** تنسيق رقم درجة/نهائية: بلا كسور زائدة (20 بدل 20.00، و12.5 كما هي) */
export function fmtScore(n: number): string {
  return String(Math.round(n * 100) / 100)
}

// ---------------------------------------------------------------------------
// التقييمات — جدول assessments في المخطط حرفياً
// (id, teacher_id, group_id, title, type, assess_date, max_score, pass_score)
// ---------------------------------------------------------------------------

const ASSESS_COLS =
  'id, teacher_id, group_id, title, type, assess_date, max_score, pass_score, created_at, updated_at'
const QUESTION_COLS =
  'id, teacher_id, assessment_id, position, type, text, options, correct_answer, points, created_at'
const SCORE_COLS =
  'teacher_id, assessment_id, student_id, score, source, exam_attempt_id, created_at, updated_at'

function toAssessment(row: AssessmentRow): AssessmentRow {
  return {
    ...row,
    max_score: Number(row.max_score) || 0,
    pass_score: Number(row.pass_score) || 0,
  }
}

export interface AssessmentListItem extends AssessmentRow {
  group_name: string
  /** عدد الدرجات المسجلة في scores */
  scored_count: number
  /** متوسط نسب الطلاب المسجلين % — null عند غياب أي درجة */
  avg_pct: number | null
  /** عدد أسئلة البنك المرتبطة (assessment_questions) */
  questions_count: number
}

/** كل تقييمات المدرس — الأحدث أولاً (بالتاريخ ثم الإنشاء)، مع إحصاءات محسوبة */
export async function fetchAssessments(teacherId: string): Promise<AssessmentListItem[]> {
  const supa = db()
  const { data, error } = await supa
    .from('assessments')
    .select(`${ASSESS_COLS}, groups(name)`)
    .eq('teacher_id', teacherId)
    .order('assess_date', { ascending: false })
    .order('created_at', { ascending: false })
  if (error) throw error
  const rows = (data ?? []).map((row) => {
    return { base: toAssessment(row), group_name: row.groups?.name ?? '—' }
  })
  if (rows.length === 0) return []

  const ids = rows.map((r) => r.base.id)
  const maxById = new Map(rows.map((r) => [r.base.id, r.base.max_score]))

  const { data: scoreData, error: scoreErr } = await supa
    .from('scores')
    .select('assessment_id, score')
    .eq('teacher_id', teacherId)
    .in('assessment_id', ids)
  if (scoreErr) throw scoreErr
  const scoreAgg = new Map<string, { count: number; pctSum: number }>()
  for (const s of scoreData ?? []) {
    const max = maxById.get(s.assessment_id) ?? 0
    const cur = scoreAgg.get(s.assessment_id) ?? { count: 0, pctSum: 0 }
    cur.count += 1
    if (max > 0) cur.pctSum += (Number(s.score) / max) * 100
    scoreAgg.set(s.assessment_id, cur)
  }

  const { data: qData, error: qErr } = await supa
    .from('assessment_questions')
    .select('assessment_id')
    .eq('teacher_id', teacherId)
    .in('assessment_id', ids)
  if (qErr) throw qErr
  const qCount = new Map<string, number>()
  for (const q of qData ?? []) {
    qCount.set(q.assessment_id, (qCount.get(q.assessment_id) ?? 0) + 1)
  }

  return rows.map(({ base, group_name }) => {
    const agg = scoreAgg.get(base.id)
    return {
      ...base,
      group_name,
      scored_count: agg?.count ?? 0,
      avg_pct: agg && agg.count > 0 ? Math.round(agg.pctSum / agg.count) : null,
      questions_count: qCount.get(base.id) ?? 0,
    }
  })
}

export interface AssessmentWithGroup extends AssessmentRow {
  group_name: string
}

export async function fetchAssessment(
  teacherId: string,
  assessmentId: string,
): Promise<AssessmentWithGroup | null> {
  const { data, error } = await db()
    .from('assessments')
    .select(`${ASSESS_COLS}, groups(name)`)
    .eq('teacher_id', teacherId)
    .eq('id', assessmentId)
    .maybeSingle()
  if (error) throw error
  if (!data) return null
  return { ...toAssessment(data), group_name: data.groups?.name ?? '—' }
}

/**
 * تحقق نقي من نهائية/درجة نجاح تقييم قبل أي حفظ (3A-928): نهائية 20
 * ونجاح 30 كانت تُحفظ بصمت (النموذج كان يحذّر فقط ولا يمنع) — فتستحيل
 * كل النجاحات وتضطرب النسب. يعيد رسالة الخطأ العربية أو null.
 */
/**
 * أقصى درجة نهائية معقولة لامتحان واحد (MR-D24): العمود numeric(8,2)
 * يقبل حتى 999999.99، فنهائية ضخمة (مثال: مليار) كانت تمرّ من التحقق
 * ثم تفشل في القاعدة بخطأ الحفظ العام. 10000 سخية جداً لأي امتحان
 * حقيقي وتمنع القيم العبثية قبل أي كتابة.
 */
// (QA-3) زين جرّب ١٠٬٠٠٠ والدرجة النهائية اتقبلت — السقف القديم 10000 كان
// بيسمح بيها بالظبط. السقف المنطقي لمادة واحدة: 1000 (أعلى من أي مجموع
// درجات واقعي، وأقل بكتير من أي رقم عبثي). لو اتغيّر، ده المكان الوحيد.
export const MAX_ASSESSMENT_SCORE = 1000

/** تحقق مفصّل لكل حقل — المصدر الوحيد لحقيقة صلاحية الدرجات. */
export function validateAssessmentFields(input: Pick<AssessmentInput, 'max_score' | 'pass_score'>): {
  maxError: string | null
  passError: string | null
} {
  let maxError: string | null = null
  if (!Number.isFinite(input.max_score) || input.max_score <= 0) {
    maxError = t('grades.maxScoreInvalid')
  } else if (input.max_score > MAX_ASSESSMENT_SCORE) {
    // الرسالة لازم تقول الحد الأقصى نفسه، مش «مرفوض» بس
    maxError = t('grades.maxScoreTooLarge', { max: fmtScore(MAX_ASSESSMENT_SCORE) })
  }
  let passError: string | null = null
  if (!Number.isFinite(input.pass_score) || input.pass_score < 0) {
    passError = t('grades.passScoreInvalid')
  } else if (
    maxError === null &&
    input.pass_score > input.max_score
  ) {
    // منع صارم لا تحذير (3A-928): نجاح فوق النهائية يُعطّل الحفظ
    // ويظهر كخطأ حقل — كانت الصيغة القديمة تحذّر فقط وتحفظ 20/30 بصمت
    passError = t('grades.passAboveMax', {
      pass: fmtScore(input.pass_score),
      max: fmtScore(input.max_score),
    })
  }
  return { maxError, passError }
}

export function validateAssessmentInput(
  input: Pick<AssessmentInput, 'max_score' | 'pass_score'>,
): string | null {
  const { maxError, passError } = validateAssessmentFields(input)
  return maxError ?? passError
}

export async function createAssessment(
  teacherId: string,
  input: AssessmentInput,
): Promise<AssessmentRow> {
  const invalid = validateAssessmentInput(input)
  if (invalid) throw new Error(invalid)
  const { data, error } = await db()
    .from('assessments')
    .insert({ teacher_id: teacherId, ...input })
    .select(ASSESS_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return toAssessment(data)
}

/**
 * رسالة رفض خفض النهائية تحت أعلى درجة محفوظة (MR-D81) أو null.
 * منع صارم بنمط 3A-928: الدرجات المحفوظة لا تتغيّر بتعديل التقييم،
 * فالنهائية لا تنزل تحت أعلاها أبداً — وإلا ظهرت نسب فوق 100%
 * (18/15 = 120%) وشارات نجاح زائفة.
 */
export function maxBelowRecordedScoreError(
  maxScore: number,
  topScore: number | null,
): string | null {
  if (topScore === null || !Number.isFinite(maxScore) || maxScore >= topScore) return null
  return t('grades.maxBelowRecordedScore', {
    top: fmtScore(topScore),
    max: fmtScore(maxScore),
  })
}

/** أعلى درجة محفوظة فعلياً لتقييم من جدول scores — null عند غياب أي درجة */
export async function fetchTopRecordedScore(
  teacherId: string,
  assessmentId: string,
): Promise<number | null> {
  const { data, error } = await db()
    .from('scores')
    .select('score')
    .eq('teacher_id', teacherId)
    .eq('assessment_id', assessmentId)
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  let top: number | null = null
  for (const r of data ?? []) {
    const v = Number(r.score) || 0
    if (top === null || v > top) top = v
  }
  return top
}

export async function updateAssessment(
  teacherId: string,
  assessmentId: string,
  input: AssessmentInput,
): Promise<AssessmentRow> {
  const invalid = validateAssessmentInput(input)
  if (invalid) throw new Error(invalid)
  // منع صارم (MR-D81): خفض النهائية تحت أعلى درجة محفوظة كان يُحفظ
  // بصمت (PATCH 200) — نرفض هنا قبل أي كتابة مهما كان مصدر النداء.
  const below = maxBelowRecordedScoreError(
    input.max_score,
    await fetchTopRecordedScore(teacherId, assessmentId),
  )
  if (below) throw new Error(below)
  const { data, error } = await db()
    .from('assessments')
    .update(input)
    .eq('teacher_id', teacherId)
    .eq('id', assessmentId)
    .select(ASSESS_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return toAssessment(data)
}

/**
 * حذف تقييم (المرجع §4: زر «حذف الامتحان» في مودال التعديل) — أسئلته ودرجاته
 * تُحذف تلقائياً بقيود المخطط ON DELETE CASCADE على assessment_questions
 * و scores.
 */
export async function deleteAssessment(teacherId: string, assessmentId: string): Promise<void> {
  const { error } = await db()
    .from('assessments')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', assessmentId)
  if (error) throw friendlyDbError(error, t('common.deleteError'))
}

// ---------------------------------------------------------------------------
// الدرجات — جدول scores، مفتاحه الأساسي (assessment_id, student_id).
// غياب الصف = لا درجة مسجلة (المرجع §2.2)، فمسح درجة طالب = حذف صفّه،
// وحفظ درجة = upsert على قيد المفتاح الأساسي.
// ---------------------------------------------------------------------------

/**
 * صف درجة من العميل الم typed: ‏source نص في الأنواع المولّدة ومقيّد
 * بقيد CHECK في المخطط (scores_source_check) لقيمتي ScoreSource —
 * التضييق هنا توثيق لذلك القيد (انظر types/database.ts).
 */
function toScoreRow(r: Tables<'scores'>): ScoreRow {
  return { ...r, source: r.source as ScoreSource, score: Number(r.score) || 0 }
}

export async function fetchAssessmentScores(
  teacherId: string,
  assessmentId: string,
): Promise<ScoreRow[]> {
  const { data, error } = await db()
    .from('scores')
    .select(SCORE_COLS)
    .eq('teacher_id', teacherId)
    .eq('assessment_id', assessmentId)
  if (error) throw error
  return (data ?? []).map(toScoreRow)
}

export interface ScoreEntry {
  studentId: string
  /** null = مسح الدرجة (حذف الصف) */
  score: number | null
}

/**
 * تحليل خام حقل الدرجة (MR-D26): '' = مسح الدرجة، رقم ≥ 0 = درجة،
 * غير ذلك = غير صالح. يُقرأ النص حرفياً كما كُتب — لا تحويل صامت:
 * حقل type=number كان يطهّر ضربات وسيطة ('-' و'1e') إلى '' فيُقرأ
 * مسحاً صامتاً، و'1e3' تُبتلع إلى '3'. مع type=text يصل النص كاملاً
 * هنا فيُرفض برسالة محددة بدل الابتلاع.
 * استثناء واحد مقصود (MR-D80): الأرقام العربية (٠-٩ / ۰-۹) وفواصلها
 * تُطبَّع للاتينية قبل التحليل — «١٨» درجة صحيحة كتبها المدرّس بلوحة
 * عربية، وكانت تُرفض بصمت لأن Number('١٨') = NaN.
 */
export function parseScoreRaw(raw: string): { score: number | null; valid: boolean } {
  const t = normalizeArabicNumberText(raw).trim()
  if (t === '') return { score: null, valid: true }
  const n = Number(t)
  return Number.isFinite(n) && n >= 0 ? { score: n, valid: true } : { score: null, valid: false }
}

/**
 * تحقق نقي من درجات قبل الحفظ (3A-913): الدرجة لازم تكون رقماً محدوداً
 * بين 0 والنهائية — بلا حد أعلى كان 30/20 يتقبل ويتعرض 125%.
 * يعيد أول مدخل مخالف أو null إن كانت كلها سليمة.
 */
export function validateScoreEntries(
  entries: ScoreEntry[],
  maxScore: number,
): ScoreEntry | null {
  for (const e of entries) {
    if (e.score == null) continue
    if (!Number.isFinite(e.score) || e.score < 0 || e.score > maxScore) return e
  }
  return null
}

/** حفظ جماعي: upsert واحد للدرجات المدخلة + حذف صفوف الدرجات الممسوحة */
export async function saveScores(
  teacherId: string,
  assessmentId: string,
  entries: ScoreEntry[],
): Promise<void> {
  const supa = db()
  // النهائية هي الحاكم: أي درجة فوقها تُرفض قبل أي كتابة — القيد في
  // المخطط (scores.score >= 0) لا يمنع تجاوز النهائية.
  const { data: assess, error: assessErr } = await supa
    .from('assessments')
    .select('max_score')
    .eq('teacher_id', teacherId)
    .eq('id', assessmentId)
    .maybeSingle()
  if (assessErr) throw friendlyDbError(assessErr, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  if (assess) {
    const bad = validateScoreEntries(entries, Number(assess.max_score) || 0)
    if (bad) {
      throw new Error(t('grades.scoreAboveMax', { max: fmtScore(Number(assess.max_score) || 0) }))
    }
  }
  const upserts = entries
    .filter((e): e is { studentId: string; score: number } => e.score != null)
    .map((e) => ({
      teacher_id: teacherId,
      assessment_id: assessmentId,
      student_id: e.studentId,
      score: e.score,
      // إدخال يدوي صريح (0010): أي حفظ من شاشة الدرجات يصفّر مصدر
      // الامتحان الإلكتروني — الترحيل التلقائي وحده يضبط 'online_exam'
      source: 'manual' as const,
      exam_attempt_id: null,
    }))
  if (upserts.length > 0) {
    const { error } = await supa
      .from('scores')
      .upsert(upserts, { onConflict: 'assessment_id,student_id' })
    if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
  const deletions = entries.filter((e) => e.score == null).map((e) => e.studentId)
  if (deletions.length > 0) {
    const { error } = await supa
      .from('scores')
      .delete()
      .eq('teacher_id', teacherId)
      .eq('assessment_id', assessmentId)
      .in('student_id', deletions)
    if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  }
}

/**
 * رسالة درجة الامتحان لولي الأمر عبر واتساب (wa.me يدوي — المرجع §5.6):
 * «أهلاً {guardian}، درجة {name} في {title} هي {v} من {max} ‏({pct}%).»
 * الرقم: ولي الأمر المرتبط (guardians) أولاً ثم guardian_phone ثم موبايل
 * الطالب — نفس ترتيب وحدة الحضور (resolveGuardian).
 */
export function scoreWaUrl(
  student: RosterStudent,
  contact: GuardianContact | undefined,
  assessment: Pick<AssessmentRow, 'title' | 'max_score'>,
  score: number,
): string | null {
  const { name: guardianName, phone } = resolveGuardian(student, contact)
  const base = waLink(phone)
  if (!base) return null
  const pct = pctOf(score, assessment.max_score)
  const msg = t('grades.scoreWaMessage', {
    guardian: guardianName,
    name: student.name,
    title: assessment.title,
    score: fmtScore(score),
    max: fmtScore(assessment.max_score),
    pct: pct ?? 0,
  })
  return `${base}?text=${encodeURIComponent(msg)}`
}

// ---------------------------------------------------------------------------
// بنك الأسئلة الأساسي — نموذج المخطط: لا يوجد جدول بنك مستقل؛ الأسئلة
// تعيش في assessment_questions مرتبطة بتقييم واحد (assessment_id) بترتيب
// position، وهي نفس بنية المرجع (questions[] داخل التقييم §2.2).
// حدود النموذج: سؤال لا يُعاد استخدامه عبر تقييمات مختلفة إلا بنسخه يدوياً،
// ولا يوجد تجميع موضوعي/بحث عابر للتقييمات — ذلك خارج نطاق «الأساسي»
// المطلوب في هذه الخطوة حسب خطة المرحلة.
// ---------------------------------------------------------------------------

function toQuestion(row: Tables<'assessment_questions'>): AssessmentQuestionRow {
  const opts = row.options
  return {
    ...row,
    options: Array.isArray(opts) ? (opts as string[]) : null,
    points: Number(row.points) || 0,
  }
}

export async function fetchQuestions(
  teacherId: string,
  assessmentId: string,
): Promise<AssessmentQuestionRow[]> {
  const { data, error } = await db()
    .from('assessment_questions')
    .select(QUESTION_COLS)
    .eq('teacher_id', teacherId)
    .eq('assessment_id', assessmentId)
    .order('position', { ascending: true })
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data ?? []).map(toQuestion)
}

export interface QuestionFieldErrors {
  text?: string
  points?: string
}

/**
 * تحقق نقي من سؤال قبل أي حفظ (3A-952): نفس قواعد نموذج الإضافة —
 * النص إلزامي، والدرجة رقم ≥ 0. يعيد أخطاء كل حقل على حدة ليعرضها
 * النموذج تحت حقلها (نمط passAboveMax في نموذج التقييم).
 */
export function validateQuestionInput(
  input: Pick<QuestionInput, 'text' | 'points'> & { max_score?: number },
): QuestionFieldErrors {
  const errors: QuestionFieldErrors = {}
  if (input.text.trim().length === 0) errors.text = t('grades.builderTextRequired')
  if (!Number.isFinite(input.points) || input.points < 0) {
    errors.points = t('grades.builderPointsInvalid')
  } else if (
    // (QA-3) سؤال واحد ما ياخدش أكتر من الدرجة النهائية للامتحان. القاعدة
    // تشتغل بس لما الامتحان له سقف حقيقي: مدرس بيبني الأسئلة قبل ما يحدد
    // الدرجة النهائية (أو سقفها صفر) مش بيتقفل.
    typeof input.max_score === 'number' &&
    Number.isFinite(input.max_score) &&
    input.max_score > 0 &&
    input.points > input.max_score
  ) {
    errors.points = t('grades.builderPointsAboveMax', {
      points: fmtScore(input.points),
      max: fmtScore(input.max_score),
    })
  }
  return errors
}

/** أول خطأ حقل في مدخل السؤال — للرمي من طبقة الـ API (نمط validateAssessmentInput) */
export function questionInputError(errors: QuestionFieldErrors): string | null {
  return errors.text ?? errors.points ?? null
}

/** إضافة سؤال في نهاية قائمة التقييم (position = عدد الأسئلة الحالي) */
export async function addQuestion(
  teacherId: string,
  assessmentId: string,
  input: QuestionInput,
  position: number,
): Promise<AssessmentQuestionRow> {
  const invalid = questionInputError(validateQuestionInput(input))
  if (invalid) throw new Error(invalid)
  const { data, error } = await db()
    .from('assessment_questions')
    .insert({ teacher_id: teacherId, assessment_id: assessmentId, position, ...input })
    .select(QUESTION_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return toQuestion(data)
}

/**
 * تعديل سؤال في مكانه (3A-952): UPDATE على الصف نفسه — نفس الـ id
 * ونفس الـ position؛ درجات scores (لكل تقييم لا لكل سؤال) لا تُمسّ،
 * ولقطات عرض محاولات الامتحان الإلكتروني تظل مربوطة بنفس الـ id،
 * فالحذف + إعادة الإضافة (التي تضيّع الربط والدرجات) ليست بديلاً.
 * تغيير الدرجة قد يخلّ بمجموع النهائية — صفحة التفاصيل تُظهر تحذير
 * عدم التطابق وزر المزامنة كما في الإضافة/الحذف (لا مزامنة تلقائية).
 */
export async function updateQuestion(
  teacherId: string,
  questionId: string,
  input: QuestionInput,
): Promise<AssessmentQuestionRow> {
  const invalid = questionInputError(validateQuestionInput(input))
  if (invalid) throw new Error(invalid)
  const { data, error } = await db()
    .from('assessment_questions')
    .update(input)
    .eq('teacher_id', teacherId)
    .eq('id', questionId)
    .select(QUESTION_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return toQuestion(data)
}

/** حذف سؤال — فوري بلا تأكيد كما في المرجع (§5.10: حذف سؤال فوري) */
export async function deleteQuestion(teacherId: string, questionId: string): Promise<void> {
  const { error } = await db()
    .from('assessment_questions')
    .delete()
    .eq('teacher_id', teacherId)
    .eq('id', questionId)
  if (error) throw friendlyDbError(error, t('common.deleteError'))
}

/**
 * مزامنة الدرجة النهائية (المرجع §5.7 ‏sync-exam-max): max الجديد = مجموع
 * درجات الأسئلة (يُستدعى فقط عند وجود مجموع > 0)، ودرجة النجاح تُعاد
 * ضبطها = نصف النهائية مقرباً.
 */
export async function syncAssessmentMax(
  teacherId: string,
  assessment: AssessmentRow,
  questionsTotal: number,
): Promise<AssessmentRow> {
  const { data, error } = await db()
    .from('assessments')
    .update({ max_score: questionsTotal, pass_score: Math.round(questionsTotal / 2) })
    .eq('teacher_id', teacherId)
    .eq('id', assessment.id)
    .select(ASSESS_COLS)
    .single()
  if (error) throw friendlyDbError(error, t('common.saveError'), t('common.saveBlockedByMissingLink'))
  return toAssessment(data)
}

// ---------------------------------------------------------------------------
// درجات طالب واحد — لتبويب الدرجات في ملف الطالب (المرجع §3.4):
// تقييماته ودرجاته من scores فعلياً مع بيانات التقييم ومجموعته.
// ---------------------------------------------------------------------------

export interface StudentScoreItem {
  assessment_id: string
  title: string
  type: AssessmentType
  assess_date: string
  group_id: string
  group_name: string
  max_score: number
  pass_score: number
  score: number
  /** مصدر الدرجة (0010): 'online_exam' = مُرحَّلة من امتحان إلكتروني */
  source: 'manual' | 'online_exam'
  /** النسبة % مقربة — محسوبة دائماً من الدرجة والنهائية */
  pct: number
}

export async function fetchStudentScores(
  teacherId: string,
  studentId: string,
): Promise<StudentScoreItem[]> {
  const { data, error } = await db()
    .from('scores')
    .select(
      'assessment_id, score, source, assessments!inner(title, type, assess_date, group_id, max_score, pass_score, groups(name))',
    )
    .eq('teacher_id', teacherId)
    .eq('student_id', studentId)
  if (error) throw error
  const rows = (data ?? []).map((row) => {
    const a = row.assessments
    const max = Number(a.max_score) || 0
    const score = Number(row.score) || 0
    return {
      assessment_id: row.assessment_id,
      title: a.title ?? '—',
      type: a.type ?? 'exam',
      assess_date: a.assess_date ?? '',
      group_id: a.group_id ?? '',
      group_name: a.groups?.name ?? '—',
      max_score: max,
      pass_score: Number(a.pass_score) || 0,
      score,
      source: (row.source === 'online_exam'
        ? 'online_exam'
        : 'manual') as StudentScoreItem['source'],
      pct: max > 0 ? Math.round((score / max) * 100) : 0,
    }
  })
  // الأحدث أولاً — ترتيب محلي لأن الترتيب على جدول مرتبط غير مضمون الشكل هنا
  rows.sort((a, b) => b.assess_date.localeCompare(a.assess_date))
  return rows
}
