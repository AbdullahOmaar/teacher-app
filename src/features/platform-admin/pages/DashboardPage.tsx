import { useEffect, useState } from 'react'
import { TrendingDown, TrendingUp, Minus } from 'lucide-react'
import { t } from '../../../i18n'
import { Card } from '../../../components/ui/Card'
import { LoadingState } from '../../../components/ui/states'
import { versionStampLine } from '../../../lib/buildInfo'
import { PanelSection } from '../PanelSection'
import { ActivateTeacherControl } from '../ActivateTeacherControl'
import {
  growthPolyline,
  latestRegistrants,
  momChange,
  pendingActivations,
  type MomChange,
  type PlatformDashboard,
} from '../dashboard'
import {
  useLastBackupAt,
  usePlatformDashboard,
  usePlatformWorkspaces,
} from '../hooks'
import { panelSectionState, type PlatformWorkspace } from '../panel'
import { planLabel } from '../labels'
import {
  checkAppHealth,
  checkDbHealth,
  type HealthProbeResult,
} from '../systemStatus'

/**
 * لوحة قيادة أدمن المنصة (3A-949 — الدفعة 1): صف KPI حية من
 * platform_dashboard (0090) — مدرسون/طلاب/اشتراكات نشطة/إيراد شهري،
 * كل بطاقة برقم كبير واتجاه مقابل الشهر الماضي؛ منحنى نمو تسجيلات
 * آخر 30 يوماً (SVG خفيف بلا اعتماديات جديدة)؛ بطاقة طلبات التفعيل
 * المعلّقة بزر تفعيل فوري بنموذج الاعتماد + الباقة (3A-956)؛ أحدث
 * المسجلين؛ وبطاقة حالة نظام مختصرة (فحوص حية + آخر نسخة + سطر
 * النسخة من بيانات البناء). الإيراد «—» حتى اعتماد الأسعار — لا
 * رقم مخترع. على الموبايل بطاقات KPI في عمودين والباقي بطاقات.
 */
export function DashboardPage() {
  const dashboardQ = usePlatformDashboard(true)
  const state = panelSectionState({
    pending: dashboardQ.isPending,
    failed: dashboardQ.isError,
    missing: dashboardQ.data === null,
  })
  const dashboard = dashboardQ.data ?? null

  return (
    <PanelSection
      title={t('platformAdmin.navDashboard')}
      state={state}
      onRetry={() => void dashboardQ.refetch()}
    >
      {dashboard && <DashboardContent dashboard={dashboard} />}
    </PanelSection>
  )
}

function DashboardContent({ dashboard }: { dashboard: PlatformDashboard }) {
  const workspacesQ = usePlatformWorkspaces(true)
  const workspaces = workspacesQ.data ?? []
  const pending = pendingActivations(workspaces)
  const latest = latestRegistrants(workspaces, 5)

  return (
    <div className="space-y-6">
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <KpiCard
          label={t('platformAdmin.teachersTotal')}
          value={dashboard.teachersTotal}
          mom={momChange(
            dashboard.teachersNewThisMonth,
            dashboard.teachersNewLastMonth,
          )}
          newThisMonth={dashboard.teachersNewThisMonth}
        />
        <KpiCard
          label={t('platformAdmin.studentsTotal')}
          value={dashboard.studentsTotal}
          mom={momChange(
            dashboard.studentsNewThisMonth,
            dashboard.studentsNewLastMonth,
          )}
          newThisMonth={dashboard.studentsNewThisMonth}
        />
        <KpiCard
          label={t('platformAdmin.kpiActiveSubscriptions')}
          value={dashboard.subscriptionsActive}
          mom={momChange(
            dashboard.subscriptionsNewThisMonth,
            dashboard.subscriptionsNewLastMonth,
          )}
          newThisMonth={dashboard.subscriptionsNewThisMonth}
        />
        <RevenueCard newThisMonth={dashboard.subscriptionsNewThisMonth} />
      </div>

      <GrowthCard dashboard={dashboard} />

      <div className="grid grid-cols-1 xl:grid-cols-2 gap-6 items-start">
        <PendingCard pending={pending} loading={workspacesQ.isPending} />
        <LatestCard latest={latest} loading={workspacesQ.isPending} />
      </div>

      <SystemCard />
    </div>
  )
}

