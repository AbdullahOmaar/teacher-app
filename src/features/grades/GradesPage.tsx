import { invalidatePrefixes } from '../../lib/invalidate'
import { displayErrorMessage } from '../../lib/supabaseErrors'
import { useMemo, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { t } from '../../i18n'
import { Card } from '../../components/ui/Card'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { NotebookPen } from 'lucide-react'
import { EmptyState } from '../../components/ui/EmptyState'
import { Fab } from '../../components/ui/Fab'
import { Chip, ChipRow } from '../../components/ui/form'
import { ErrorState, LoadingState, NoTeacherProfile, SignInRequired } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { formatDateLabel, MONTH_NAMES } from '../schedule/api'
import { useGroups } from '../groups/hooks'
import { SG } from '../students/hooks'
import { ASSESSMENT_TYPE_LABELS, type AssessmentListItem } from './api'
import { GRADES, useAssessments } from './hooks'
import { AssessmentFormSheet } from './sheets'

/**
 * عنوان البطاقة سطرين (توجيه مالك 2026-11-30): العناوين تُكتب في حقل
 * title الواحد باصطلاح «النوع/الشهر — عنوان الامتحان نفسه»
 * («امتحان نوفمبر — الشغل والطاقة»، وأحياناً بلا فاصل: «امتحان نوفمبر
 * الشامل»). الفصل عرضي فقط — البيانات والحقل لا يتغيران:
 *   ١) اسم شهر داخل العنوان ← الفصل بعده مباشرة.
 *   ٢) وإلا فاصل صريح « — » ← الفصل عنده («واجب — قوانين نيوتن»).
 *   ٣) وإلا العنوان كله سطر واحد كما هو.
 */
const MONTH_RE = new RegExp(MONTH_NAMES.join('|'))

function splitAssessmentTitle(title: string): { head: string; rest: string | null } {
  const clean = title.trim()
  const m = MONTH_RE.exec(clean)
  const cut = m ? m.index + m[0].length : clean.indexOf(' — ')
  if (cut <= 0) return { head: clean, rest: null }
  const rest = clean.slice(m ? cut : cut + 3).replace(/^[\s—–:-]+/, '')
  return rest ? { head: clean.slice(0, cut), rest } : { head: clean, rest: null }
}

function AssessmentCard({ item, index }: { item: AssessmentListItem; index: number }) {
  // تنظيم البطاقة (بند مالك 2026-12-01 — فوق توجيه 2026-11-30):
  // سطر أول: شهر الامتحان وقصاده النسبة (شارة المتوسط) — سطر تانٍ:
  // المادة (عنوان الامتحان نفسه) وقصادها الدرجة (النهائية) — والباقي
  // (النوع/المجموعة/التاريخ/الأسئلة + الدرجات المسجلة) تحت، زي تنظيم
  // كروت باقي الشاشات. العناوين ما بتتقصّش أبداً: بتلفّ كاملة في
  // سطرها (لا truncate ولا line-clamp).
  const title = splitAssessmentTitle(item.title)
  return (
    <Link to={`/assessments/${item.id}`} className="block no-underline text-text lg:h-full">
      <Card className="rise-in lg:h-full lg:mb-0" style={{ animationDelay: `${Math.min(index, 8) * 35}ms` }}>
        <div className="flex items-start justify-between gap-2">
          <div className="font-bold text-[15px]">{title.head}</div>
          {item.avg_pct != null && (
            <span className="shrink-0 text-[12px] font-bold bg-soft text-primary border border-primary/25 rounded-full px-2 py-0.5">
              {t('grades.cardAvg', { pct: item.avg_pct })}
            </span>
          )}
        </div>
        <div className="flex items-start justify-between gap-2 mt-0.5">
          {title.rest ? (
            <div className="font-bold text-[15px]">{title.rest}</div>
          ) : (
            <span />
          )}
          <span className="shrink-0 text-[13.5px] font-semibold text-muted whitespace-nowrap">
            {t('grades.cardMax', { max: item.max_score })}
          </span>
        </div>
        <div className="text-muted text-[13.5px] mt-1">
          {t('grades.cardMeta', {
            type: ASSESSMENT_TYPE_LABELS[item.type],
            group: item.group_name,
            date: formatDateLabel(item.assess_date),
          })}
          {item.questions_count > 0
            ? t('grades.cardQuestionsSuffix', { count: item.questions_count })
            : ''}
        </div>
        <div className="text-muted text-[13.5px] mt-1">
          {item.scored_count > 0
            ? t('grades.cardScored', { count: item.scored_count })
            : t('grades.cardNoScores')}
        </div>
      </Card>
    </Link>
  )
}

/**
 * الامتحانات والدرجات (المواصفات §3.10): زر «+ امتحان أو واجب»، رقائق
 * فلترة بالمجموعة (عند وجود أكثر من مجموعة)، وبطاقة لكل تقييم من جدول
 * assessments فعلياً بتنظيم بند المالك 2026-12-01: سطر أول الشهر
 * وقصاده متوسط النسب %، سطر تانٍ عنوان الامتحان وقصاده الدرجة
 * النهائية، وتحت النوع والمجموعة والتاريخ وعدد الأسئلة وعدد الدرجات
 * المسجلة من scores. الأحدث أولاً، والضغط
 * يفتح تفاصيل التقييم (إدخال الدرجات وبنك الأسئلة وورقة الامتحان).
 */
export function GradesPage() {
  const teacher = useCurrentTeacher()
  const qc = useQueryClient()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined

  const [groupFilter, setGroupFilter] = useState<string>('all')
  const [createOpen, setCreateOpen] = useState(false)

  const assessmentsQ = useAssessments(teacherId)
  const groupsQ = useGroups(teacherId)
  const assessments = useMemo(() => assessmentsQ.data ?? [], [assessmentsQ.data])
  const groups = useMemo(() => groupsQ.data ?? [], [groupsQ.data])

  const filtered = useMemo(
    () =>
      groupFilter === 'all'
        ? assessments
        : assessments.filter((a) => a.group_id === groupFilter),
    [assessments, groupFilter],
  )

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  const pending = assessmentsQ.isPending || groupsQ.isPending
  const error = assessmentsQ.error ?? groupsQ.error

  return (
    <PullToRefresh
      onRefresh={async () => {
        await invalidatePrefixes(qc, [GRADES, SG])
      }}
    >
    <div>
      {groups.length > 1 && (
        <ChipRow>
          <Chip active={groupFilter === 'all'} onClick={() => setGroupFilter('all')}>
            {t('grades.allGroups')}
          </Chip>
          {groups.map((g) => (
            <Chip
              key={g.id}
              active={groupFilter === g.id}
              onClick={() => setGroupFilter(g.id)}
            >
              {g.name}
              {g.archived_at != null && ` (${t('groups.badgeArchived')})`}
            </Chip>
          ))}
        </ChipRow>
      )}

      {pending ? (
        <LoadingState label={t('grades.loading')} />
      ) : error ? (
        <ErrorState
          message={displayErrorMessage(error, t('common.unknownError'))}
          onRetry={() => void invalidatePrefixes(qc, [GRADES, SG])}
        />
      ) : filtered.length === 0 ? (
        <Card className="rise-in">
          <EmptyState
            mascot
            mascotPose="writing"
            icon={NotebookPen}
            title={assessments.length === 0 ? t('grades.emptyNoneTitle') : t('grades.emptyFilteredTitle')}
            hint={
              assessments.length === 0
                ? t('grades.emptyNoneHint')
                : t('grades.emptyFilteredHint')
            }
            action={
              assessments.length === 0
                ? { label: t('grades.createAction'), onClick: () => setCreateOpen(true) }
                : undefined
            }
          />
        </Card>
      ) : (
        /* شبكة بطاقات عند الديسكتوب (3A-930): عمودان/ثلاثة */
        <div className="lg:grid lg:grid-cols-2 xl:grid-cols-3 lg:gap-3 lg:items-stretch">
          {filtered.map((a, i) => <AssessmentCard key={a.id} item={a} index={i} />)}
        </div>
      )}

      <Fab onClick={() => setCreateOpen(true)} ariaLabel={t('grades.fabAria')} label={t('grades.fabLabel')} />

      {createOpen && teacherId && (
        <AssessmentFormSheet
          teacherId={teacherId}
          groups={groups}
          // (QA-3) التقييم يتسجل على المجموعة المفتوحة في الفلتر، مش أول مجموعة
          defaultGroupId={groupFilter === 'all' ? undefined : groupFilter}
          onClose={() => setCreateOpen(false)}
        />
      )}
    </div>
    </PullToRefresh>
  )
}
