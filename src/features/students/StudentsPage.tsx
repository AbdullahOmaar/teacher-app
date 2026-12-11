import { invalidatePrefixes } from '../../lib/invalidate'
import { useMemo, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { t } from '../../i18n'
import { Link, useSearchParams } from 'react-router-dom'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { Card } from '../../components/ui/Card'
import { Check, Upload, UserPlus, Users, X } from 'lucide-react'
import { EmptyState } from '../../components/ui/EmptyState'
import { Fab } from '../../components/ui/Fab'
import { PermissionDeniedCard } from '../../components/ui/PermissionDeniedCard'
import {
  PageToolBar,
  StickyGroupHeader,
  GROUP_HEADER_TOP_WITH_SEARCH,
} from '../../components/ui/PageToolBar'
import { Sheet } from '../../components/ui/Sheet'
import { Chip } from '../../components/ui/form'
import { ErrorState, ListLoadingState, LoadingState, NoTeacherProfile, SignInRequired } from '../../components/ui/states'
import { Avatar } from '../../components/ui/Avatar'
import { ListRow } from '../../components/ui/ListRow'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { useActivationGate } from '../../hooks/useActivationGate'
import { formatMoney } from '../../lib/format'
import { canReadOperational } from '../auth/api'
import { useGroups } from '../groups/hooks'
import { useUsageSummary } from '../platform-admin/hooks'
import { UsageBarrier } from '../platform-admin/UsageBarrier'
import { SG, useEnrollments, useStudentBalances, useStudents } from './hooks'
import { studentDetailsLine } from './studentDetails'
import { StudentDetailPage } from './StudentDetailPage'
import { StudentsDesktopTable, type StudentTableRow } from './StudentsDesktopTable'
import { StudentFormSheet } from './StudentFormSheet'
import { StudentImportSheet } from './import/StudentImportSheet'

type StatusFilter = 'all' | 'late' | 'ok' | 'paused'

/**
 * شارة حالة الدفع في سطر/صف الطالب — مكوّن واحد لقائمة الموبايل
 * وجدول الديسكتوب (3A-930) حتى لا تنفصل صياغة الحالة بين السطحين.
 * (وجود صف في خريطة الأرصدة = للطالب فواتير أصلاً — غيابه حالة
 * محايدة «لا فواتير بعد» لا «مسدد»، L1)
 */
function BalanceBadge({ balance, hasInvoices }: { balance: number; hasInvoices: boolean }) {
  if (balance > 0)
    return (
      <span className="shrink-0 type-badge bg-warn-soft text-warn-text border border-warn/40 rounded-full px-2 py-0.5">
        {t('common.remaining', { amount: formatMoney(balance) })}
      </span>
    )
  if (hasInvoices)
    return (
      <span className="shrink-0 type-badge bg-ok-soft text-ok-text border border-ok/30 rounded-full px-2 py-0.5">
        {t('common.paid')}
      </span>
    )
  return (
    <span className="shrink-0 type-badge bg-soft text-muted border border-border rounded-full px-2 py-0.5">
      {t('students.badgeNoInvoices')}
    </span>
  )
}

const STATUS_CHIPS: { key: StatusFilter; label: string }[] = [
  { key: 'all', label: t('students.statusAll') },
  { key: 'late', label: t('students.statusLate') },
  { key: 'ok', label: t('common.paid') },
  { key: 'paused', label: t('students.statusPaused') },
]

/**
 * شاشة الطلاب (المواصفات §3.3): بحث فوري (الاسم/الكود/الموبايل/المدرسة/الصف)،
 * رقائق حالة، ورقائق مجموعة (تظهر عند وجود أكثر من مجموعة).
 * فلتر «موقوف» هو الوحيد الذي يُظهر الموقوفين.
 */
export function StudentsPage() {
  const qc = useQueryClient()
  const teacher = useCurrentTeacher()
  const [searchParams, setSearchParams] = useSearchParams()
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<StatusFilter>('all')
  const [formOpen, setFormOpen] = useState(false)
  // حاجز الترقية الناعم (0062 — الخطوة 5): عند بلوغ حد الطلاب زر
  // الإضافة يعرض الحاجز بدل النموذج؛ والملخص غائب قبل تطبيق 0062
  // فيبقى زر الإضافة كما كان (الحفظ نفسه يحرسه التريجر بعد التطبيق).
  const [barrierOpen, setBarrierOpen] = useState(false)
  // Sheet «تصفية» النمط الموحّد (W3): فلتر المجموعة المتقدم كان صف رقائق
  // ثانياً مكدّساً فوق المحتوى — انتقل هنا، والمفعّل منه يظهر رقاقة إزالة
  const [filterOpen, setFilterOpen] = useState(false)
  // استيراد الملفات: يُفتح من الرابط العميق (?import=1) — صف «المزيد»
  // أو رابط شاشة التصدير (و-8: لا زر أعلى القائمة بعد الآن)
  const [importOpen, setImportOpen] = useState(() => searchParams.get('import') === '1')
  // اختيار List-Detail عند ≥1024px — تحت هذا العرض يبقى التنقل لصفحة التفاصيل
  const [selectedId, setSelectedId] = useState<string | null>(null)

  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const studentsQ = useStudents(teacherId)
  const usageQ = useUsageSummary(teacherId, teacher.status === 'ready')
  const studentsAtLimit = usageQ.data?.students.atLimit === true
  // بوابة التفعيل (0091): حساب غير مفعّل يتصفّح فقط — زر الإضافة يقف
  // عند رسالة التصميم ولا يفتح النموذج (والخادم يرفض الكتابة أصلاً).
  const activation = useActivationGate()
  const handleAddStudent = () => {
    if (!activation.guard()) return
    if (studentsAtLimit) setBarrierOpen(true)
    else setFormOpen(true)
  }
  const enrollmentsQ = useEnrollments(teacherId)
  const groupsQ = useGroups(teacherId)
  const balancesQ = useStudentBalances(teacherId)

  const groupFilter = searchParams.get('group') ?? ''

  const filtered = useMemo(() => {
    const students = studentsQ.data ?? []
    const enrollments = enrollmentsQ.data ?? []
    const balances = balancesQ.data
    // (MR-D125) مسافتين جوّه الاستعلام كانت بترجع صفر نتائج: الحقل
    // بياخد النص حرفياً والحقل المقارن بيطوي المسافات المتتالية — فنطوي
    // الطرفين بنفس القاعدة (trim + دمج المسافات الداخلية لمسافة واحدة).
    const q = search.trim().toLowerCase().replace(/\s+/g, ' ')

    const groupIdsByStudent = new Map<string, string[]>()
    for (const e of enrollments) {
      const arr = groupIdsByStudent.get(e.student_id) ?? []
      arr.push(e.group_id)
      groupIdsByStudent.set(e.student_id, arr)
    }

    return students.filter((s) => {
      // فلتر الحالة — الموقوفون لا يظهرون إلا في فلترهم
      if (status === 'paused') {
        if (!s.paused) return false
      } else if (s.paused) {
        return false
      }
      if (status === 'late' && !((balances?.get(s.id) ?? 0) > 0)) return false
      // «مسدد» تعني فواتير موجودة ومُسوّاة: طالب بلا أي فاتورة (لا صف له
      // في student_balances) حالته محايدة «{t('students.badgeNoInvoices')}» لا «مسدد» (L1)
      if (
        status === 'ok' &&
        balances &&
        !(balances.has(s.id) && (balances.get(s.id) ?? 0) <= 0)
      )
        return false
      // فلتر المجموعة
      if (groupFilter && !(groupIdsByStudent.get(s.id) ?? []).includes(groupFilter)) return false
      // البحث
      if (q) {
        const hay = [s.name, s.public_code, s.phone ?? '', s.guardian_phone ?? '', s.school ?? '', s.grade ?? '']
          .join(' ')
          .toLowerCase()
          .replace(/\s+/g, ' ')
        if (!hay.includes(q)) return false
      }
      return true
    })
  }, [studentsQ.data, enrollmentsQ.data, balancesQ.data, search, status, groupFilter])

  const groupNameById = useMemo(
    () => new Map((groupsQ.data ?? []).map((g) => [g.id, g.name])),
    [groupsQ.data],
  )
  const groupNamesByStudent = useMemo(() => {
    const map = new Map<string, string[]>()
    for (const e of enrollmentsQ.data ?? []) {
      const arr = map.get(e.student_id) ?? []
      const name = groupNameById.get(e.group_id)
      if (name) arr.push(name)
      map.set(e.student_id, arr)
    }
    return map
  }, [enrollmentsQ.data, groupNameById])

  // تجميع العرض بمجموعة الطالب الأولى (W3 — R-11: عناوين مجموعات لاصقة
  // في قوائم السجلات): يعمل فقط بلا فلتر مجموعة صريح وعند تعدد المجموعات،
  // وإلا قائمة واحدة كما كانت. ترتيب الأقسام = أول ظهور في القائمة
  // المفلترة، و«بلا مجموعة» أخيراً دائماً.
  const sections = useMemo(() => {
    const multi = (groupsQ.data?.length ?? 0) > 1
    if (!multi || groupFilter) {
      return [{ title: null as string | null, items: filtered }]
    }
    const order: string[] = []
    const byTitle = new Map<string, typeof filtered>()
    for (const s of filtered) {
      const title = (groupNamesByStudent.get(s.id) ?? [])[0] ?? t('students.noGroup')
      if (!byTitle.has(title)) {
        byTitle.set(title, [])
        order.push(title)
      }
      byTitle.get(title)!.push(s)
    }
    const noGroupIdx = order.indexOf(t('students.noGroup'))
    if (noGroupIdx >= 0) {
      order.splice(noGroupIdx, 1)
      order.push(t('students.noGroup'))
    }
    return order.map((title) => ({ title: title as string | null, items: byTitle.get(title)! }))
  }, [filtered, groupsQ.data, groupFilter, groupNamesByStudent])

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  const isAssistant = teacher.role === 'assistant'
  const permissions = teacher.permissions
  // عيب صلاحيات المساعد (رد سند 93 — 0079): مساعد بلا أي صلاحية تشغيلية
  // لا يقرأ الطلاب أصلاً (RLS)، فتُعرض بطاقة صلاحية صريحة (نمط المالية)
  // بدل حالة الفراغ المضللة التي تدفعه لإضافة طلاب مكررين.
  if (isAssistant && !canReadOperational(permissions)) {
    return (
      <PermissionDeniedCard
        title={t('students.noPermissionTitle')}
        body={t('students.noPermissionBody')}
      />
    )
  }
  // زر الإنشاء (العائم + حالة الفراغ) مقيد بمفتاح إدارة الطلاب نفسه:
  // كان ظاهراً لكل مساعد بلا أي فحص — الكتابة مرفوضة خادمياً أصلاً (RLS)
  // لكن الزر كان يوصل لمسار مسدود. المالك يملك المفتاح ضمناً.
  const canManageStudents = permissions.can_manage_students
  const loading = studentsQ.isPending || enrollmentsQ.isPending || groupsQ.isPending
  const error = studentsQ.error ?? enrollmentsQ.error ?? groupsQ.error

  const paneStudentId =
    selectedId && filtered.some((s) => s.id === selectedId)
      ? selectedId
      : (filtered[0]?.id ?? null)

  // تفعيل طالب واحد — قرار واحد لسطحَي العرض (قائمة الموبايل وجدول
  // الديسكتوب 3A-930): عند ≥1024px الاختيار يعرض التفاصيل في
  // اللوحة الجانبية بلا تنقّل؛ تحت هذا العرض يبقى الرابط تنقّلاً
  // عادياً لصفحة التفاصيل
  const activateStudent = (e: { preventDefault: () => void }, id: string) => {
    if (window.matchMedia('(min-width: 1024px)').matches) {
      e.preventDefault()
      setSelectedId(id)
    }
  }

  return (
    <PullToRefresh onRefresh={() => invalidatePrefixes(qc, [SG])}>
    <div className="lg:grid lg:grid-cols-[minmax(0,1fr)_400px] lg:gap-5 lg:items-start">
      <div className="min-w-0">
      {/* شريط الأدوات الموحّد (W3 — R-10): بحث + رقائق حالة + تصفية
          المجموعة من Sheet، وفلتر المجموعة المفعّل رقاقة قابلة للإزالة */}
      <PageToolBar
        bleed={false}
        search={{
          value: search,
          onChange: setSearch,
          placeholder: t('students.searchPlaceholder'),
        }}
        chips={
          <>
            {groupFilter && (
              <Chip
                active
                onClick={() => setSearchParams({}, { replace: true })}
              >
                {groupNameById.get(groupFilter) ?? t('groups.groupFallback')} <X size={14} />
              </Chip>
            )}
            {STATUS_CHIPS.map((c) => (
              <Chip key={c.key} active={status === c.key} onClick={() => setStatus(c.key)}>
                {c.label}
              </Chip>
            ))}
          </>
        }
        onFilter={(groupsQ.data?.length ?? 0) > 1 ? () => setFilterOpen(true) : undefined}
        activeFilterCount={groupFilter ? 1 : 0}
        resultCount={loading ? undefined : filtered.length}
        actions={
          // مدخل الاستيراد (OS-2020): كان مدفون في «المزيد» (٣ لمسات)،
          // فبقى ظاهر على الموبايل كأيقونة في صف البحث — بلا ارتفاع زائد
          // (نفس قرار و-8 اللي شال الزرار الكبير من فوق القائمة).
          canManageStudents ? (
            <button
              type="button"
              onClick={() => setImportOpen(true)}
              aria-label={t('students.importAction')}
              title={t('students.importAction')}
              className="shrink-0 inline-flex items-center justify-center min-h-[48px] w-[48px] rounded-full border border-border-interactive bg-card text-text cursor-pointer hover:bg-soft"
            >
              <Upload size={19} />
            </button>
          ) : undefined
        }
      />

      {/* زر الاستيراد كان هنا أعلى القائمة (يدفعها 64px كل زيارة) —
          انتقل لصف في قائمة «المزيد» برابط عميق /students?import=1 (و-8)،
          ونفس الرابط من شاشة التصدير ما زال يعمل */}
      {loading ? (
        <ListLoadingState label={t('students.loading')} />
      ) : error ? (
        <ErrorState
          message={error instanceof Error ? error.message : t('common.unknownError')}
          onRetry={() => {
            // PAT-1 (3A-377): إعادة محاولة موجّهة للاستعلامات الفاشلة نفسها — إبطال 'sg' كان سيعيد جلب الأرصدة السليمة أيضاً.
            void studentsQ.refetch()
            void enrollmentsQ.refetch()
            void groupsQ.refetch()
          }}
        />
      ) : filtered.length === 0 ? (
        <EmptyState
          mascot
          icon={Users}
          title={(studentsQ.data?.length ?? 0) === 0 ? t('students.emptyNoneTitle') : t('students.emptyNoMatchTitle')}
          hint={
            (studentsQ.data?.length ?? 0) === 0
              ? t('students.emptyNoneHint')
              : t('students.emptyNoMatchHint')
          }
          action={
            (studentsQ.data?.length ?? 0) === 0 && canManageStudents
              ? { label: t('students.addStudent'), onClick: handleAddStudent, icon: UserPlus }
              : undefined
          }
        />
      ) : (
        <>
        {sections.map((section, si) => (
          <div key={section.title ?? '__all'}>
            {section.title && (
              <StickyGroupHeader bleed={false} top={GROUP_HEADER_TOP_WITH_SEARCH}>
                {t('students.sectionHeader', { title: section.title, count: section.items.length })}
              </StickyGroupHeader>
            )}
            <Card
              className="rise-in p-0 overflow-hidden md:hidden"
              style={{ animationDelay: `${Math.min(si, 8) * 35}ms` }}
            >
              {section.items.map((s, i) => {
            const balance = balancesQ.data?.get(s.id) ?? 0
            // وجود صف في خريطة الأرصدة = للطالب فواتير أصلاً (الـ view
            // يجمع invoice_balances فقط) — غيابه حالة محايدة (L1)
            const hasInvoices = balancesQ.data?.has(s.id) ?? false
            const names = groupNamesByStudent.get(s.id) ?? []
            const details = studentDetailsLine(s.grade, names, t('students.nameSeparator'))
            const selected = paneStudentId === s.id
            return (
              <Link
                key={s.id}
                to={`/students/${s.id}`}
                className="block no-underline text-text"
                onClick={(e) => activateStudent(e, s.id)}
              >
                {/* كارت الطالب ببنية كارت الفاتورة نفسها (3A-949
                    بند 8 — قرار المالك): ListRow نفسه الذي يبني
                    InvoiceCard — الأفاتار عمود مستقل، وجنبه في عمود
                    النص سطر الاسم وشارة الحالة في طرفه المقابل
                    (قاعدة المراجعة الحية 2026-11-28 محفوظة: الشارة
                    داخل سطر الاسم لا في عمود ذيلي)، وتحت الاسم سطر
                    التفاصيل (الصف والمجموعة — المادة والأيام داخل
                    أسماء المجموعات نفسها)، وبالنمط المضغوط dense:
                    الحشوة مناصفة. كان الصف مبنياً يدوياً بمقاسات
                    ListRow لكن بسطر تفاصيل كامل العرض يمتد تحت
                    الأفاتار أيضاً — فصار الآن تحت الاسم فقط كما
                    في كارت الفاتورة حرفياً. */}
                <ListRow
                  first={i === 0}
                  dense
                  className={`${s.paused ? 'opacity-60' : ''} ${selected ? 'md:bg-soft' : ''}`}
                  leading={<Avatar name={s.name} />}
                  title={
                    <span className="flex items-center gap-2">
                      <span className="flex-1 min-w-0 break-words">
                        {s.name}
                        {s.paused && (
                          /* (3A-651): نفس تشريح شارة «خصم» — inline-flex
                             بدل span inline حتى لا تنكسر الكبسولة داخل سطر
                             الاسم */
                          <span className="ms-2 inline-flex items-center whitespace-nowrap leading-none type-badge bg-warn-soft text-warn-text border border-warn/40 rounded-full px-2 py-1 align-middle">
                            {t('students.badgePaused')}
                          </span>
                        )}
                      </span>
                      {!isAssistant && balancesQ.data ? (
                        <BalanceBadge balance={balance} hasInvoices={hasInvoices} />
                      ) : null}
                    </span>
                  }
                  secondary={details !== '' ? details : undefined}
                />
              </Link>
                )
              })}
            </Card>
            {/* جدول بيانات الديسكتوب (3A-930): نفس طلاب القسم بنفس
                الاشتقاقات (رصيد/مجموعات/اختيار) — سطح عرض ثانٍ عند
                ≥1024px فقط، والقائمة أعلاه سطح الموبايل الوحيد */}
            <Card
              className="rise-in p-0 overflow-hidden hidden md:block"
              style={{ animationDelay: `${Math.min(si, 8) * 35}ms` }}
            >
              <StudentsDesktopTable
                rows={section.items.map((s): StudentTableRow => {
                  const balance = balancesQ.data?.get(s.id) ?? 0
                  const hasInvoices = balancesQ.data?.has(s.id) ?? false
                  return {
                    id: s.id,
                    name: s.name,
                    paused: s.paused,
                    grade: s.grade,
                    groupNames: groupNamesByStudent.get(s.id) ?? [],
                    phone: s.phone ?? null,
                    selected: paneStudentId === s.id,
                    balanceBadge:
                      !isAssistant && balancesQ.data ? (
                        <BalanceBadge balance={balance} hasInvoices={hasInvoices} />
                      ) : null,
                  }
                })}
                showBalance={!isAssistant}
                onActivate={activateStudent}
              />
            </Card>
          </div>
        ))}
        {/* حشوة تمرير سفلية: آخر صف يمرّ بالكامل فوق الـ FAB العائم
            فلا يحجب الزر الصف الأخير ولا شاراته */}
        <div aria-hidden="true" className="h-[76px]" />
        </>
      )}
      </div>

      {/* لوحة التفاصيل — List-Detail عند ≥1024px فقط */}
      <div className="hidden lg:block min-w-0 sticky top-[76px]">
        {paneStudentId ? (
          <StudentDetailPage key={paneStudentId} studentId={paneStudentId} />
        ) : (
          <Card className="rise-in" style={{ animationDelay: '50ms' }}>
            <EmptyState
              icon={Users}
              title={t('students.selectTitle')}
              hint={t('students.selectHint')}
            />
          </Card>
        )}
      </div>

      {canManageStudents && (
        <Fab onClick={handleAddStudent} ariaLabel={t('students.fabAddAria')} label={t('students.fabNew')} />
      )}

      <UsageBarrier
        open={barrierOpen}
        onClose={() => setBarrierOpen(false)}
        limitKey="max_students"
        limit={usageQ.data?.students.limit ?? null}
        used={usageQ.data?.students.used ?? 0}
      />

      {importOpen && (
        <StudentImportSheet
          onClose={() => {
            setImportOpen(false)
            if (searchParams.get('import')) {
              const next = new URLSearchParams(searchParams)
              next.delete('import')
              setSearchParams(next, { replace: true })
            }
          }}
          teacherId={teacher.teacherId}
          groups={groupsQ.data ?? []}
          students={studentsQ.data ?? []}
        />
      )}

      {formOpen && (
        <StudentFormSheet
          onClose={() => setFormOpen(false)}
          teacherId={teacher.teacherId}
          groups={groupsQ.data ?? []}
          initial={null}
          initialEnrollments={[]}
        />
      )}

      {/* Sheet «تصفية» النمط الموحّد (W3): اختيار المجموعة — الفلاتر
          المتقدمة لا تكدَّس فوق المحتوى بعد اليوم */}
      <Sheet open={filterOpen} onClose={() => setFilterOpen(false)} title={t('students.filterByGroup')}>
        <div className="flex flex-col gap-2 pb-2">
          <button
            type="button"
            onClick={() => {
              setSearchParams({}, { replace: true })
              setFilterOpen(false)
            }}
            className={`flex items-center justify-between min-h-[52px] px-3 rounded-xl border text-[15px] font-semibold cursor-pointer ${
              !groupFilter ? 'bg-soft border-primary/40 text-primary' : 'bg-card border-border text-text'
            }`}
          >
            {t('students.allGroups')}
            {!groupFilter && <Check size={19} />}
          </button>
          {(groupsQ.data ?? []).map((g) => (
            <button
              key={g.id}
              type="button"
              onClick={() => {
                setSearchParams({ group: g.id }, { replace: true })
                setFilterOpen(false)
              }}
              className={`flex items-center justify-between min-h-[52px] px-3 rounded-xl border text-[15px] font-semibold cursor-pointer ${
                groupFilter === g.id
                  ? 'bg-soft border-primary/40 text-primary'
                  : 'bg-card border-border text-text'
              }`}
            >
              {g.name}
              {groupFilter === g.id && <Check size={19} />}
            </button>
          ))}
        </div>
      </Sheet>
    </div>
    </PullToRefresh>
  )
}
