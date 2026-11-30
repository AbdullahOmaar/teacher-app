import { useState } from 'react'
import { t } from '../../../i18n'
import { Button } from '../../../components/ui/Button'
import { Card } from '../../../components/ui/Card'
import {
  Chip,
  ChipRow,
  Field,
  FormError,
  TextInput,
} from '../../../components/ui/form'
import { PanelSection } from '../PanelSection'
import { panelSectionState } from '../panel'
import {
  featureStateLabel,
  limitKeyLabel,
  pageFeatureKeyLabel,
  planLabel,
} from '../labels'
import type { LimitKey } from '../entitlements'
import type { PlanLimits } from '../subscription'
import {
  useFeatureStatesAdmin,
  usePlans,
  useSetFeatureState,
  useSetPlanFeatures,
  useSetPlanLimits,
} from '../hooks'
import {
  FEATURE_STATE_VALUES,
  PAGE_FEATURE_KEYS,
  buildPlanFeaturesPayload,
  diffFeatureStates,
  featureStateDraft,
  globalFeatureStateDraft,
  type FeatureStateDraft,
  type FeatureStateValue,
  type GlobalFeatureState,
  type PageFeatureKey,
  type PlanDefinition,
} from '../plans'

/**
 * صفحة «الخطط والفيتشرز» (0100 — مسار ب): كتالوج الخطط من جهة
 * التعريف لا الاشتراك الفردي — الأدمن يضبط حالة كل فيتشر في كل
 * باقة (شغالة / مقفولة بالباقة / مخفية عن الباقة) وحدود الباقة،
 * والحالات العامة التي تسري على الجميع، وكل حفظ بسبب إلزامي عبر
 * RPCs 0100 الموثّقة في سجل التدقيق. قبل تطبيق 0100 تعرض الصفحة
 * «قريباً» المصممة بقاعدة الأقسام — لا خطأ خام أبداً. تعيين باقة
 * مدرس بعينه يبقى في مدير مساحة العمل (PlanBlock) كما هو، وصفحة
 * اشتراكات دفعة الأدمن 2 (مدفوعات/أكواد) جانب مال فردي منفصل —
 * المشترك بين الصفحتين قراءات بس (تسميات/شارة/سجل تدقيق).
 */
export function PlansPage() {
  const plansQ = usePlans(true)
  const statesQ = useFeatureStatesAdmin(true)

  return (
    <div className="space-y-8">
      <PanelSection
        title={t('platformAdmin.plansTitle')}
        state={panelSectionState({
          pending: plansQ.isPending,
          failed: plansQ.isError,
          missing: plansQ.data === null,
        })}
        onRetry={() => void plansQ.refetch()}
      >
        {plansQ.data && <PlansCatalog plans={plansQ.data} />}
      </PanelSection>

      <PanelSection
        title={t('platformAdmin.globalStatesTitle')}
        state={panelSectionState({
          pending: statesQ.isPending,
          failed: statesQ.isError,
          missing: statesQ.data === null,
        })}
        onRetry={() => void statesQ.refetch()}
      >
        {statesQ.data && (
          <GlobalStatesEditor
            // إعادة تركيب عند تغيّر محتوى الصفوف فعلياً بس — تحديث
            // خلفي بنفس المحتوى لا يبتلع مسودة الأدمن منتصف تحريره.
            key={statesQ.data
              .map((r) => `${r.featureKey}:${r.state}:${r.updatedAt}`)
              .join('|')}
            rows={statesQ.data}
          />
        )}
      </PanelSection>
    </div>
  )
}

// ---------------------------------------------------------------------------
// كتالوج الخطط — اختيار باقة + محرّرا حالاتها وحدودها
// ---------------------------------------------------------------------------