// ---------------------------------------------------------------------------
// بطاقات KPI — رقم كبير + اتجاه الشهر + جديد الشهر
// ---------------------------------------------------------------------------

function MomChip({ mom }: { mom: MomChange }) {
  if (mom.direction === 'flat') {
    return (
      <span className="flex items-center gap-1 text-[12.5px] font-bold text-muted">
        <Minus size={14} />
        {t('platformAdmin.momFlat')}
      </span>
    )
  }
  const up = mom.direction === 'up'
  return (
    <span
      className={`flex items-center gap-1 text-[12.5px] font-bold ${
        up ? 'text-emerald-600' : 'text-red-600'
      }`}
    >
      {up ? <TrendingUp size={14} /> : <TrendingDown size={14} />}
      {mom.pct !== null
        ? `${(mom.pct / 100).toLocaleString('ar-EG', { style: 'percent' })} ${t('platformAdmin.momVs')}`
        : t('platformAdmin.momNew')}
    </span>
  )
}

function KpiCard({
  label,
  value,
  mom,
  newThisMonth,
}: {
  label: string
  value: number
  mom: MomChange
  newThisMonth: number
}) {
  return (
    <Card className="space-y-1">
      <p className="text-muted type-secondary mb-0">{label}</p>
      <p className="text-[28px] leading-9 font-bold mb-0">
        {value.toLocaleString('ar-EG')}
      </p>
      <MomChip mom={mom} />
      <p className="text-muted text-[12.5px] mb-0">
        {t('platformAdmin.momNewThisMonth')}:{' '}
        {newThisMonth.toLocaleString('ar-EG')}
      </p>
    </Card>
  )
}

/** الإيراد الشهري: «—» مصممة حتى اعتماد الأسعار (عقد 0058) */
function RevenueCard({ newThisMonth }: { newThisMonth: number }) {
  return (
    <Card className="space-y-1">
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.kpiMonthlyRevenue')}
      </p>
      <p className="text-[28px] leading-9 font-bold mb-0">
        {t('platformAdmin.revenueUnknown')}
      </p>
      <p className="text-muted text-[12.5px] mb-0">
        {t('platformAdmin.revenueNote')}
      </p>
      <p className="text-muted text-[12.5px] mb-0">
        {t('platformAdmin.momNewThisMonth')}:{' '}
        {newThisMonth.toLocaleString('ar-EG')}
      </p>
    </Card>
  )
}

// ---------------------------------------------------------------------------
// منحنى النمو — SVG داخلي خفيف على رموز التصميم (بلا مكتبة رسوم)
// ---------------------------------------------------------------------------

function GrowthCard({ dashboard }: { dashboard: PlatformDashboard }) {
  const width = 320
  const height = 120
  const padding = 8
  const { line, area } = growthPolyline(
    dashboard.growth,
    width,
    height,
    padding,
  )
  const last = dashboard.growth[dashboard.growth.length - 1]

  return (
    <Card className="space-y-3">
      <div className="flex items-center justify-between gap-3 flex-wrap">
        <h3 className="font-semibold text-[15px]">
          {t('platformAdmin.growthTitle')}
        </h3>
        {last && (
          <span className="text-muted type-secondary">
            {t('platformAdmin.growthTotalNow', { count: last.cumulative })}
          </span>
        )}
      </div>
      {dashboard.growth.length === 0 || !last || last.cumulative === 0 ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.growthEmpty')}
        </p>
      ) : (
        <svg
          viewBox={`0 0 ${width} ${height}`}
          className="w-full h-32"
          role="img"
          aria-label={t('platformAdmin.growthTitle')}
        >
          <polygon points={area} style={{ fill: 'var(--primary)', opacity: 0.12 }} />
          <polyline
            points={line}
            fill="none"
            strokeWidth={2}
            strokeLinejoin="round"
            strokeLinecap="round"
            style={{ stroke: 'var(--primary)' }}
          />
        </svg>
      )}
    </Card>
  )
}

// ---------------------------------------------------------------------------
// طلبات التفعيل المعلّقة + أحدث المسجلين
// ---------------------------------------------------------------------------

