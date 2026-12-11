import { invalidatePrefixes } from '../../lib/invalidate'
import { displayErrorMessage } from '../../lib/supabaseErrors'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { useQueryClient } from '@tanstack/react-query'
import { t } from '../../i18n'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { Card } from '../../components/ui/Card'
import { Users } from 'lucide-react'
import { EmptyState } from '../../components/ui/EmptyState'
import { Fab } from '../../components/ui/Fab'
import { PermissionDeniedCard } from '../../components/ui/PermissionDeniedCard'
import { Chip, ChipRow } from '../../components/ui/form'
import { ErrorState, LoadingState, NoTeacherProfile, SignInRequired } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { useActivationGate } from '../../hooks/useActivationGate'
import { BILLING_LABELS, DAY_NAMES, formatMoney, formatTime12 } from '../../lib/format'
import { canReadOperational } from '../auth/api'
import { SG } from '../students/hooks'
import { displayAssistantName } from './assistantName'
import { groupSlotsOf } from './slots'
import { useActiveEnrollmentCounts, useGroups } from './hooks'
import { GroupFormSheet } from './GroupFormSheet'

/**
 * شاشة المجموعات (المواصفات §3.9): بطاقة لكل مجموعة (نظام الفوترة · السعر ·
 * الأيام · الميعاد والمدة) وشريط سعة عند وجود حد. الضغط يفتح تفاصيل المجموعة.
 */
type GroupFilter = 'active' | 'archived'