function PlansCatalog({ plans }: { plans: PlanDefinition[] }) {
  const [selectedSlug, setSelectedSlug] = useState<string>(
    plans[0]?.slug ?? '',
  )
  const selected =
    plans.find((p) => p.slug === selectedSlug) ?? plans[0] ?? null

  return (
    <div className="space-y-4">
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.plansIntro')}
      </p>
      <ChipRow>
        {plans.map((plan) => (
          <Chip
            key={plan.slug}
            active={selected?.slug === plan.slug}
            onClick={() => setSelectedSlug(plan.slug)}
          >
            {planLabel(plan.slug)}
          </Chip>
        ))}
      </ChipRow>

      {selected && (
        <div className="space-y-6">
          <p className="text-muted type-secondary mb-0">
            {selected.subscribers === null
              ? t('platformAdmin.planSubscribersUnknown')
              : t('platformAdmin.planSubscribersCount', {
                  count: selected.subscribers,
                })}
          </p>
          <PlanFeaturesEditor key={`f-${selected.slug}`} plan={selected} />
          <PlanLimitsEditor key={`l-${selected.slug}`} plan={selected} />
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// تحكّم الحالة الثلاثية + مصفوفة المفاتيح (مشتركة بين المحرّرين)
// ---------------------------------------------------------------------------

function FeatureStateControl({
  value,
  onChange,
  disabled,
  ariaLabel,
}: {
  value: FeatureStateValue
  onChange: (next: FeatureStateValue) => void
  disabled: boolean
  ariaLabel: string
}) {
  return (
    <div
      className="flex rounded-full border border-border bg-soft p-0.5"
      role="group"
      aria-label={ariaLabel}
    >
      {FEATURE_STATE_VALUES.map((state) => (
        <button
          key={state}
          type="button"
          disabled={disabled}
          aria-pressed={value === state}
          onClick={() => onChange(state)}
          className={`flex-1 whitespace-nowrap rounded-full px-2.5 py-1.5 text-[13px] font-semibold ${
            value === state ? 'bg-primary text-on-primary' : 'text-muted'
          }`}
        >
          {featureStateLabel(state)}
        </button>
      ))}
    </div>
  )
}

function FeatureStateMatrix({
  draft,
  onChange,
  disabled,
}: {
  draft: FeatureStateDraft
  onChange: (key: PageFeatureKey, state: FeatureStateValue) => void
  disabled: boolean
}) {
  return (
    <ul className="divide-y divide-border">
      {PAGE_FEATURE_KEYS.map((key) => (
        <li
          key={key}
          className="flex flex-col gap-2 py-2.5 sm:flex-row sm:items-center sm:justify-between"
        >
          <span className="text-[14px] font-semibold">
            {pageFeatureKeyLabel(key)}
          </span>
          <div className="shrink-0 sm:w-80">
            <FeatureStateControl
              value={draft[key]}
              onChange={(next) => onChange(key, next)}
              disabled={disabled}
              ariaLabel={pageFeatureKeyLabel(key)}
            />
          </div>
        </li>
      ))}
    </ul>
  )
}

function draftsEqual(a: FeatureStateDraft, b: FeatureStateDraft): boolean {
  return PAGE_FEATURE_KEYS.every((key) => a[key] === b[key])
}

// ---------------------------------------------------------------------------
// محرّر حالات فيتشرز الباقة — حفظ كامل الخريطة بسبب إلزامي
// ---------------------------------------------------------------------------

function PlanFeaturesEditor({ plan }: { plan: PlanDefinition }) {
  const setM = useSetPlanFeatures()
  const [snapshot, setSnapshot] = useState<FeatureStateDraft>(() =>
    featureStateDraft(plan.features),
  )
  const [draft, setDraft] = useState<FeatureStateDraft>(snapshot)
  const [reason, setReason] = useState('')
  const [reasonError, setReasonError] = useState<string | null>(null)
  const [saved, setSaved] = useState(false)

  const dirty = !draftsEqual(draft, snapshot)

  function submit() {
    setReasonError(null)
    if (reason.trim() === '') {
      setReasonError(t('platformAdmin.planReasonRequired'))
      return
    }
    setM.mutate(
      {
        planSlug: plan.slug,
        features: buildPlanFeaturesPayload(draft),
        reason: reason.trim(),
      },
      {
        onSuccess: () => {
          setSnapshot(draft)
          setReason('')
          setSaved(true)
        },
      },
    )
  }

  return (
    <Card className="space-y-3">
      <h3 className="font-semibold text-[15px]">
        {t('platformAdmin.planFeaturesTitle')} — {planLabel(plan.slug)}
      </h3>
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.planFeaturesHint')}
      </p>
      <FeatureStateMatrix
        draft={draft}
        disabled={setM.isPending}
        onChange={(key, state) => {
          setDraft((d) => ({ ...d, [key]: state }))
          setSaved(false)
        }}
      />
      <Field
        label={t('platformAdmin.overrideReasonLabel')}
        error={reasonError}
      >
        <TextInput
          value={reason}
          onChange={(e) => setReason(e.target.value)}
        />
      </Field>
      {setM.isError && (
        <FormError message={t('platformAdmin.actionError')} />
      )}
      {saved && !dirty && (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.planEditSaved')}
        </p>
      )}
      <Button
        disabled={!dirty || setM.isPending}
        onClick={submit}
      >
        {t('platformAdmin.planFeaturesSave')}
      </Button>
    </Card>
  )
}

// ---------------------------------------------------------------------------
// محرّر حدود الباقة — خمسة حقول، الفاضي = بلا حد
// ---------------------------------------------------------------------------

const LIMIT_FIELDS: { key: LimitKey; field: keyof PlanLimits }[] = [
  { key: 'max_students', field: 'maxStudents' },
  { key: 'max_messages_month', field: 'maxMessagesMonth' },
  { key: 'max_storage_mb', field: 'maxStorageMb' },
  { key: 'max_team_members', field: 'maxTeamMembers' },
  { key: 'max_ai_messages_month', field: 'maxAiMessagesMonth' },
]

type LimitDraft = Record<keyof PlanLimits, string>

function limitsDraft(limits: PlanLimits): LimitDraft {
  return {
    maxStudents: limits.maxStudents === null ? '' : String(limits.maxStudents),
    maxMessagesMonth:
      limits.maxMessagesMonth === null ? '' : String(limits.maxMessagesMonth),
    maxStorageMb:
      limits.maxStorageMb === null ? '' : String(limits.maxStorageMb),
    maxTeamMembers:
      limits.maxTeamMembers === null ? '' : String(limits.maxTeamMembers),
    maxAiMessagesMonth:
      limits.maxAiMessagesMonth === null
        ? ''
        : String(limits.maxAiMessagesMonth),
  }
}

function PlanLimitsEditor({ plan }: { plan: PlanDefinition }) {
  const setM = useSetPlanLimits()
  const [snapshot, setSnapshot] = useState<LimitDraft>(() =>
    limitsDraft(plan.limits),
  )
  const [draft, setDraft] = useState<LimitDraft>(snapshot)
  const [reason, setReason] = useState('')
  const [reasonError, setReasonError] = useState<string | null>(null)
  const [valueError, setValueError] = useState<string | null>(null)
  const [saved, setSaved] = useState(false)

  const dirty = LIMIT_FIELDS.some(({ field }) => draft[field] !== snapshot[field])

  function submit() {
    setReasonError(null)
    setValueError(null)
    if (reason.trim() === '') {
      setReasonError(t('platformAdmin.planReasonRequired'))
      return
    }
    const limits = {} as PlanLimits
    for (const { field } of LIMIT_FIELDS) {
      const raw = draft[field].trim()
      if (raw === '') {
        limits[field] = null
        continue
      }
      const parsed = Number(raw)
      if (!Number.isInteger(parsed) || parsed < 0) {
        setValueError(t('platformAdmin.overrideValueInvalid'))
        return
      }
      limits[field] = parsed
    }
    setM.mutate(
      { planSlug: plan.slug, limits, reason: reason.trim() },
      {
        onSuccess: () => {
          setSnapshot(draft)
          setReason('')
          setSaved(true)
        },
      },
    )
  }

  return (
    <Card className="space-y-3">
      <h3 className="font-semibold text-[15px]">
        {t('platformAdmin.planLimitsTitle')} — {planLabel(plan.slug)}
      </h3>
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.planLimitsHint')}
      </p>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        {LIMIT_FIELDS.map(({ key, field }) => (
          <Field
            key={key}
            label={limitKeyLabel(key)}
            error={field === 'maxStudents' ? valueError : null}
          >
            <TextInput
              type="number"
              min={0}
              value={draft[field]}
              onChange={(e) => {
                setDraft((d) => ({ ...d, [field]: e.target.value }))
                setSaved(false)
              }}
            />
          </Field>
        ))}
      </div>
      <Field
        label={t('platformAdmin.overrideReasonLabel')}
        error={reasonError}
      >
        <TextInput
          value={reason}
          onChange={(e) => setReason(e.target.value)}
        />
      </Field>
      {setM.isError && (
        <FormError message={t('platformAdmin.actionError')} />
      )}
      {saved && !dirty && (
        <p className="text-muted type-secondary mb-0">
          {t('platformAdmin.planEditSaved')}
        </p>
      )}
      <Button disabled={!dirty || setM.isPending} onClick={submit}>
        {t('platformAdmin.planLimitsSave')}
      </Button>
    </Card>
  )
}

// ---------------------------------------------------------------------------
// محرّر الحالات العامة — الفروق بس تُرسل، كل تغيير بسطر تدقيقه
// ---------------------------------------------------------------------------

function GlobalStatesEditor({ rows }: { rows: GlobalFeatureState[] }) {
  const setM = useSetFeatureState()
  const [snapshot, setSnapshot] = useState<FeatureStateDraft>(() =>
    globalFeatureStateDraft(rows),
  )
  const [draft, setDraft] = useState<FeatureStateDraft>(snapshot)
  const [reason, setReason] = useState('')
  const [reasonError, setReasonError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  const [saveFailed, setSaveFailed] = useState(false)
  const [saved, setSaved] = useState(false)

  const dirty = !draftsEqual(draft, snapshot)

  async function submit() {
    setReasonError(null)
    setSaveFailed(false)
    if (reason.trim() === '') {
      setReasonError(t('platformAdmin.planReasonRequired'))
      return
    }
    const changes = diffFeatureStates(snapshot, draft)
    if (changes.length === 0) return
    setSaving(true)
    try {
      for (const change of changes) {
        await setM.mutateAsync({
          featureKey: change.featureKey,
          state: change.state,
          reason: reason.trim(),
        })
      }
      setSnapshot(draft)
      setReason('')
      setSaved(true)
    } catch {
      // فشل مصمم: ما اتحفظ يبقى بسطور تدقيقه، والباقي يعاد جلبه
      // بإبطال الكاش في الهوك — المسودة تبقى كما هي للمحاولة تاني.
      setSaveFailed(true)
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="space-y-3">
      <p className="text-muted type-secondary mb-0">
        {t('platformAdmin.globalStatesHint')}
      </p>
      <Card className="space-y-3">
        <FeatureStateMatrix
          draft={draft}
          disabled={saving}
          onChange={(key, state) => {
            setDraft((d) => ({ ...d, [key]: state }))
            setSaved(false)
          }}
        />
        <Field
          label={t('platformAdmin.overrideReasonLabel')}
          error={reasonError}
        >
          <TextInput
            value={reason}
            onChange={(e) => setReason(e.target.value)}
          />
        </Field>
        {saveFailed && (
          <FormError message={t('platformAdmin.actionError')} />
        )}
        {saved && !dirty && (
          <p className="text-muted type-secondary mb-0">
            {t('platformAdmin.planEditSaved')}
          </p>
        )}
        <Button
          disabled={!dirty || saving}
          onClick={() => void submit()}
        >
          {t('platformAdmin.globalStatesSave')}
        </Button>
      </Card>
    </div>
  )
}
