import { useMemo, useRef, useState } from 'react'
import { displayErrorMessage } from '../../lib/supabaseErrors'
import { t } from '../../i18n'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import {
  Field,
  FormError,
  Select,
  TextInput,
} from '../../components/ui/form'
import { LoadingState } from '../../components/ui/states'
import {
  CONFIRMATION_CHANNELS,
  FEATURE_KEYS,
  LIMIT_KEYS,
  SETTING_KEYS,
  type ConfirmationChannel,
  type FeatureKey,
  type LimitKey,
} from './entitlements'
import {
  useAccountOverrides,
  useApplyRoleTemplate,
  useCentreExport,
  useEffectiveEntitlements,
  useExtendTrial,
  useInvalidatePanel,
  useRevokeAccountOverride,
  useRoleTemplates,
  useSetAccountActivated,
  useSetAccountOverride,
  useSetSubscriptionPlan,
  useUsageSummary,
} from './hooks'
import { buildUsageRows, isUsageEmpty } from './usage'
import {
  buildCentreCsv,
  centreExportCounts,
  CentreImportUnavailableError,
  importStudentsBulkAdmin,
} from './centreExcel'
import {
  CSV_KINDS,
  downloadTextFile,
  type CsvKind,
} from '../settings/apiExport'
import { parseStudentFile, type ParsedFile } from '../students/import/parseFile'
import {
  autoMapHeaders,
  classifyRows,
  rowsToStudents,
  type ClassifiedRow,
  type ImportField,
} from '../students/import/logic'
import {
  importStudentsFromFile,
  type FileImportResult,
} from '../students/import/api'
import { ActivateTeacherControl } from './ActivateTeacherControl'
import {
  confirmationChannelLabel,
  featureKeyLabel,
  isConfirmationChannelValue,
  limitKeyLabel,
  overrideKeyLabel,
  planLabel,
} from './labels'
import { planDisplayLabel } from '../../lib/planDisplay'
import {
  isOverrideActive,
  PLAN_SLUGS,
  type PlatformWorkspace,
  type PlanSlug,
} from './panel'
import { PAGE_FEATURE_KEYS } from './plans'

/**
 * مفاتيح خصائص التجاوز الفردي: مفاتيح القدرات القائمة (0059) +
 * مفاتيح سجل الصفحات/الفيتشرز (0100 — خطة §3.1) بلا تكرار؛ مفتاح
 * الصفحة الشخصية قدرة قائمة أصلاً فلا يُضاعف. القيد الخادمي في
 * account_overrides هو الحارس الفعلي — القائمة هنا سطح إدخال بس.
 */
const OVERRIDE_FEATURE_KEYS: readonly string[] = [
  ...FEATURE_KEYS,
  ...PAGE_FEATURE_KEYS.filter(
    (k) => !(FEATURE_KEYS as readonly string[]).includes(k),
  ),
]

/**
 * إدارة مساحة عمل واحدة من لوحة الأدمن (مهمة 17 — الخطوة 7):
 * تفعيل/إيقاف الحساب (0061)، تعيين الباقة (0061)، الاستحقاقات
 * الفعّالة (0059)، استخدام مساحة العمل قراءةً (0062/0094)،
 * والتجاوزات الفردية قراءةً وإعداداً وإلغاءً
 * (0059). كل فعل خادمي بحارس أدمن + سطر تدقيق — الواجهة هنا مجرد
 * سطح؛ وأي فشل فعل يظهر برسالة مصممة (actionError) لا خطأ خام.
 */

function formatDate(iso: string | null): string {
  if (!iso) return ''
  return new Date(iso).toLocaleDateString('ar-EG')
}

/** تاريخ من حقل date إلى ISO بنهاية يومه المحلي */
function dateInputToIso(date: string): string {
  return new Date(`${date}T23:59:59`).toISOString()
}

function formatLimit(limit: number | null): string {
  return limit === null
    ? t('platformAdmin.limitUnlimited')
    : limit.toLocaleString('ar-EG')
}

export function WorkspaceManager({ workspace }: { workspace: PlatformWorkspace }) {
  return (
    <Card className="space-y-5">
      <div>
        <h3 className="type-section mb-1">{t('platformAdmin.manageWorkspace')}</h3>
        <p className="text-muted type-secondary mb-0">
          {workspace.displayName} — {workspace.ownerEmail}
        </p>
      </div>
      <ActivationBlock workspace={workspace} />
      <PlanBlock workspace={workspace} />
      <TrialBlock workspace={workspace} />
      <EntitlementsBlock teacherId={workspace.teacherId} />
      <UsageBlock teacherId={workspace.teacherId} />
      <OverridesBlock teacherId={workspace.teacherId} />
      <TemplateApplyBlock teacherId={workspace.teacherId} />
      <CentreExcelBlock teacherId={workspace.teacherId} />
    </Card>
  )
}

