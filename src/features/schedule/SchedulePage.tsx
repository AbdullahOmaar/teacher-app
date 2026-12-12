import { invalidatePrefixes } from '../../lib/invalidate'
import { Fragment, useEffect, useMemo, useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { t } from '../../i18n'
import { Card } from '../../components/ui/Card'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { useToast } from '../../components/ui/toast'
import { Button } from '../../components/ui/Button'
import { CalendarDays, CalendarOff, ChevronLeft, ChevronRight, Plus, RefreshCw } from 'lucide-react'
import { EmptyState } from '../../components/ui/EmptyState'
import { Fab } from '../../components/ui/Fab'
import { ErrorState, LoadingState, NoTeacherProfile, SignInRequired, Skeleton } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { DAY_NAMES, formatTime12 } from '../../lib/format'
import { useGroups } from '../groups/hooks'
import { SG } from '../students/hooks'
import { addDaysStr } from '../home/api'
import {
  MONTH_NAMES,
  formatDateLabel,
  formatDayMonth,
  generationWindowMonths,
  monthEndStr,
  monthStartStr,
  monthsCovering,
  parseDate,
  resetGenerationCache,
  todayStr,
  weekDates,
  weekStartStr,
  addMonthsStr,
  type SessionWithGroup,
} from './api'
import {
  SCHED,
  useDeleteHoliday,
  useGeneration,
  useHolidays,
  useScheduleSessions,
  useSetSessionStatus,
} from './hooks'
import { ExtraSessionSheet, HolidaySheet, KindBadge, SessionDetailSheet } from './sheets'

type ViewMode = 'day' | 'week' | 'month'

/**
 * الجدول والتقويم (المواصفات §3.8 + خطوة الجدول):
 * مبدّل ثلاثي (يومي/أسبوعي/شهري — الافتراضي أسبوعي)، عرض يومي (قرار مدير
 * #300 — تصميم بند ④ المعتمد: تنقّل باليوم + شريط أيام الأسبوع + كروت
 * أغنى بمدى زمني كامل وفاصل «الآن») وعرض أسبوعي وتقويم شهري بالحصص
 * الحقيقية من جدول sessions بعد توليدها من جداول المجموعات عبر دالة
 * المخطط، تمييز بصري للملغاة/الإضافية/المنقولة وأيام الإجازات، تنقّل بين
 * الأيام والأسابيع والشهور، والنقر على حصة يفتح تفاصيلها وإجراءاتها
 * (نقل/إلغاء/حضور)، وقسم لإدارة الإجازات (إضافة نطاق/يوم — حذف يعيد
 * حصص اليوم). بلا أي استعلامات جديدة للعرض اليومي: نفس حصص المدى.
 */
export function SchedulePage() {
  const teacher = useCurrentTeacher()
  const qc = useQueryClient()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined

  const today = todayStr()
  const [view, setView] = useState<ViewMode>('week')
  const [dayAnchor, setDayAnchor] = useState(today)
  const [weekAnchor, setWeekAnchor] = useState(today)
  const [monthCursor, setMonthCursor] = useState(() => monthStartStr(today))
  const [selectedDay, setSelectedDay] = useState(today)
  const [selectedSession, setSelectedSession] = useState<SessionWithGroup | null>(null)
  const [extraOpen, setExtraOpen] = useState(false)
  const [holidayOpen, setHolidayOpen] = useState(false)
  const toast = useToast()

  const groupsQ = useGroups(teacherId)
  const groups = useMemo(() => groupsQ.data ?? [], [groupsQ.data])
  const holidaysQ = useHolidays(teacherId)

  // مدى العرض الحالي
  const weekStart = weekStartStr(weekAnchor)
  const monthGridStart = weekStartStr(monthCursor)
  const monthGridEnd = addDaysStr(weekStartStr(monthEndStr(monthCursor)), 6)
  const range = useMemo(
    () =>
      view === 'week'
        ? { from: weekStart, to: addDaysStr(weekStart, 6) }
        : view === 'day'
          ? { from: dayAnchor, to: dayAnchor }
          : { from: monthGridStart, to: monthGridEnd },
    [view, weekStart, monthGridStart, monthGridEnd, dayAnchor],
  )

  // شهور التوليد: النافذة الافتراضية (ماضٍ/حالي/قادم) + شهور مدى العرض —
  // فالتنقّل لأي أسبوع/شهر يولّد حصصه عند الحاجة
  const neededMonths = useMemo(() => {
    const set = new Set<string>([
      ...generationWindowMonths(today),
      ...monthsCovering(range.from, range.to),
    ])
    return [...set].sort()
  }, [today, range])

  const genQ = useGeneration(teacherId, groupsQ.data, neededMonths)
  // D132 (أداء): قراءة الحصص تبدأ **بالتوازي** مع التوليد بدل انتظاره.
  // كان التسلسل مجموعات ← RPC التوليد ← قراءة الحصص، فكل زمن يُضاف للذي
  // قبله (‏٤ جولات شبكة متتالية). الآن القراءة تنطلق مع الـRPC مباشرة،
  // وبعد نجاح التوليد نعيد القراءة مرة واحدة فقط لالتقاط حصص الشهور
  // المولودة للتو — فتصبح الكلفة max(توليد، قراءة) بدل مجموعهما، وبقاء
  // الشاشة على التحميل حتى ينتهي التوليد يمنع ظهور قائمة ناقصة.
  const sessionsQ = useScheduleSessions(teacherId, range.from, range.to, Boolean(teacherId))
  const sessions = useMemo(() => sessionsQ.data ?? [], [sessionsQ.data])
  const genDoneAt = genQ.dataUpdatedAt
  const lastResyncGenAt = useRef(0)
  useEffect(() => {
    if (!genQ.isSuccess || genDoneAt === 0) return
    if (lastResyncGenAt.current === genDoneAt) return
    lastResyncGenAt.current = genDoneAt
    void sessionsQ.refetch()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [genDoneAt, genQ.isSuccess])

  const holidayByDate = useMemo(() => {
    const map = new Map<string, { id: string; name: string | null }>()
    for (const h of holidaysQ.data ?? []) map.set(h.holiday_date, { id: h.id, name: h.name })
    return map
  }, [holidaysQ.data])

  const sessionsByDate = useMemo(() => {
    const map = new Map<string, SessionWithGroup[]>()
    for (const s of sessions) {
      const arr = map.get(s.session_date) ?? []
      arr.push(s)
      map.set(s.session_date, arr)
    }
    return map
  }, [sessions])

  const deleteHolidayMut = useDeleteHoliday(teacherId ?? '')
  const statusMut = useSetSessionStatus(teacherId ?? '')

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  const tid = teacher.teacherId
  const primaryError = groupsQ.error ?? genQ.error ?? sessionsQ.error ?? holidaysQ.error
  // (D132 — أداء) التوليد لا يحبس الشاشة لو الحصص موجودة فعلاً: التوليد
  // idempotent ولا يضيف شيئاً في الفتح العادي، وحبس الشاشة عليه كان يكلّف
  // جولة RPC كاملة (الأثقل مع داتا كبيرة) في كل فتح. الشهر الجديد أو
  // المجموعة الجديدة — حصصها لسه مش موجودة — تظل محبوسة حتى ينتهي التوليد،
  // فلا تظهر قائمة ناقصة أبداً، وإعادة القراءة بعد التوليد قائمة كما هي.
  const waitingForGeneration = genQ.isPending && sessions.length === 0
  const primaryPending =
    groupsQ.isPending || holidaysQ.isPending || sessionsQ.isPending || waitingForGeneration

  const refreshAll = async () => {
    // إعادة توليد كاملة: مسح ذاكرة الجلسة ثم RPC ثم إعادة قراءة الحصص
    // (3A-377) ترتيب مقصود: RPC التوليد أولاً ثم إعادة قراءة الحصص —
    // إبطال البادئة كان سيعيد جلبهما متزامنين فتُقرأ الحصص قبل اكتمال التوليد.
    resetGenerationCache()
    toast(t('schedule.refreshingToast'))
    await genQ.refetch()
    await sessionsQ.refetch()
    toast(t('schedule.refreshedToast'))
  }

  // إلغاء/استرجاع سريع من الكارت نفسه (العرض اليومي وقسم اليوم في الشهري)
  const quickToggle = async (s: SessionWithGroup) => {
    try {
      await statusMut.mutateAsync({
        sessionId: s.id,
        status: s.status === 'cancelled' ? 'scheduled' : 'cancelled',
      })
      toast(s.status === 'cancelled' ? t('schedule.sessionRestoredToast') : t('schedule.sessionCancelledToast'))
    } catch {
      toast(t('schedule.genericError'))
    }
  }

  const originLabelFor = (s: SessionWithGroup): string | null => {
    if (!s.origin_session_id) return null
    const origin = sessions.find((x) => x.id === s.origin_session_id)
    return origin ? formatDateLabel(origin.session_date) : null
  }

  const upcomingHolidays = (holidaysQ.data ?? []).filter(
    (h) => h.holiday_date >= addDaysStr(today, -30),
  )

  return (
    <PullToRefresh
      onRefresh={async () => {
        await invalidatePrefixes(qc, [SCHED, SG])
      }}
    >
    <div>
      {/* المبدّل الثلاثي (المرجع §3.8) */}
      <div className="flex gap-2 mb-3">
        <div className="flex w-full bg-soft rounded-full p-1">
          {(
            [
              { key: 'day', label: t('schedule.viewDay') },
              { key: 'week', label: t('schedule.viewWeek') },
              { key: 'month', label: t('schedule.viewMonth') },
            ] as { key: ViewMode; label: string }[]
          ).map((v) => (
            <button
              key={v.key}
              onClick={() => setView(v.key)}
              className={`flex-1 min-h-[48px] rounded-full text-[13.5px] font-bold cursor-pointer border-0 ${
                view === v.key ? 'bg-card text-primary shadow-card' : 'bg-transparent text-muted'
              }`}
            >
              {v.label}
            </button>
          ))}
        </div>
      </div>

      {primaryPending ? (
        <>
          <Skeleton className="h-[52px] mb-3" />
          <Skeleton className="h-[180px] mb-3" />
          <Skeleton className="h-[120px]" />
        </>
      ) : primaryError ? (
        <ErrorState
          message={primaryError instanceof Error ? primaryError.message : t('common.unknownError')}
          onRetry={() => void invalidatePrefixes(qc, [SG, SCHED])}
        />
      ) : groups.length === 0 ? (
        <Card>
          <EmptyState
            mascot
            icon={CalendarDays}
            title={t('schedule.emptyTitle')}
            hint={t('schedule.emptyHint')}
          />
          <div className="text-center pb-2">
            <Link to="/groups" className="no-underline">
              <Button>
                <Plus size={18} />
                {t('schedule.createGroup')}
              </Button>
            </Link>
          </div>
        </Card>
      ) : (
        <>
          {view === 'day' ? (
            <DayView
              dayAnchor={dayAnchor}
              today={today}
              daySessions={sessionsByDate.get(dayAnchor) ?? []}
              holiday={holidayByDate.get(dayAnchor)}
              holidayByDate={holidayByDate}
              onPrevDay={() => setDayAnchor(addDaysStr(dayAnchor, -1))}
              onNextDay={() => setDayAnchor(addDaysStr(dayAnchor, 1))}
              onToday={() => setDayAnchor(today)}
              onSelectDay={setDayAnchor}
              onPick={(s) => setSelectedSession(s)}
              onQuickToggle={quickToggle}
              quickBusy={statusMut.isPending}
              onAddExtra={() => setExtraOpen(true)}
            />
          ) : view === 'week' ? (
            <WeekView
              weekStart={weekStart}
              today={today}
              sessionsByDate={sessionsByDate}
              holidayByDate={holidayByDate}
              onPrev={() => setWeekAnchor(addDaysStr(weekAnchor, -7))}
              onNext={() => setWeekAnchor(addDaysStr(weekAnchor, 7))}
              onToday={() => setWeekAnchor(today)}
              onPick={(s) => setSelectedSession(s)}
            />
          ) : (
            <MonthView
              monthCursor={monthCursor}
              gridStart={monthGridStart}
              gridEnd={monthGridEnd}
              today={today}
              selectedDay={selectedDay}
              sessionsByDate={sessionsByDate}
              holidayByDate={holidayByDate}
              onPrevMonth={() => setMonthCursor(addMonthsStr(monthCursor, -1))}
              onNextMonth={() => setMonthCursor(addMonthsStr(monthCursor, 1))}
              onToday={() => {
                setMonthCursor(monthStartStr(today))
                setSelectedDay(today)
              }}
              onSelectDay={setSelectedDay}
              selectedSessions={sessionsByDate.get(selectedDay) ?? []}
              selectedIsHoliday={holidayByDate.has(selectedDay)}
              onToggleHoliday={async () => {
                const h = (holidaysQ.data ?? []).find((x) => x.holiday_date === selectedDay)
                try {
                  if (h) {
                    await deleteHolidayMut.mutateAsync(h)
                    toast(t('schedule.holidayCancelledToast'))
                  } else {
                    setHolidayOpen(true)
                  }
                } catch {
                  toast(t('schedule.genericError'))
                }
              }}
              holidayBusy={deleteHolidayMut.isPending}
              onPick={(s) => setSelectedSession(s)}
              onQuickToggle={quickToggle}
              quickBusy={statusMut.isPending}
            />
          )}

          <div className="flex justify-end mt-1 mb-2">
            <button
              onClick={refreshAll}
              className="inline-flex items-center gap-2 min-h-[48px] text-[13.5px] font-semibold text-primary bg-transparent border-0 cursor-pointer px-1"
            >
              <RefreshCw size={18} />
              {t('schedule.refreshBtn')}
            </button>
          </div>

          {/* إدارة الإجازات */}
          <h2 className="type-section mb-2 mt-2">{t('schedule.holidaysTitle')}</h2>
          <Button full variant="soft" className="mb-3" onClick={() => setHolidayOpen(true)}>
            <CalendarOff size={20} />
            {t('schedule.addHolidayBtn')}
          </Button>
          {upcomingHolidays.length === 0 ? (
            <Card>
              <div className="text-muted text-[13.5px] text-center py-2">
                {t('schedule.noHolidays')}
              </div>
            </Card>
          ) : (
            upcomingHolidays.map((h) => (
              <Card key={h.id} className="py-3">
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <div className="font-bold text-[15px]">{formatDateLabel(h.holiday_date)}</div>
                    <div className="text-muted text-[13.5px]">
                      {t('schedule.holidayLine', { name: h.name ?? t('schedule.holidayDefaultName') })}
                    </div>
                  </div>
                  <button
                    onClick={async () => {
                      try {
                        await deleteHolidayMut.mutateAsync(h)
                        toast(t('schedule.holidayDeletedToast'))
                      } catch {
                        toast(t('schedule.genericError'))
                      }
                    }}
                    disabled={deleteHolidayMut.isPending}
                    className="shrink-0 inline-flex items-center text-[13.5px] font-bold text-bad-text bg-transparent border border-bad/40 rounded-full px-3 min-h-[48px] cursor-pointer disabled:opacity-50"
                  >
                    {t('schedule.deleteBtn')}
                  </button>
                </div>
              </Card>
            ))
          )}
        </>
      )}

      <Fab onClick={() => setExtraOpen(true)} ariaLabel={t('schedule.fabExtraAria')} label={t('schedule.fabExtraLabel')} />

      {selectedSession && (
        <SessionDetailSheet
          session={selectedSession}
          originLabel={originLabelFor(selectedSession)}
          isHoliday={holidayByDate.has(selectedSession.session_date)}
          teacherId={tid}
          onClose={() => setSelectedSession(null)}
          onDone={toast}
        />
      )}
      {extraOpen && (
        <ExtraSessionSheet
          groups={groups}
          holidayDates={new Set(holidayByDate.keys())}
          teacherId={tid}
          onClose={() => setExtraOpen(false)}
          onDone={toast}
        />
      )}
      {holidayOpen && (
        <HolidaySheet teacherId={tid} onClose={() => setHolidayOpen(false)} onDone={toast} />
      )}
    </div>
    </PullToRefresh>
  )
}

// ---------------------------------------------------------------------------
// العرض الأسبوعي — حصص حقيقية لأسبوع يبدأ الأحد، بتنقّل بين الأسابيع
// ---------------------------------------------------------------------------

function WeekView({
  weekStart,
  today,
  sessionsByDate,
  holidayByDate,
  onPrev,
  onNext,
  onToday,
  onPick,
}: {
  weekStart: string
  today: string
  sessionsByDate: Map<string, SessionWithGroup[]>
  holidayByDate: Map<string, { id: string; name: string | null }>
  onPrev: () => void
  onNext: () => void
  onToday: () => void
  onPick: (s: SessionWithGroup) => void
}) {
  const dates = weekDates(weekStart)
  const isCurrentWeek = weekStart === weekStartStr(today)
  return (
    <div>
      {/* مدى الأسبوع طويل («15 نوفمبر – 21 نوفمبر 2026»): صف كامل على
          الموبايل والزرّان نصفان تحته بدل انضغاطه بينهما على سطرين */}
      <NavHeader
        title={`${formatDayMonth(dates[0])} – ${formatDayMonth(dates[6])} ${parseDate(dates[6]).getFullYear()}`}
        prevLabel={t('schedule.prevWeek')}
        nextLabel={t('schedule.nextWeek')}
        onPrev={onPrev}
        onNext={onNext}
      />
      {!isCurrentWeek && (
        <BackToTodayButton label={t('schedule.backToThisWeek')} onClick={onToday} />
      )}

      {/* لوحة الأسبوع عند الديسكتوب (3A-930): الأيام السبعة أعمدة
          متوازية بدل التكديس الرأسي — كل عمود يوم بحصصه */}
      <div className="lg:grid lg:grid-cols-7 lg:gap-2.5 lg:items-start">
      {dates.map((date) => {
        const daySessions = sessionsByDate.get(date) ?? []
        const holiday = holidayByDate.get(date)
        const isToday = date === today
        return (
          <div key={date} className="mb-3 lg:mb-0 min-w-0">
            <div className="flex items-center gap-2 mb-1.5 px-0.5">
              <span className={`font-extrabold text-[15px] ${isToday ? 'text-primary' : ''}`}>
                {DAY_NAMES[parseDate(date).getDay()]} {formatDayMonth(date)}
              </span>
              {isToday && (
                <span className="text-[12px] font-bold bg-primary text-on-primary rounded-full px-2 py-0.5">
                  {t('schedule.todayBadge')}
                </span>
              )}
              {holiday && (
                <span className="text-[12px] font-bold bg-warn/15 text-warn-text border border-warn/40 rounded-full px-2 py-0.5">
                  {holiday.name ? t('schedule.holidayBadgeNamed', { name: holiday.name }) : t('schedule.holidayBadge')}
                </span>
              )}
            </div>
            {daySessions.length === 0 ? (
              <div className="text-muted text-[13.5px] px-0.5 pb-1">
                {holiday ? t('schedule.dayHolidayEmpty') : t('schedule.dayFree')}
              </div>
            ) : (
              daySessions.map((s, i) => (
                <SessionCard
                  key={s.id}
                  session={s}
                  onPick={onPick}
                  index={i}
                  // كارت الأسبوعي بلا سهم جانبي ومحتواه مرتب صراحة
                  // (مجموعة ← وقت ← مدة ← قاعة) — أمر المالك MR-D112
                  trailing={null}
                  meta={
                    <div className="flex items-center gap-2 flex-wrap mt-1">
                      <span className="text-[13.5px] font-semibold">
                        {t('schedule.timeRange', {
                          from: formatTime12(s.start_time),
                          to: formatTime12(endTimeStr(s.start_time, s.duration_minutes)),
                        })}
                      </span>
                      <span className="text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                        {t('schedule.durationBadge', { duration: s.duration_minutes })}
                      </span>
                      {(s.group_room || s.note) && (
                        <span className="text-muted text-[13.5px]">
                          {s.group_room}
                          {s.group_room && s.note ? ' · ' : ''}
                          {s.note}
                        </span>
                      )}
                    </div>
                  }
                />
              ))
            )}
          </div>
        )
      })}
      </div>
    </div>
  )
}

// ---------------------------------------------------------------------------
// التقويم الشهري — شبكة الشهر + قسم اليوم المختار (المرجع §3.8)
// ---------------------------------------------------------------------------

function MonthView({
  monthCursor,
  gridStart,
  gridEnd,
  today,
  selectedDay,
  sessionsByDate,
  holidayByDate,
  onPrevMonth,
  onNextMonth,
  onToday,
  onSelectDay,
  selectedSessions,
  selectedIsHoliday,
  onToggleHoliday,
  holidayBusy,
  onPick,
  onQuickToggle,
  quickBusy,
}: {
  monthCursor: string
  gridStart: string
  gridEnd: string
  today: string
  selectedDay: string
  sessionsByDate: Map<string, SessionWithGroup[]>
  holidayByDate: Map<string, { id: string; name: string | null }>
  onPrevMonth: () => void
  onNextMonth: () => void
  onToday: () => void
  onSelectDay: (d: string) => void
  selectedSessions: SessionWithGroup[]
  selectedIsHoliday: boolean
  onToggleHoliday: () => void
  holidayBusy: boolean
  onPick: (s: SessionWithGroup) => void
  onQuickToggle: (s: SessionWithGroup) => void
  quickBusy: boolean
}) {
  const cursorDate = parseDate(monthCursor)
  const dates: string[] = []
  for (let d = gridStart; d <= gridEnd; d = addDaysStr(d, 1)) dates.push(d)
  const isCurrentMonth = monthCursor === monthStartStr(today)

  return (
    <div>
      <NavHeader
        title={`${MONTH_NAMES[cursorDate.getMonth()]} ${cursorDate.getFullYear()}`}
        prevLabel={t('schedule.prevMonth')}
        nextLabel={t('schedule.nextMonth')}
        onPrev={onPrevMonth}
        onNext={onNextMonth}
      />
      {!isCurrentMonth && (
        <BackToTodayButton label={t('schedule.todayBadge')} onClick={onToday} />
      )}

      <Card className="rise-in">
        <div className="grid grid-cols-7 gap-1 mb-1">
          {weekdayLabels().map((n) => (
            <div key={n} className="text-center text-[12px] font-bold text-muted py-1">
              {n}
            </div>
          ))}
        </div>
        <div className="grid grid-cols-7 gap-1">
          {dates.map((date) => {
            const d = parseDate(date)
            const inMonth = d.getMonth() === cursorDate.getMonth()
            const daySessions = sessionsByDate.get(date) ?? []
            const scheduled = daySessions.filter((s) => s.status === 'scheduled').length
            const allCancelled = daySessions.length > 0 && scheduled === 0
            const holiday = holidayByDate.has(date)
            const isToday = date === today
            const isSelected = date === selectedDay
            return (
              <button
                key={date}
                onClick={() => onSelectDay(date)}
                className={`relative min-h-[48px] rounded-xl border cursor-pointer flex flex-col items-center justify-start pt-1.5 px-0.5 ${
                  isSelected
                    ? 'border-primary bg-soft'
                    : isToday
                      ? 'border-primary/50 bg-card'
                      : 'border-transparent bg-transparent hover:bg-soft'
                } ${inMonth ? 'text-text' : 'text-muted opacity-50'}`}
              >
                <span className={`text-[13.5px] leading-none ${isToday ? 'font-extrabold text-primary' : 'font-semibold'}`}>
                  {d.getDate()}
                </span>
                {holiday ? (
                  <span className="text-[12px] font-bold text-warn-text mt-1">{t('schedule.holidayBadge')}</span>
                ) : daySessions.length > 0 ? (
                  allCancelled ? (
                    <span className="text-[12px] font-bold text-muted mt-1">{t('schedule.badgeCancelled')}</span>
                  ) : (
                    <span className="flex gap-0.5 mt-1.5">
                      {daySessions.slice(0, 3).map((s) => (
                        <span
                          key={s.id}
                          className={`w-1.5 h-1.5 rounded-full ${s.status === 'cancelled' ? 'bg-muted' : 'bg-primary'}`}
                        />
                      ))}
                    </span>
                  )
                ) : null}
              </button>
            )
          })}
        </div>
      </Card>

      {/* قسم اليوم المختار */}
      <div className="flex items-center justify-between gap-2 mt-1 mb-2">
        <h2 className="text-[15px] font-extrabold">{formatDateLabel(selectedDay)}</h2>
        <button
          onClick={onToggleHoliday}
          disabled={holidayBusy}
          className="shrink-0 text-[13.5px] font-bold text-primary bg-soft border-0 rounded-full px-3 min-h-[48px] cursor-pointer disabled:opacity-50"
        >
          {selectedIsHoliday ? t('schedule.cancelHolidayBtn') : t('schedule.holidayDefaultName')}
        </button>
      </div>
      {selectedIsHoliday && (
        <div className="border border-warn/50 bg-warn/10 rounded-xl px-3 py-2 mb-3 text-[13.5px]">
          {t('schedule.selectedHolidayNote')}
        </div>
      )}
      {selectedSessions.length === 0 ? (
        <Card className="rise-in" style={{ animationDelay: '50ms' }}>
          <div className="text-muted text-[13.5px] text-center py-2">
            {selectedIsHoliday ? t('schedule.selectedHolidayEmpty') : t('schedule.selectedNoSessions')}
          </div>
        </Card>
      ) : (
        selectedSessions.map((s, i) => (
          <SessionCard key={s.id} session={s} onPick={onPick} index={i}>
            <SessionActionButtons session={s} onQuickToggle={onQuickToggle} quickBusy={quickBusy} />
          </SessionCard>
        ))
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// مكوّنات مشتركة بين العروض الثلاثة
// ---------------------------------------------------------------------------

/** أسماء أيام الأسبوع المختصرة (أحد → سبت) بترتيب getDay() */
function weekdayLabels(): string[] {
  return [
    t('schedule.weekdaySun'),
    t('schedule.weekdayMon'),
    t('schedule.weekdayTue'),
    t('schedule.weekdayWed'),
    t('schedule.weekdayThu'),
    t('schedule.weekdayFri'),
    t('schedule.weekdaySat'),
  ]
}

/** رأس تنقّل: زر سابق + عنوان كامل بعرض الصف على الموبايل + زر تالٍ */
function NavHeader({
  title,
  prevLabel,
  nextLabel,
  onPrev,
  onNext,
}: {
  title: string
  prevLabel: string
  nextLabel: string
  onPrev: () => void
  onNext: () => void
}) {
  const btnCls =
    'flex-1 min-[480px]:flex-none inline-flex items-center justify-center gap-1 text-[13.5px] font-bold text-primary bg-soft border-0 rounded-full px-3 min-h-[48px] cursor-pointer whitespace-nowrap'
  return (
    <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
      <button onClick={onPrev} className={btnCls}>
        <ChevronRight size={16} />
        {prevLabel}
      </button>
      <div className="order-first w-full min-[480px]:order-none min-[480px]:w-auto font-extrabold text-[15px] text-center">
        {title}
      </div>
      <button onClick={onNext} className={btnCls}>
        {nextLabel}
        <ChevronLeft size={16} />
      </button>
    </div>
  )
}

/** زر الرجوع لليوم/الأسبوع الحالي — يظهر عند التنقّل بعيداً عنه */
function BackToTodayButton({ label, onClick }: { label: string; onClick: () => void }) {
  return (
    <div className="text-center mb-3">
      <button
        onClick={onClick}
        className="inline-flex items-center text-[13.5px] font-bold text-primary bg-transparent border border-primary/40 rounded-full px-3 min-h-[48px] cursor-pointer"
      >
        {label}
      </button>
    </div>
  )
}

/** زرارا الكارت: فتح الحضور (لغير الملغاة) + إلغاء/استرجاع سريع */
function SessionActionButtons({
  session: s,
  onQuickToggle,
  quickBusy,
}: {
  session: SessionWithGroup
  onQuickToggle: (s: SessionWithGroup) => void
  quickBusy: boolean
}) {
  return (
    <div className="flex gap-2 mt-2.5">
      {s.status !== 'cancelled' && (
        <Link
          to={`/attendance?session=${s.id}`}
          className="no-underline flex-1"
          onClick={(e) => e.stopPropagation()}
        >
          <Button full variant="soft" className="min-h-[48px] text-[13.5px]">
            {t('schedule.attendanceBtn')}
          </Button>
        </Link>
      )}
      <Button
        full={s.status === 'cancelled'}
        variant={s.status === 'cancelled' ? 'primary' : 'ghost'}
        className="min-h-[48px] text-[13.5px] flex-1"
        disabled={quickBusy}
        onClick={(e) => {
          e.stopPropagation()
          onQuickToggle(s)
        }}
      >
        {s.status === 'cancelled' ? t('schedule.restoreBtn') : t('schedule.cancelSessionBtn')}
      </Button>
    </div>
  )
}

// ---------------------------------------------------------------------------
// العرض اليومي (قرار مدير #300 — تصميم بند ④ المعتمد): تنقّل باليوم
// (أسهم + عنوان اليوم كامل + زر «اليوم») + شريط أيام الأسبوع + كروت
// أغنى (شارة النوع قصاد شارة الحالة + مدى زمني كامل + شارة المدة +
// القاعة والملحوظة + زرارا الحضور وإلغاء/استرجاع + فاصل «الآن») +
// يوم فاضي بحالة مصممة بدوفي وزر «+ حصة إضافية» + بانر إجازة.
// ---------------------------------------------------------------------------

/** دقائق ميعاد البدء من منتصف الليل («16:30» → 990) */
function startMinutes(startTime: string): number {
  const [h, m] = startTime.split(':').map(Number)
  return (Number.isFinite(h) ? h : 0) * 60 + (Number.isFinite(m) ? m : 0)
}

/** ميعاد الانتهاء «HH:MM» من ميعاد البدء + المدة بالدقائق */
function endTimeStr(startTime: string, durationMinutes: number): string {
  const total = startMinutes(startTime) + durationMinutes
  const eh = Math.floor(total / 60) % 24
  const em = total % 60
  return `${String(eh).padStart(2, '0')}:${String(em).padStart(2, '0')}`
}

function DayView({
  dayAnchor,
  today,
  daySessions,
  holiday,
  holidayByDate,
  onPrevDay,
  onNextDay,
  onToday,
  onSelectDay,
  onPick,
  onQuickToggle,
  quickBusy,
  onAddExtra,
}: {
  dayAnchor: string
  today: string
  daySessions: SessionWithGroup[]
  holiday: { id: string; name: string | null } | undefined
  holidayByDate: Map<string, { id: string; name: string | null }>
  onPrevDay: () => void
  onNextDay: () => void
  onToday: () => void
  onSelectDay: (d: string) => void
  onPick: (s: SessionWithGroup) => void
  onQuickToggle: (s: SessionWithGroup) => void
  quickBusy: boolean
  onAddExtra: () => void
}) {
  const stripDates = weekDates(weekStartStr(dayAnchor))
  const labels = weekdayLabels()
  const isToday = dayAnchor === today
  const now = new Date()
  const nowMin = now.getHours() * 60 + now.getMinutes()
  // موضع فاصل «الآن»: قبل أول حصة لم تنتهِ بعد (اليوم الحالي فقط)
  const nowIdx = isToday
    ? daySessions.findIndex((s) => startMinutes(s.start_time) + s.duration_minutes > nowMin)
    : -1

  return (
    <div>
      {/* تنقّل اليوم: سهمان + عنوان اليوم كامل بعرض الصف (نمط تنقّل الأسبوع) */}
      <NavHeader
        title={formatDateLabel(dayAnchor)}
        prevLabel={t('schedule.prevDay')}
        nextLabel={t('schedule.nextDay')}
        onPrev={onPrevDay}
        onNext={onNextDay}
      />
      {!isToday && <BackToTodayButton label={t('schedule.todayBadge')} onClick={onToday} />}

      {/* شريط أيام أسبوع اليوم المعروض — الضغط على يوم ينتقل إليه */}
      <div className="grid grid-cols-7 gap-1 mb-3">
        {stripDates.map((date) => {
          const d = parseDate(date)
          const selected = date === dayAnchor
          const cellToday = date === today
          const cellHoliday = holidayByDate.has(date)
          return (
            <button
              key={date}
              onClick={() => onSelectDay(date)}
              className={`min-h-[48px] rounded-xl border cursor-pointer flex flex-col items-center justify-center gap-0.5 px-0.5 py-1 ${
                selected
                  ? 'border-primary bg-soft'
                  : cellToday
                    ? 'border-primary/50 bg-card'
                    : 'border-transparent bg-transparent hover:bg-soft'
              }`}
            >
              <span className="text-[12px] font-bold text-muted">{labels[d.getDay()]}</span>
              <span
                className={`text-[15px] leading-none ${cellToday ? 'font-extrabold text-primary' : 'font-bold'}`}
              >
                {d.getDate()}
              </span>
              {cellHoliday && <span className="w-1.5 h-1.5 rounded-full bg-warn" />}
            </button>
          )
        })}
      </div>

      {/* بانر الإجازة */}
      {holiday && (
        <div className="border border-warn/50 bg-warn/10 rounded-xl px-3 py-2 mb-3 text-[13.5px]">
          {holiday.name
            ? t('schedule.holidayLine', { name: holiday.name })
            : t('schedule.selectedHolidayNote')}
        </div>
      )}

      {daySessions.length === 0 ? (
        <Card>
          <EmptyState
            mascot
            icon={CalendarDays}
            title={holiday ? t('schedule.dayHolidayEmpty') : t('schedule.dayEmptyTitle')}
            hint={holiday ? undefined : t('schedule.dayEmptyHint')}
            action={{ label: t('schedule.fabExtraLabel'), onClick: onAddExtra, icon: Plus }}
          />
        </Card>
      ) : (
        <>
          {daySessions.map((s, i) => (
            <Fragment key={s.id}>
              {isToday && i === nowIdx && <NowDivider />}
              <SessionCard
                session={s}
                index={i}
                onPick={onPick}
                badges={
                  <>
                    {s.kind === 'extra' && (
                      <span className="text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                        {t('schedule.kindExtra')}
                      </span>
                    )}
                    {s.kind === 'moved' && (
                      <span className="text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                        {t('schedule.kindMoved')}
                      </span>
                    )}
                  </>
                }
                trailing={
                  s.status === 'cancelled' ? (
                    <span className="shrink-0 text-[12px] font-bold bg-muted/15 text-muted border border-border rounded-full px-2 py-0.5">
                      {t('schedule.badgeCancelled')}
                    </span>
                  ) : (
                    <span className="shrink-0 text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                      {t('schedule.statusScheduled')}
                    </span>
                  )
                }
                meta={
                  <div className="flex items-center gap-2 flex-wrap mt-1">
                    <span className="text-[13.5px] font-semibold">
                      {t('schedule.timeRange', {
                        from: formatTime12(s.start_time),
                        to: formatTime12(endTimeStr(s.start_time, s.duration_minutes)),
                      })}
                    </span>
                    <span className="text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                      {t('schedule.durationBadge', { duration: s.duration_minutes })}
                    </span>
                    {(s.group_room || s.note) && (
                      <span className="text-muted text-[13.5px]">
                        {s.group_room}
                        {s.group_room && s.note ? ' · ' : ''}
                        {s.note}
                      </span>
                    )}
                  </div>
                }
              >
                <SessionActionButtons session={s} onQuickToggle={onQuickToggle} quickBusy={quickBusy} />
              </SessionCard>
            </Fragment>
          ))}
          {isToday && nowIdx === -1 && <NowDivider />}
        </>
      )}
    </div>
  )
}

/** فاصل «الآن» في خط اليوم الزمني */
function NowDivider() {
  return (
    <div className="flex items-center gap-2 my-1" aria-hidden>
      <span className="flex-1 border-t-2 border-primary/50" />
      <span className="text-[12px] font-bold bg-primary text-on-primary rounded-full px-2 py-0.5">
        {t('schedule.nowLabel')}
      </span>
      <span className="flex-1 border-t-2 border-primary/50" />
    </div>
  )
}

// ---------------------------------------------------------------------------
// بطاقة حصة — تُستخدم في العروض الثلاثة؛ الضغط يفتح التفاصيل.
// العرض اليومي يمرّر badges/trailing/meta أغنى (قرار #300): شارة النوع
// قصاد شارة الحالة + مدى زمني كامل وشارة المدة.
// ---------------------------------------------------------------------------

function SessionCard({
  session: s,
  onPick,
  children,
  index = 0,
  badges,
  trailing,
  meta,
}: {
  session: SessionWithGroup
  onPick: (s: SessionWithGroup) => void
  children?: React.ReactNode
  index?: number
  /** شارات بديلة بجانب اسم المجموعة (الافتراضي: KindBadge بالنوع والحالة) */
  badges?: React.ReactNode
  /** عنصر الطرف المقابل (الافتراضي: سهم التفاصيل؛ null صراحة = بلا
   *  عنصر طرفي — كروت الأسبوعي بأمر المالك MR-D112) */
  trailing?: React.ReactNode
  /** سطر بيانات بديل تحت الاسم (الافتراضي: الميعاد · المدة · القاعة · الملحوظة) */
  meta?: React.ReactNode
}) {
  const cancelled = s.status === 'cancelled'
  return (
    <Card
      className={`rise-in cursor-pointer ${cancelled ? 'opacity-70' : ''}`}
      style={{ animationDelay: `${Math.min(index, 8) * 35}ms` }}
      onClick={() => onPick(s)}
    >
      <div className="flex items-center justify-between gap-2">
        <div className="min-w-0">
          <div className="flex items-center gap-2 flex-wrap">
            <span className="font-bold text-[15px]">{s.group_name}</span>
            {badges ?? <KindBadge session={s} />}
          </div>
          {meta ?? (
            <div className="text-muted text-[13.5px] mt-0.5">
              {t('schedule.sessionMeta', { time: formatTime12(s.start_time), duration: s.duration_minutes })}
              {s.group_room ? ` · ${s.group_room}` : ''}
              {s.note ? ` · ${s.note}` : ''}
            </div>
          )}
        </div>
        {trailing !== undefined ? trailing : <ChevronLeft size={24} className="text-muted shrink-0" />}
      </div>
      {children}
    </Card>
  )
}