export function GroupsPage() {
  const qc = useQueryClient()
  const teacher = useCurrentTeacher()
  const [formOpen, setFormOpen] = useState(false)
  // بوابة التفعيل (0091): إنشاء مجموعة تنفيذ — حساب غير مفعّل يقف عند
  // رسالة التصميم ولا يُفتح النموذج (والخادم يرفض الكتابة أصلاً).
  const activation = useActivationGate()
  // عيب e2e ١١ ديسمبر: زر «إنشاء مجموعة» في حساب مستني الموافقة كان
  // بيضغط ومفيش أي حاجة تحصل — التوست العابر مش كفاية، خصوصاً إن البانر
  // فوق بيقول إن الحساب مش مفعّل. الرسالة بقت ثابتة جنب الزر نفسه.
  const activationBlocked = activation.known && !activation.activated
  const [activationNotice, setActivationNotice] = useState(false)
  const openCreateForm = () => {
    if (activation.guard()) {
      setFormOpen(true)
      return
    }
    setActivationNotice(true)
  }
  const [filter, setFilter] = useState<GroupFilter>('active')

  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const groupsQ = useGroups(teacherId)
  // (MR-D32): العدّاد نشطون فقط — طالب مؤرشف لا يشغل كرسياً
  const countsQ = useActiveEnrollmentCounts(teacherId)

  const counts = countsQ.data ?? new Map<string, number>()

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />
  if (groupsQ.isPending || countsQ.isPending) return <LoadingState label={t('groups.listLoading')} />
  const error = groupsQ.error ?? countsQ.error
  if (error)
    return (
      <ErrorState
        message={displayErrorMessage(error, t('common.unknownError'))}
        onRetry={() => void invalidatePrefixes(qc, [SG])}
      />
    )

  const allGroups = groupsQ.data ?? []
  // عيب صلاحيات المساعد (رد سند 93 — 0079): مساعد بلا أي صلاحية تشغيلية
  // لا يقرأ المجموعات أصلاً (RLS) — بطاقة صلاحية صريحة (نمط المالية)
  // بدل حالة الفراغ المضللة. وزر الإنشاء مقيد بمفتاح إدارة المجموعات.
  const permissions = teacher.permissions
  if (teacher.role === 'assistant' && !canReadOperational(permissions)) {
    return (
      <PermissionDeniedCard
        title={t('groups.noPermissionTitle')}
        body={t('groups.noPermissionBody')}
      />
    )
  }
  const canManageGroups = permissions.can_manage_groups
  // القائمة الافتراضية تعرض النشطة فقط؛ المؤرشفة في فلترها الخاص (خطوة 10)
  const groups = allGroups.filter((g) =>
    filter === 'archived' ? g.archived_at != null : g.archived_at == null,
  )
  const hasArchived = allGroups.some((g) => g.archived_at != null)

  return (
    <PullToRefresh onRefresh={() => invalidatePrefixes(qc, [SG])}>
    <div>
      {(activationBlocked || activationNotice) && (
        <p
          role="alert"
          className="rounded-xl border border-line bg-soft px-3 py-2 text-[13px] text-muted mt-0 mb-3"
        >
          {t('common.accountNotActivated')} — {t('groups.activationBlockedCreate')}
        </p>
      )}
      {allGroups.length > 0 && (
        <ChipRow>
          <Chip active={filter === 'active'} onClick={() => setFilter('active')}>
            {t('groups.filterActive')}
          </Chip>
          <Chip active={filter === 'archived'} onClick={() => setFilter('archived')}>
            {t('groups.filterArchived')}
          </Chip>
        </ChipRow>
      )}
      {allGroups.length === 0 ? (
        <EmptyState
          mascot
          icon={Users}
          title={t('groups.listEmptyTitle')}
          hint={t('groups.listEmptyHint')}
          action={
            canManageGroups
              ? { label: t('groups.listEmptyAction'), onClick: openCreateForm }
              : undefined
          }
        />
      ) : groups.length === 0 ? (
        <EmptyState
          mascot
          icon={Users}
          title={filter === 'archived' ? t('groups.listEmptyArchivedTitle') : t('groups.listEmptyActiveTitle')}
          hint={
            filter === 'archived'
              ? t('groups.listEmptyArchivedHint')
              : hasArchived
                ? t('groups.listEmptyActiveHint')
                : undefined
          }
        />
      ) : (
        /* شبكة بطاقات عند الديسكتوب (3A-930): عمودان عند lg وثلاثة
           عند xl؛ على الموبايل تبقى البطاقات مكدّسة كما هي */
        <div className="lg:grid lg:grid-cols-2 xl:grid-cols-3 lg:gap-3 lg:items-stretch">
        {groups.map((g, i) => {
          const cnt = counts.get(g.id) ?? 0
          const pct = g.capacity ? Math.min(100, Math.round((cnt / g.capacity) * 100)) : null
          return (
            <Link key={g.id} to={`/groups/${g.id}`} className="block no-underline text-text lg:h-full">
              {/* حشوة الكارت مناصفة (3A-949 بند 8): p-2 بدل p-4
                  الافتراضية لمكوّن Card — كروت المجموعات ضمن كروت
                  الطلاب/الفواتير التي طلب المالك تقليل حشوتها للنص */}
              <Card
                className={`rise-in p-2 lg:h-full lg:mb-0 ${g.archived_at != null ? 'opacity-70' : ''}`}
                style={{ animationDelay: `${Math.min(i, 8) * 35}ms` }}
              >
                {/* (قاعدة المالك الثابتة 2026-12-03 — تصحيح 06:07: اسم
                    المساعد في سطر مستقل تحت اسم المجموعة مباشرة، لا
                    قصاده ولا جنبه أبداً): الشارة كبسولة في سطرها الخاص
                    أسفل سطر الاسم داخل عمود الاسم نفسه. القاعدة دي
                    بتحل محل موضع MR-D41 (الشارة جنب الاسم في سطر الاسم
                    نفسه) — مع بقاء ضمانَي تصحيح 2026-11-30 كاملين: لا
                    قصّ بنقاط لأي نص في الكارت؛ الاسم يلتف عند طوله
                    (break-words) والشارة تلتف داخل كبسولتها عند طولها
                    (break-words — لا truncate ولا سقف صامت)، فالاسمان
                    كاملان دائماً. شارة «مؤرشفة» وحدها تبقى في سطر الاسم. */}
                <div className="flex items-start gap-x-3">
                  <span className="shrink-0 w-10 h-10 rounded-full bg-soft text-primary flex items-center justify-center">
                    <Users size={20} />
                  </span>
                  <div className="flex-1 min-w-0">
                    <div className="flex items-center gap-x-3">
                      <span className="font-bold text-[16px] flex-1 min-w-0 break-words">{g.name}</span>
                      {g.archived_at != null && (
                        <span className="shrink-0 text-[12px] font-bold bg-warn/15 text-warn-text border border-warn/40 rounded-full px-2 py-0.5 whitespace-nowrap">
                          {t('groups.badgeArchived')}
                        </span>
                      )}
                    </div>
                    {displayAssistantName(g.assistant_name ?? '') ? (
                      <div className="mt-1">
                        <span className="inline-block max-w-full break-words text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                          {t('groups.detailAssistant', { name: displayAssistantName(g.assistant_name ?? '') })}
                        </span>
                      </div>
                    ) : null}
                  </div>
                </div>
                {/* البيانات الوصفية سطراً سطراً (قاعدة المالك نفسها):
                    سطر الوصف (نظام الفوترة · السعر · الميعاد والمدة ·
                    القاعة) في سطر واحد، والأيام في سطر لوحدها — كانت
                    كلها مدموجة في سطر واحد مع الأيام. */}
                <div className="text-muted text-[13.5px] mt-1">
                  {BILLING_LABELS[g.billing_type]} · {formatMoney(g.price)} ·{' '}
                  {groupSlotsOf(g)
                    .map(
                      (s) =>
                        `${DAY_NAMES[s.day]} ${formatTime12(s.start_time)} ${t('groups.listDuration', { minutes: s.duration_minutes })}`,
                    )
                    .join(' · ')}
                  {g.room ? (
                    <>
                      {' · '}
                      <span className="whitespace-nowrap">{g.room}</span>
                    </>
                  ) : (
                    ''
                  )}
                </div>
                {g.capacity != null && pct != null ? (
                  <div className="mt-2">
                    <div className="flex justify-between text-[13.5px] text-muted mb-1">
                      <span>
                        {t('groups.listCapacityCount', { count: cnt, capacity: g.capacity })}
                      </span>
                      <span>{pct}%</span>
                    </div>
                    <div className="h-2 rounded-full bg-soft overflow-hidden">
                      <div
                        className={`h-full rounded-full ${pct >= 100 ? 'bg-bad' : 'bg-primary'}`}
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                ) : (
                  <div className="text-muted text-[13.5px] mt-1">{t('groups.listEnrolledCount', { count: cnt })}</div>
                )}
              </Card>
            </Link>
          )
        })}
        </div>
      )}

      {canManageGroups && (
        <Fab onClick={openCreateForm} ariaLabel={t('groups.fabAria')} label={t('groups.formCreateTitle')} />
      )}

      {formOpen && (
        <GroupFormSheet
          onClose={() => setFormOpen(false)}
          teacherId={teacher.teacherId}
          groups={groups}
          initial={null}
        />
      )}
    </div>
    </PullToRefresh>
  )
}