function PendingCard({
  pending,
  loading,
}: {
  pending: PlatformWorkspace[]
  loading: boolean
}) {
  return (
    <Card className="space-y-3">
      <div className="flex items-center justify-between gap-3">
        <h3 className="font-semibold text-[15px]">
          {t('platformAdmin.pendingTitle')}
        </h3>
        {pending.length > 0 && (
          <span className="rounded-full bg-primary/10 text-primary px-2.5 py-0.5 text-[13px] font-bold">
            {pending.length.toLocaleString('ar-EG')}
          </span>
        )}
      </div>
      {loading ? (
        <LoadingState />
      ) : pending.length === 0 ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.pendingEmpty')}
        </p>
      ) : (
        <div className="space-y-3">
          {pending.map((w) => (
            <div
              key={w.teacherId}
              className="border-t border-border pt-3 first:border-t-0 first:pt-0"
            >
              <div className="flex items-start justify-between gap-3 flex-wrap">
                <div className="text-[14px]">
                  <span className="font-bold">{w.displayName}</span>{' '}
                  <span className="text-muted">{w.ownerEmail}</span>
                  <div className="text-muted text-[12.5px] mt-0.5">
                    {t('platformAdmin.colPlan')}: {planLabel(w.planSlug)}
                    {' · '}
                    {t('platformAdmin.registeredOn')}{' '}
                    {new Date(w.createdAt).toLocaleDateString('ar-EG')}
                  </div>
                </div>
              </div>
              <div className="mt-2">
                <ActivateTeacherControl teacherId={w.teacherId} compact />
              </div>
            </div>
          ))}
        </div>
      )}
    </Card>
  )
}

function LatestCard({
  latest,
  loading,
}: {
  latest: PlatformWorkspace[]
  loading: boolean
}) {
  return (
    <Card className="space-y-3">
      <h3 className="font-semibold text-[15px]">
        {t('platformAdmin.latestTitle')}
      </h3>
      {loading ? (
        <LoadingState />
      ) : latest.length === 0 ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.latestEmpty')}
        </p>
      ) : (
        <div className="space-y-3">
          {latest.map((w) => (
            <div
              key={w.teacherId}
              className="border-t border-border pt-3 first:border-t-0 first:pt-0 text-[14px]"
            >
              <span className="font-bold">{w.displayName}</span>{' '}
              <span className="text-muted">{w.ownerEmail}</span>
              <div className="text-muted text-[12.5px] mt-0.5">
                {t('platformAdmin.colPlan')}: {planLabel(w.planSlug)}
                {' · '}
                {w.accountActivated
                  ? t('platformAdmin.statusActivated')
                  : t('platformAdmin.statusDeactivated')}
                {' · '}
                {t('platformAdmin.registeredOn')}{' '}
                {new Date(w.createdAt).toLocaleDateString('ar-EG')}
              </div>
            </div>
          ))}
        </div>
      )}
    </Card>
  )
}

// ---------------------------------------------------------------------------
// بطاقة حالة النظام المختصرة — نفس مصادر قسم حالة النظام الحي
// (فحوص /api/health + platform_overview + last_backup_at + النسخة)
// ---------------------------------------------------------------------------

function SystemCard() {
  const [appProbe, setAppProbe] = useState<HealthProbeResult | null>(null)
  const [dbProbe, setDbProbe] = useState<HealthProbeResult | null>(null)
  const backupQ = useLastBackupAt(true)

  useEffect(() => {
    let cancelled = false
    void Promise.all([checkAppHealth(), checkDbHealth()]).then(([app, db]) => {
      if (cancelled) return
      setAppProbe(app)
      setDbProbe(db)
    })
    return () => {
      cancelled = true
    }
  }, [])

  const probeText = (probe: HealthProbeResult | null): string =>
    probe === null
      ? t('platformAdmin.systemHealthChecking')
      : probe.ok
        ? t('platformAdmin.systemHealthOk')
        : t('platformAdmin.systemHealthDown')

  return (
    <Card className="space-y-2">
      <h3 className="font-semibold text-[15px]">
        {t('platformAdmin.systemStatusTitle')}
      </h3>
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.systemAppResponds')}: {probeText(appProbe)}
        {' · '}
        {t('platformAdmin.systemDbResponds')}: {probeText(dbProbe)}
      </p>
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.systemBackupLastLabel')}:{' '}
        {backupQ.data
          ? new Date(backupQ.data).toLocaleString('ar-EG')
          : t('platformAdmin.systemBackupDormant')}
      </p>
      <p className="text-muted type-secondary mb-0">{versionStampLine()}</p>
    </Card>
  )
}
