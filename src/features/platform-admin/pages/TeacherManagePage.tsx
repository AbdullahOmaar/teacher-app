import { Link, useParams } from 'react-router-dom'
import { ArrowRight } from 'lucide-react'
import { t } from '../../../i18n'
import { Card } from '../../../components/ui/Card'
import { PlanTierBadge } from '../../../components/ui/PlanTierBadge'

import { PanelSection } from '../PanelSection'
import { WorkspaceManager } from '../WorkspaceManager'
import { usePlatformWorkspaces } from '../hooks'
import { panelSectionState } from '../panel'
import { effectivePlanSlug, workspacePlanLabel } from '../labels'

/**
 * صفحة إدارة مدرس مستقلة (جولة الأدمن A-1 — BR-D01 + MR-D101):
 * مسار /admin/teachers/:teacherId يركّب مدير مساحة العمل نفسه
 * كما هو تحت ترويسة هوية المدرس، بدل تركيبه مضمّنًا أسفل قائمة
 * المدرسين. الرابط قابل للمشاركة والرجوع، وزر الرجوع يرجع
 * للقائمة وبحثها محفوظ (sessionStorage في صفحة المدرسين).
 */
export function TeacherManagePage() {
  const { teacherId } = useParams()
  const workspacesQ = usePlatformWorkspaces(true)
  const state = panelSectionState({
    pending: workspacesQ.isPending,
    failed: workspacesQ.isError,
    missing: workspacesQ.data === null,
  })
  const workspace =
    workspacesQ.data?.find((w) => w.teacherId === teacherId) ?? null
  const loaded = workspacesQ.data != null

  return (
    <div className="space-y-6">
      <Link
        to="/admin/teachers"
        className="inline-flex items-center gap-1.5 text-[13.5px] font-bold text-primary"
      >
        <ArrowRight size={16} />
        {t('platformAdmin.backToTeachers')}
      </Link>
      <PanelSection
        title={t('platformAdmin.manage')}
        state={state}
        onRetry={() => void workspacesQ.refetch()}
      >
        {loaded && !workspace ? (
          <Card>
            <p className="text-muted type-secondary mb-0">
              {t('platformAdmin.workspaceNotFound')}
            </p>
          </Card>
        ) : workspace ? (
          <div className="space-y-4">
            <Card>
              <div className="text-[14px]">
                <span className="font-bold text-[16px]">
                  {workspace.displayName}
                </span>{' '}
                <PlanTierBadge
                  planSlug={effectivePlanSlug(workspace.planSlug)}
                />{' '}
                {workspace.handle ? (
                  <span className="text-muted" dir="ltr">
                    @{workspace.handle}
                  </span>
                ) : null}{' '}
                <span className="text-muted">{workspace.ownerEmail}</span>
                <div className="text-muted text-[12.5px] mt-0.5">
                  {t('platformAdmin.colPlan')}:{' '}
                  {workspacePlanLabel(workspace.planSlug)}
                  {workspace.planSlug === 'trial' && (
                    <span className="text-[11px] font-bold bg-soft text-primary rounded-full px-1.5 py-px ms-1">
                      {t('platformAdmin.trialPeriodBadge')}
                    </span>
                  )}
                  {' · '}
                  {workspace.accountActivated
                    ? t('platformAdmin.statusActivated')
                    : t('platformAdmin.statusDeactivated')}
                  {' · '}
                  {t('platformAdmin.colStudents')}: {workspace.studentsCount}
                </div>
              </div>
            </Card>
            <WorkspaceManager
              key={workspace.teacherId}
              workspace={workspace}
            />
          </div>
        ) : null}
      </PanelSection>
    </div>
  )
}