// ---------------------------------------------------------------------------
// تفعيل/إيقاف الحساب — التفعيل بنموذج 3A-956 (اعتماد + باقة عبر
// ActivateTeacherControl المشترك)، والإيقاف مفتاح 0061 كما هو:
// تأكيد + سبب، ويرجع الحساب لحالة التصفح فقط بلا مساس بأي بيانات.
// ---------------------------------------------------------------------------

function ActivationBlock({ workspace }: { workspace: PlatformWorkspace }) {
  const [confirming, setConfirming] = useState(false)
  const [reason, setReason] = useState('')
  const mutation = useSetAccountActivated()

  return (
    <div className="border-t border-border pt-4">
      <div className="flex items-center justify-between gap-3 flex-wrap">
        <span className="font-semibold text-[15px]">
          {t('platformAdmin.colStatus')}:{' '}
          {workspace.accountActivated
            ? t('platformAdmin.statusActivated')
            : t('platformAdmin.statusDeactivated')}
        </span>
        {workspace.accountActivated && !confirming && (
          <Button
            size="sm"
            variant="danger"
            onClick={() => {
              mutation.reset()
              setConfirming(true)
            }}
          >
            {t('platformAdmin.deactivate')}
          </Button>
        )}
      </div>
      {!workspace.accountActivated && (
        <div className="mt-3">
          <ActivateTeacherControl teacherId={workspace.teacherId} />
        </div>
      )}
      {workspace.accountActivated && confirming && (
        <div className="mt-3">
          <Field label={t('platformAdmin.reasonDeactivateLabel')}>
            <TextInput
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
          </Field>
          {mutation.isError && (
            <FormError message={t('platformAdmin.actionError')} />
          )}
          <div className="flex gap-2">
            <Button
              size="sm"
              variant="danger"
              disabled={mutation.isPending}
              onClick={() =>
                mutation.mutate(
                  {
                    teacherId: workspace.teacherId,
                    activated: false,
                    reason,
                  },
                  {
                    onSuccess: () => {
                      setConfirming(false)
                      setReason('')
                    },
                  },
                )
              }
            >
              {t('platformAdmin.confirm')}
            </Button>
            <Button
              size="sm"
              variant="ghost"
              onClick={() => setConfirming(false)}
            >
              {t('platformAdmin.cancel')}
            </Button>
          </div>
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// تعيين الباقة (0061)
// ---------------------------------------------------------------------------

function PlanBlock({ workspace }: { workspace: PlatformWorkspace }) {
  const [planSlug, setPlanSlug] = useState<PlanSlug>(
    (PLAN_SLUGS as readonly string[]).includes(workspace.planSlug ?? '')
      ? (workspace.planSlug as PlanSlug)
      : 'trial',
  )
  const [trialDate, setTrialDate] = useState(
    workspace.trialEndsAt ? workspace.trialEndsAt.slice(0, 10) : '',
  )
  const mutation = useSetSubscriptionPlan()

  return (
    <div className="border-t border-border pt-4">
      <h4 className="font-semibold text-[15px] mb-3">
        {t('platformAdmin.assignPlan')}
      </h4>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        <Field label={t('platformAdmin.planSelectLabel')}>
          <Select
            value={planSlug}
            onChange={(e) => setPlanSlug(e.target.value as PlanSlug)}
          >
            {PLAN_SLUGS.map((slug) => (
              <option key={slug} value={slug}>
                {/* «تجريبي» مش باقة مستقلة — هو الاحترافي مجاناً (MR-D116)،
                    فنكتبه كده عشان المنتقي ما يخالفش قائمة المساحات
                    (شكوى المالك 2026-12-13) */}
                {slug === 'trial'
                  ? `${planLabel(slug)} (${planDisplayLabel(slug)})`
                  : planLabel(slug)}
              </option>
            ))}
          </Select>
        </Field>
        <Field label={t('platformAdmin.trialEndsAtLabel')}>
          <TextInput
            type="date"
            value={trialDate}
            onChange={(e) => setTrialDate(e.target.value)}
          />
        </Field>
      </div>
      {mutation.isError && (
        <FormError message={t('platformAdmin.actionError')} />
      )}
      <Button
        size="sm"
        disabled={mutation.isPending}
        onClick={() =>
          mutation.mutate({
            teacherId: workspace.teacherId,
            planSlug,
            trialEndsAt: trialDate === '' ? null : dateInputToIso(trialDate),
          })
        }
      >
        {t('platformAdmin.save')}
      </Button>
    </div>
  )
}

// ---------------------------------------------------------------------------
// تمديد الفترة التجريبية (0090) — يظهر للحسابات ذات الطابع التجريبي
// فقط (باقة تجريبية أو حالة تجربة أو نهاية تجربة مضبوطة). التأكيد
// خطوة صريحة، والفعل خادمي موثّق بسطر trial_extended.
// ---------------------------------------------------------------------------

function TrialBlock({ workspace }: { workspace: PlatformWorkspace }) {
  const [confirming, setConfirming] = useState(false)
  const [days, setDays] = useState('30')
  const [reason, setReason] = useState('')
  const mutation = useExtendTrial()

  const trialFlavored =
    workspace.planSlug === 'trial' ||
    workspace.subscriptionStatus === 'trial' ||
    workspace.trialEndsAt !== null
  if (!trialFlavored) return null

  const parsedDays = Number.parseInt(days, 10)
  const daysValid =
    Number.isInteger(parsedDays) && parsedDays >= 1 && parsedDays <= 365

  return (
    <div className="border-t border-border pt-4">
      <div className="flex items-center justify-between gap-3 flex-wrap">
        <h4 className="font-semibold text-[15px]">
          {t('platformAdmin.trialTitle')}
        </h4>
        {!confirming && (
          <Button
            size="sm"
            onClick={() => {
              mutation.reset()
              setConfirming(true)
            }}
          >
            {t('platformAdmin.trialExtend')}
          </Button>
        )}
      </div>
      <p className="text-muted type-secondary mt-1">
        {t('platformAdmin.trialCurrentEnd')}:{' '}
        {workspace.trialEndsAt
          ? formatDate(workspace.trialEndsAt)
          : t('platformAdmin.trialNoEnd')}
      </p>
      {confirming && (
        <div className="mt-3 space-y-3">
          <Field label={t('platformAdmin.trialDaysLabel')}>
            <TextInput
              type="number"
              min={1}
              max={365}
              value={days}
              onChange={(e) => setDays(e.target.value)}
            />
          </Field>
          <Field label={t('platformAdmin.trialReasonLabel')}>
            <TextInput
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
          </Field>
          {mutation.isError && (
            <FormError message={t('platformAdmin.actionError')} />
          )}
          <div className="flex gap-2">
            <Button
              size="sm"
              disabled={mutation.isPending || !daysValid}
              onClick={() =>
                mutation.mutate(
                  { teacherId: workspace.teacherId, days: parsedDays, reason },
                  {
                    onSuccess: () => {
                      setConfirming(false)
                      setReason('')
                    },
                  },
                )
              }
            >
              {t('platformAdmin.confirm')}
            </Button>
            <Button
              size="sm"
              variant="ghost"
              onClick={() => setConfirming(false)}
            >
              {t('platformAdmin.cancel')}
            </Button>
          </div>
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// الاستحقاقات الفعّالة (0059) — قراءة فقط
// ---------------------------------------------------------------------------

function EntitlementsBlock({ teacherId }: { teacherId: string }) {
  const entQ = useEffectiveEntitlements(teacherId, true)
  const ent = entQ.data

  return (
    <div className="border-t border-border pt-4">
      <h4 className="font-semibold text-[15px] mb-3">
        {t('platformAdmin.entitlements')}
      </h4>
      {entQ.isPending ? (
        <LoadingState />
      ) : entQ.isError ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.sectionLoadError')}
        </p>
      ) : !ent ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.comingSoonHint')}
        </p>
      ) : (
        <div className="space-y-3">
          <div>
            <div className="text-muted text-[12.5px] mb-1">
              {t('platformAdmin.entitlementsLimits')}
            </div>
            <dl className="grid grid-cols-2 gap-x-3 gap-y-2 mb-0">
              {(
                [
                  ['maxStudents', 'max_students'],
                  ['maxMessagesMonth', 'max_messages_month'],
                  ['maxStorageMb', 'max_storage_mb'],
                  ['maxTeamMembers', 'max_team_members'],
                  ['maxAiMessagesMonth', 'max_ai_messages_month'],
                ] as const
              ).map(([field, key]) => (
                <div key={key} className="flex flex-col">
                  <dt className="text-muted text-[12.5px]">
                    {limitKeyLabel(key as LimitKey)}
                  </dt>
                  <dd className="text-[15px] font-semibold mb-0">
                    {formatLimit(ent.limits[field])}
                  </dd>
                </div>
              ))}
            </dl>
          </div>
          <div>
            <div className="text-muted text-[12.5px] mb-1">
              {t('platformAdmin.entitlementsFeatures')}
            </div>
            {FEATURE_KEYS.filter((k) => ent.features[k] === true).length ===
            0 ? (
              <p className="text-muted type-secondary mb-0">
                {t('platformAdmin.noFeatures')}
              </p>
            ) : (
              <div className="flex flex-wrap gap-1.5">
                {FEATURE_KEYS.filter((k) => ent.features[k] === true).map(
                  (k) => (
                    <span
                      key={k}
                      className="text-[12px] font-semibold text-primary-d bg-soft rounded-full px-2 py-0.5"
                    >
                      {featureKeyLabel(k as FeatureKey)}
                    </span>
                  ),
                )}
              </div>
            )}
          </div>
          <div>
            <div className="text-muted text-[12.5px] mb-1">
              {t('platformAdmin.entitlementsConfirmation')}
            </div>
            <div className="text-[15px] font-semibold">
              {ent.confirmation.required
                ? t('platformAdmin.confirmationRequiredOn')
                : t('platformAdmin.confirmationRequiredOff')}
              {ent.confirmation.channel !== null && (
                <span className="text-muted font-normal">
                  {' · '}
                  {t('platformAdmin.confirmationChannelLabel')}:{' '}
                  {confirmationChannelLabel(ent.confirmation.channel)}
                </span>
              )}
            </div>
          </div>
          {ent.overridesApplied.length > 0 && (
            <p className="text-muted type-secondary mb-0">
              {t('platformAdmin.overridesAppliedLabel')}:{' '}
              {ent.overridesApplied
                .map((entry) => {
                  const [kind, key] = entry.split(':')
                  return overrideKeyLabel(
                    kind === 'limit'
                      ? 'limit'
                      : kind === 'setting'
                        ? 'setting'
                        : 'feature',
                    key ?? '',
                  )
                })
                .join(t('format.daysSeparator'))}
            </p>
          )}
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// استخدام مساحة العمل (0062/0094) — عدّادات شهر العدّ الحالي مقابل
// الحدود الفعّالة، قراءة فقط. نفس عقد usage_summary الذي يقرأه
// المدرس عن نفسه: حارس الدالة يشمل أدمن المنصة فلا دالة إدارية
// موازية. قبل تطبيق المهاجرة ترجع الدالة null فتظهر حالة «قريباً»
// المصممة — لا أرقام مخترعة ولا خطأ خام.
// ---------------------------------------------------------------------------

function UsageBlock({ teacherId }: { teacherId: string }) {
  const usageQ = useUsageSummary(teacherId, true)
  const usage = usageQ.data

  return (
    <div className="border-t border-border pt-4">
      <h4 className="font-semibold text-[15px] mb-3">
        {t('platformAdmin.usageTitle')}
      </h4>
      {usageQ.isPending ? (
        <LoadingState />
      ) : usageQ.isError ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.sectionLoadError')}
        </p>
      ) : !usage ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.comingSoonHint')}
        </p>
      ) : (
        <div className="space-y-3">
          {usage.periodMonth !== '' && (
            <p className="text-muted type-secondary mb-0">
              {t('platformAdmin.usagePeriodLabel')}:{' '}
              {formatDate(usage.periodMonth)}
            </p>
          )}
          <dl className="grid grid-cols-2 gap-x-3 gap-y-3 mb-0">
            {buildUsageRows(usage).map((row) => (
              <div key={row.key} className="flex flex-col">
                <dt className="text-muted text-[12.5px]">
                  {limitKeyLabel(row.key)}
                </dt>
                <dd className="text-[15px] font-semibold mb-0">
                  {row.used.toLocaleString('ar-EG')} /{' '}
                  {formatLimit(row.limit)}
                  {row.atLimit && (
                    <span className="text-warn-text text-[12.5px]">
                      {' · '}
                      {t('platformAdmin.usageAtLimit')}
                    </span>
                  )}
                </dd>
                {row.percentUsed !== null && (
                  <div
                    className="h-2 rounded-full bg-soft overflow-hidden mt-1.5"
                    role="progressbar"
                    aria-valuemin={0}
                    aria-valuemax={100}
                    aria-valuenow={Math.round(row.percentUsed * 100)}
                  >
                    <div
                      className={`h-full rounded-full ${row.atLimit ? 'bg-warn' : 'bg-ok'}`}
                      style={{ width: `${row.percentUsed * 100}%` }}
                    />
                  </div>
                )}
                {row.remaining !== null && (
                  <span className="text-muted text-[12.5px]">
                    {t('platformAdmin.usageRemainingLabel')}:{' '}
                    {row.remaining.toLocaleString('ar-EG')}
                  </span>
                )}
              </div>
            ))}
          </dl>
          {isUsageEmpty(usage) && (
            <p className="text-muted type-secondary mb-0">
              {t('platformAdmin.usageEmpty')}
            </p>
          )}
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// التجاوزات الفردية (0059) — قائمة + إعداد + إلغاء. مفاتيح الخصائص
// تشمل مفاتيح سجل الصفحات (0100) فيقدر الأدمن يفتح/يقفل فيتشر خطة
// لمدرس بعينه بنفس السبب والانتهاء والتدقيق.
// ---------------------------------------------------------------------------

function OverridesBlock({ teacherId }: { teacherId: string }) {
  const overridesQ = useAccountOverrides(teacherId, true)
  const revokeM = useRevokeAccountOverride()
  const setM = useSetAccountOverride()

  const [kind, setKind] = useState<'feature' | 'limit' | 'setting'>(
    'feature',
  )
  const [key, setKey] = useState<string>(FEATURE_KEYS[0])
  const [featureValue, setFeatureValue] = useState<'on' | 'off'>('on')
  const [limitValue, setLimitValue] = useState('')
  const [channelValue, setChannelValue] =
    useState<ConfirmationChannel>('mobile')
  const [reason, setReason] = useState('')
  const [expiresDate, setExpiresDate] = useState('')
  const [reasonError, setReasonError] = useState<string | null>(null)
  const [valueError, setValueError] = useState<string | null>(null)

  const keyOptions =
    kind === 'feature'
      ? OVERRIDE_FEATURE_KEYS
      : kind === 'setting'
        ? SETTING_KEYS
        : LIMIT_KEYS

  function submit() {
    setReasonError(null)
    setValueError(null)
    if (reason.trim() === '') {
      setReasonError(t('platformAdmin.overrideReasonRequired'))
      return
    }
    let value: boolean | number | string | null
    if (kind === 'feature') {
      value = featureValue === 'on'
    } else if (kind === 'setting') {
      value = channelValue
    } else if (limitValue.trim() === '') {
      value = null
    } else {
      const parsed = Number(limitValue)
      if (!Number.isInteger(parsed) || parsed < 0) {
        setValueError(t('platformAdmin.overrideValueInvalid'))
        return
      }
      value = parsed
    }
    setM.mutate(
      {
        teacherId,
        kind,
        key,
        value,
        reason: reason.trim(),
        expiresAt: expiresDate === '' ? null : dateInputToIso(expiresDate),
      },
      {
        onSuccess: () => {
          setReason('')
          setLimitValue('')
          setExpiresDate('')
        },
      },
    )
  }

  return (
    <div className="border-t border-border pt-4">
      <h4 className="font-semibold text-[15px] mb-3">
        {t('platformAdmin.overridesTitle')}
      </h4>

      {overridesQ.isPending ? (
        <LoadingState />
      ) : overridesQ.isError ? (
        <p className="text-muted type-secondary">
          {t('platformAdmin.sectionLoadError')}
        </p>
      ) : !overridesQ.data ? (
        <p className="text-muted type-secondary">
          {t('platformAdmin.comingSoonHint')}
        </p>
      ) : overridesQ.data.length === 0 ? (
        <p className="text-muted type-secondary">
          {t('platformAdmin.overridesEmpty')}
        </p>
      ) : (
        <ul className="space-y-2 mb-4">
          {overridesQ.data.map((row) => {
            const active = isOverrideActive(row)
            return (
              <li
                key={row.id}
                className="flex items-center justify-between gap-3 flex-wrap bg-soft rounded-xl px-3 py-2"
              >
                <div className="text-[13.5px]">
                  <span className="font-semibold">
                    {overrideKeyLabel(row.kind, row.key)}
                  </span>{' '}
                  —{' '}
                  {row.kind === 'feature'
                    ? row.value === true
                      ? t('platformAdmin.overrideValueOn')
                      : t('platformAdmin.overrideValueOff')
                    : row.kind === 'setting'
                      ? typeof row.value === 'string' &&
                        isConfirmationChannelValue(row.value)
                        ? confirmationChannelLabel(row.value)
                        : String(row.value ?? '')
                      : formatLimit(
                          typeof row.value === 'number' ? row.value : null,
                        )}{' '}
                  <span className="text-muted">
                    ({row.reason}
                    {row.expiresAt
                      ? ` — ${formatDate(row.expiresAt)}`
                      : ''}
                    )
                  </span>{' '}
                  <span className="font-semibold">
                    {active
                      ? t('platformAdmin.overrideActive')
                      : t('platformAdmin.overrideExpired')}
                  </span>
                </div>
                {active && (
                  <Button
                    size="sm"
                    variant="ghost"
                    disabled={revokeM.isPending}
                    onClick={() => revokeM.mutate(row.id)}
                  >
                    {t('platformAdmin.overrideRevoke')}
                  </Button>
                )}
              </li>
            )
          })}
        </ul>
      )}
      {revokeM.isError && (
        <FormError message={t('platformAdmin.actionError')} />
      )}

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        <Field label={t('platformAdmin.overrideKindLabel')}>
          <Select
            value={kind}
            onChange={(e) => {
              const next = e.target.value as 'feature' | 'limit' | 'setting'
              setKind(next)
              setKey(
                next === 'feature'
                  ? FEATURE_KEYS[0]
                  : next === 'setting'
                    ? SETTING_KEYS[0]
                    : LIMIT_KEYS[0],
              )
            }}
          >
            <option value="feature">
              {t('platformAdmin.overrideKindFeature')}
            </option>
            <option value="limit">
              {t('platformAdmin.overrideKindLimit')}
            </option>
            <option value="setting">
              {t('platformAdmin.overrideKindSetting')}
            </option>
          </Select>
        </Field>
        <Field label={t('platformAdmin.overrideKeyLabel')}>
          <Select value={key} onChange={(e) => setKey(e.target.value)}>
            {keyOptions.map((k) => (
              <option key={k} value={k}>
                {overrideKeyLabel(kind, k)}
              </option>
            ))}
          </Select>
        </Field>
        <Field
          label={t('platformAdmin.overrideValueLabel')}
          error={valueError}
        >
          {kind === 'feature' ? (
            <Select
              value={featureValue}
              onChange={(e) =>
                setFeatureValue(e.target.value as 'on' | 'off')
              }
            >
              <option value="on">{t('platformAdmin.overrideValueOn')}</option>
              <option value="off">{t('platformAdmin.overrideValueOff')}</option>
            </Select>
          ) : kind === 'setting' ? (
            <Select
              value={channelValue}
              onChange={(e) =>
                setChannelValue(e.target.value as ConfirmationChannel)
              }
            >
              {CONFIRMATION_CHANNELS.map((c) => (
                <option key={c} value={c}>
                  {confirmationChannelLabel(c)}
                </option>
              ))}
            </Select>
          ) : (
            <TextInput
              type="number"
              min={0}
              value={limitValue}
              onChange={(e) => setLimitValue(e.target.value)}
            />
          )}
        </Field>
        <Field label={t('platformAdmin.overrideExpiresLabel')}>
          <TextInput
            type="date"
            value={expiresDate}
            onChange={(e) => setExpiresDate(e.target.value)}
          />
        </Field>
      </div>
      <Field
        label={t('platformAdmin.overrideReasonLabel')}
        error={reasonError}
      >
        <TextInput value={reason} onChange={(e) => setReason(e.target.value)} />
      </Field>
      {setM.isError && <FormError message={t('platformAdmin.actionError')} />}
      <Button size="sm" disabled={setM.isPending} onClick={submit}>
        {t('platformAdmin.overrideAdd')}
      </Button>
    </div>
  )
}

// ---------------------------------------------------------------------------
// تطبيق قالب جاهز على الحساب (0063) — تجاوز فردي لكل إدخال في القالب
// ---------------------------------------------------------------------------

function TemplateApplyBlock({ teacherId }: { teacherId: string }) {
  const templatesQ = useRoleTemplates(true)
  const applyM = useApplyRoleTemplate()

  const [templateId, setTemplateId] = useState('')
  const [reason, setReason] = useState('')
  const [expiresDate, setExpiresDate] = useState('')
  const [reasonError, setReasonError] = useState<string | null>(null)
  const [appliedCount, setAppliedCount] = useState<number | null>(null)

  const templates = (templatesQ.data ?? []).filter((tpl) => tpl.isActive)
  const selected = templates.find((tpl) => tpl.id === templateId) ?? null

  function submit() {
    setReasonError(null)
    setAppliedCount(null)
    if (templateId === '') return
    if (reason.trim() === '') {
      setReasonError(t('platformAdmin.templateApplyReasonRequired'))
      return
    }
    applyM.mutate(
      {
        templateId,
        teacherId,
        reason: reason.trim(),
        expiresAt: expiresDate === '' ? null : dateInputToIso(expiresDate),
      },
      {
        onSuccess: (ids) => {
          setAppliedCount(ids === null ? 0 : ids.length)
          setReason('')
          setExpiresDate('')
        },
      },
    )
  }

  return (
    <div className="border-t border-border pt-4">
      <h4 className="font-semibold text-[15px] mb-3">
        {t('platformAdmin.templateApplyTitle')}
      </h4>
      {templatesQ.isPending ? (
        <LoadingState />
      ) : templatesQ.isError ? (
        <p className="text-muted type-secondary">
          {t('platformAdmin.sectionLoadError')}
        </p>
      ) : !templatesQ.data ? (
        <p className="text-muted type-secondary">
          {t('platformAdmin.comingSoonHint')}
        </p>
      ) : templates.length === 0 ? (
        <p className="text-muted type-secondary">
          {t('platformAdmin.templateApplyEmpty')}
        </p>
      ) : (
        <div className="space-y-3">
          <Field label={t('platformAdmin.templateApplyLabel')}>
            <Select
              value={templateId}
              onChange={(e) => {
                setTemplateId(e.target.value)
                setAppliedCount(null)
              }}
            >
              <option value="">
                {t('platformAdmin.templateApplySelectPlaceholder')}
              </option>
              {templates.map((tpl) => (
                <option key={tpl.id} value={tpl.id}>
                  {tpl.name}
                </option>
              ))}
            </Select>
          </Field>
          {selected && (
            <p className="text-muted type-secondary mb-0">
              {selected.description !== '' ? selected.description : tplEntriesSummary(selected)}
            </p>
          )}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <Field
              label={t('platformAdmin.templateApplyReasonLabel')}
              error={reasonError}
            >
              <TextInput
                value={reason}
                onChange={(e) => setReason(e.target.value)}
              />
            </Field>
            <Field label={t('platformAdmin.templateApplyExpiresLabel')}>
              <TextInput
                type="date"
                value={expiresDate}
                onChange={(e) => setExpiresDate(e.target.value)}
              />
            </Field>
          </div>
          {applyM.isError && (
            <FormError message={t('platformAdmin.actionError')} />
          )}
          {appliedCount !== null && (
            <p className="text-[14px] font-semibold mb-0">
              {t('platformAdmin.templateApplied')} ({appliedCount})
            </p>
          )}
          <Button
            size="sm"
            disabled={applyM.isPending || templateId === ''}
            onClick={submit}
          >
            {t('platformAdmin.templateApply')}
          </Button>
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// تصدير/استيراد مركز كامل (0117): التصدير بنفس ملفات CSV التي
// يبنيها المدرس لنفسه (تشكيل settings/apiExport) من لقطة
// platform_centre_export الموثّقة خادمياً، والاستيراد بنفس محرك
// الملفات (تحليل/تصنيف/بناء صفوف students/import) عبر نقطة دخول
// الأدمن الموثّقة. الجلب عند طلب المدير صراحة لأن النداء نفسه
// يُسجَّل في سجل التدقيق. قبل تطبيق 0117: حالة «قريباً» مصممة.
// ---------------------------------------------------------------------------

function CentreExcelBlock({ teacherId }: { teacherId: string }) {
  const [loadRequested, setLoadRequested] = useState(false)
  const exportQ = useCentreExport(teacherId, loadRequested)
  const invalidate = useInvalidatePanel()
  const data = exportQ.data

  const fileInputRef = useRef<HTMLInputElement>(null)
  const [groupId, setGroupId] = useState('')
  const [parsed, setParsed] = useState<ParsedFile | null>(null)
  const [mapping, setMapping] = useState<(ImportField | null)[]>([])
  const [parsing, setParsing] = useState(false)
  const [parseError, setParseError] = useState<string | null>(null)
  const [running, setRunning] = useState(false)
  const [runError, setRunError] = useState<string | null>(null)
  const [result, setResult] = useState<FileImportResult | null>(null)

  const classified = useMemo<ClassifiedRow[]>(() => {
    if (!parsed || !data) return []
    const rows = rowsToStudents(parsed.rawRows, mapping)
    return classifyRows(
      rows,
      data.students.map((s) => ({
        name: String(s.name ?? ''),
        public_code: String(s.public_code ?? ''),
        phone: typeof s.phone === 'string' ? s.phone : null,
      })),
    )
  }, [parsed, mapping, data])

  const counts = useMemo(
    () => ({
      ready: classified.filter((c) => c.status === 'ready').length,
      duplicates: classified.filter((c) => c.status === 'duplicate').length,
      errors: classified.filter((c) => c.status === 'error').length,
    }),
    [classified],
  )
  const hasNameColumn = mapping.includes('name')

  const onFileChosen = async (file: File | undefined) => {
    if (!file) return
    setParsing(true)
    setParseError(null)
    setResult(null)
    setRunError(null)
    try {
      const next = await parseStudentFile(file)
      setParsed(next)
      setMapping(autoMapHeaders(next.headers))
    } catch (err) {
      // رسائل parseStudentFile مصممة ومترجمة أصلاً (students) —
      // تُعرض كما هي، وأي شيء آخر يتحول للرسالة العامة المصممة.
      setParsed(null)
      setParseError(
        displayErrorMessage(err, t('platformAdmin.centreExcelError')),
      )
    } finally {
      setParsing(false)
    }
  }

  const doImport = async () => {
    setRunning(true)
    setRunError(null)
    setResult(null)
    try {
      const items = classified.map((c) => ({
        classified: c,
        includeDuplicate: false,
      }))
      const res = await importStudentsFromFile(
        teacherId,
        items,
        groupId || null,
        importStudentsBulkAdmin,
      )
      setResult(res)
      // تحديث عدّادات اللوحة ولقطة المركز (الطلاب الجدد داخلها)
      invalidate()
    } catch (err) {
      setRunError(
        err instanceof CentreImportUnavailableError
          ? t('platformAdmin.centreExcelComingSoon')
          : t('platformAdmin.centreExcelError'),
      )
    } finally {
      setRunning(false)
    }
  }

  const downloadKind = (kind: CsvKind) => {
    if (!data) return
    const file = buildCentreCsv(data, kind)
    downloadTextFile(file.filename, file.content, 'text/csv;charset=utf-8')
  }

  return (
    <div className="border-t border-border pt-4">
      <h4 className="font-semibold text-[15px] mb-1">
        {t('platformAdmin.centreExcelTitle')}
      </h4>
      <p className="text-muted type-secondary mb-3">
        {t('platformAdmin.centreExcelIntro')}
      </p>
      {!loadRequested ? (
        <Button size="sm" onClick={() => setLoadRequested(true)}>
          {t('platformAdmin.centreExcelLoad')}
        </Button>
      ) : exportQ.isPending ? (
        <LoadingState />
      ) : exportQ.isError ? (
        <div className="space-y-2">
          <p className="text-muted type-secondary mb-0">
            {t('platformAdmin.sectionLoadError')}
          </p>
          <Button size="sm" variant="soft" onClick={() => void exportQ.refetch()}>
            {t('platformAdmin.centreExcelLoad')}
          </Button>
        </div>
      ) : !data ? (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.centreExcelComingSoon')}
        </p>
      ) : (
        <div className="space-y-5">
          <div>
            <div className="text-muted text-[12.5px] mb-1">
              {t('platformAdmin.centreExcelExportTitle')}
            </div>
            <div>
              {CSV_KINDS.map((item) => (
                <div
                  key={item.kind}
                  className="flex items-center gap-3 py-2 border-b border-border last:border-b-0"
                >
                  <span className="flex-1 min-w-0">
                    <span className="block font-semibold text-[14px]">
                      {item.label}
                    </span>
                    <span className="block text-muted text-[12px]">
                      {t('platformAdmin.centreExcelRows', {
                        count: centreExportCounts(data)[item.kind],
                      })}
                    </span>
                  </span>
                  <Button
                    size="sm"
                    variant="soft"
                    disabled={centreExportCounts(data)[item.kind] === 0}
                    onClick={() => downloadKind(item.kind)}
                  >
                    {t('platformAdmin.centreExcelDownload')}
                  </Button>
                </div>
              ))}
            </div>
          </div>

          <div>
            <div className="text-muted text-[12.5px] mb-1">
              {t('platformAdmin.centreExcelImportTitle')}
            </div>
            <p className="text-muted type-secondary mb-3">
              {t('platformAdmin.centreExcelImportIntro')}
            </p>
            <div className="space-y-3">
              <Field label={t('platformAdmin.centreExcelGroupLabel')}>
                <Select
                  value={groupId}
                  onChange={(e) => setGroupId(e.target.value)}
                >
                  <option value="">
                    {t('platformAdmin.centreExcelNoGroup')}
                  </option>
                  {data.groups.map((g) => (
                    <option key={g.id} value={g.id}>
                      {g.name}
                    </option>
                  ))}
                </Select>
              </Field>
              <div>
                <Button
                  size="sm"
                  disabled={parsing}
                  onClick={() => fileInputRef.current?.click()}
                >
                  {t('platformAdmin.excelChooseFile')}
                </Button>
                <input
                  ref={fileInputRef}
                  type="file"
                  accept=".xlsx,.csv"
                  className="hidden"
                  aria-hidden="true"
                  tabIndex={-1}
                  onChange={(e) => {
                    void onFileChosen(e.target.files?.[0])
                    e.target.value = ''
                  }}
                />
              </div>
              {parsed && (
                <p className="text-muted type-secondary mb-0">
                  {t('platformAdmin.excelFileChosen', {
                    name: parsed.fileName,
                    rows: parsed.rawRows.length,
                  })}
                </p>
              )}
              {parseError && <FormError message={parseError} />}
              {parsed && !hasNameColumn && (
                <FormError message={t('students.importNoNameColumnError')} />
              )}
              {parsed && hasNameColumn && (
                <>
                  <p className="type-secondary mb-0">
                    {t('platformAdmin.centreExcelPreview', {
                      ready: counts.ready,
                      duplicates: counts.duplicates,
                      errors: counts.errors,
                    })}
                  </p>
                  <Button
                    size="sm"
                    disabled={running || counts.ready === 0}
                    onClick={() => void doImport()}
                  >
                    {running
                      ? t('platformAdmin.excelImporting')
                      : t('platformAdmin.centreExcelRun')}
                  </Button>
                  {counts.ready === 0 && (
                    <p className="text-muted type-secondary mb-0">
                      {t('platformAdmin.centreExcelNoReady')}
                    </p>
                  )}
                </>
              )}
              {runError && <FormError message={runError} />}
              {result && (
                <div className="bg-soft rounded-xl px-3 py-2 space-y-1">
                  <p className="type-secondary mb-0">
                    {t('platformAdmin.centreExcelSummaryCreated', {
                      count: result.created,
                    })}
                    {' — '}
                    {t('platformAdmin.centreExcelSummarySkipped', {
                      count: result.skipped,
                    })}
                    {' — '}
                    {t('platformAdmin.centreExcelSummaryFailed', {
                      count: result.failed,
                    })}
                    {groupId
                      ? ` — ${t('platformAdmin.centreExcelSummaryEnrolled', { count: result.enrolled })}`
                      : ''}
                  </p>
                  {result.errors.slice(0, 5).map((line) => (
                    <p key={line} className="text-muted text-[12.5px] mb-0">
                      {line}
                    </p>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  )
}

/** ملخص إدخالات القالب للعرض: أسماء المفاتيح مفصولة بفاصلة عربية */
function tplEntriesSummary(tpl: {
  entitlements: {
    features: Partial<Record<string, boolean>>
    limits: Partial<Record<string, number | null>>
    settings: Partial<Record<string, string>>
  }
}): string {
  const parts: string[] = []
  for (const key of Object.keys(tpl.entitlements.features)) {
    parts.push(overrideKeyLabel('feature', key))
  }
  for (const key of Object.keys(tpl.entitlements.limits)) {
    parts.push(overrideKeyLabel('limit', key))
  }
  for (const key of Object.keys(tpl.entitlements.settings)) {
    parts.push(overrideKeyLabel('setting', key))
  }
  return parts.join(t('format.daysSeparator'))
}
