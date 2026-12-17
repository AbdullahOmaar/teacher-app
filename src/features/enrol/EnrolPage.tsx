import { useEffect, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import {
  CalendarCheck2,
  CheckCircle2,
  Clock,
  GraduationCap,
  Link2Off,
  Send,
  Users,
} from 'lucide-react'
import { normalizeGuardianPhone, type CountryCode } from '../../lib/guardianPhone'
import { Card } from '../../components/ui/Card'
import { Button } from '../../components/ui/Button'
import { SkeletonCards } from '../../components/ui/states'
import { Field, FormError, Select, TextArea, TextInput } from '../../components/ui/form'
import type { IconComponent } from '../../components/ui/EmptyState'
import { daysLabel, formatTime12 } from '../../lib/format'
import { cleanText, stripHtmlTags } from '../../lib/text'
import { PublicPageShell } from '../../components/PublicPageShell'
import { GuardianPhoneField } from '../../components/ui/GuardianPhoneField'
import { t } from '../../i18n'
import {
  enrolErrorInfo,
  fetchEnrolPage,
  fetchEnrolPageByProfile,
  submitBooking,
  submitBookingByProfile,
  type EnrolBrand,
} from './api'

/**
 * صفحة الحجز/التسجيل العامة — Phase 5 خطوة 2 (migration ‏0019).
 *
 * صفحة عامة بلا جلسة وبلا AppShell: /book?t=<rawToken> والسنتر يُعرَف
 * من التوكن وحده. كل القراءة والكتابة عبر دالتي RPC مقيدتي الحقول
 * بالـ anon key (enrolment_page_by_token / enrolment_submit_by_token) —
 * لا وصول مباشر لأي جدول. الصفحة تعرض هوية السنتر البيضاء ومجموعاته
 * النشطة فقط، والإرسال يهبط طلباً في قائمة انتظار المجموعة بمصدر
 * «صفحة الحجز» ليراجعه المدرس ويقبله من واجهة المجموعة.
 *
 * اعتماد بديل (0074 — 3A-929): /book?p=<slug> من زر الحجز في صفحة
 * المدرّس الشخصية ‎/t/:slug‎ — دالتا by_profile بنفس الحاكم والحدود.
 */

function EnrolShell({
  children,
  brand,
}: {
  children: React.ReactNode
  brand?: EnrolBrand | null
}) {
  // (COD-5: الصدفة نفسها مشتركة في PublicPageShell — الفروق المحفوظة
  // هنا: أيقونة السقوط GraduationCap وعنوان/Subtitle التسجيل، بلا دُفّي.)
  return (
    <PublicPageShell
      brand={brand}
      logoAlt={t('enrol.pageLogoAlt')}
      fallbackTitle={t('enrol.pageShellFallbackTitle')}
      subtitle={brand?.name ? t('enrol.pageShellSubtitle') : null}
      FallbackIcon={GraduationCap}
    >
      {children}
    </PublicPageShell>
  )
}

function EnrolMessage({
  icon: Icon,
  title,
  hint,
  brand,
}: {
  icon: IconComponent
  title: string
  hint: string
  brand?: EnrolBrand | null
}) {
  return (
    <EnrolShell brand={brand}>
      <Card className="text-center py-8 rise-in">
        <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
          <Icon size={28} />
        </div>
        <div className="type-section mb-1">{title}</div>
        <p className="text-muted type-secondary mb-0">{hint}</p>
      </Card>
    </EnrolShell>
  )
}

export function EnrolPage() {
  const [params] = useSearchParams()
  const token = params.get('t') ?? params.get('token') ?? ''
  // اعتماد بديل (0074): سلاج الصفحة الشخصية العامة ‎?p=<slug>‎ — من زر
  // الحجز في ‎/t/:slug‎؛ الحاكم والحدود نفسها عبر دالتي by_profile.
  const profileSlug = params.get('p') ?? ''
  const credential = token || profileSlug

  const pageQ = useQuery({
    queryKey: ['enrol-page', token ? `t:${token}` : `p:${profileSlug}`],
    enabled: Boolean(credential),
    queryFn: () =>
      token ? fetchEnrolPage(token) : fetchEnrolPageByProfile(profileSlug),
    retry: false,
  })

  const [studentName, setStudentName] = useState('')
  const [guardianPhone, setGuardianPhone] = useState('')
  // (2026-12-18): كود الدولة على صفحة الحجز — نفس منتقي نموذج الطالب
  // (بالكود والبحث). قبل كده الصفحة كانت بتطبيع الرقم بمصر بس، فأي رقم
  // أجنبي كان بيترفض برسالة «كود الدولة» من غير أي حقل ليه.
  const [guardianCountry, setGuardianCountry] = useState<CountryCode>('20')
  const [groupId, setGroupId] = useState('')
  const [wantsTrial, setWantsTrial] = useState(false)
  const [note, setNote] = useState('')
  const [website, setWebsite] = useState('') // honeypot — يبقى فارغاً من البشر
  // أخطاء على مستوى الحقل نفسه (ملاحظة مالك 2026-11-28): خطأ الرقم يظهر
  // تحت خانة الرقم باسمها، لا رسالة نموذج عامة. FormError يبقى لأخطاء
  // الخادم التي لا ترتبط بحقل بعينه فقط.
  const [fieldErrors, setFieldErrors] = useState<{
    name?: string
    phone?: string
    group?: string
  }>({})
  const [formError, setFormError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [done, setDone] = useState(false)

  // رابط مجموعة مخصص (بند المالك 29): ‎?g=<groupId>‎ بيظبّط المجموعة
  // ويقفل حقلها — الرابط وصّل لاستمارة المجموعة دي مباشرة. معرّف مش
  // موجود في قائمة الصفحة (مؤرشفة/غريبة) بيُتجاهل ويفضل التدفق العادي،
  // والخادم بيتحقق من المجموعة عند الإرسال كالمعتاد في كل الأحوال.
  const groupParam = params.get('g') ?? ''
  const lockedGroupId =
    groupParam && pageQ.data
      ? (pageQ.data.groups.find((g) => g.id === groupParam)?.id ?? '')
      : ''
  useEffect(() => {
    if (lockedGroupId) setGroupId(lockedGroupId)
  }, [lockedGroupId])

  if (!credential) {
    return (
      <EnrolMessage
        icon={Link2Off}
        title={t('enrol.pageInvalidLinkTitle')}
        hint={t('enrol.pageInvalidLinkHint')}
      />
    )
  }

  if (pageQ.isPending) {
    return (
      <EnrolShell>
        <SkeletonCards cards={2} />
      </EnrolShell>
    )
  }

  if (pageQ.isError || !pageQ.data) {
    const info = enrolErrorInfo(pageQ.error)
    return <EnrolMessage icon={Link2Off} title={info.title} hint={info.hint} />
  }

  const { brand, groups } = pageQ.data

  if (done) {
    return (
      <EnrolShell brand={brand}>
        <Card className="text-center py-8 rise-in">
          <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-ok/10 text-ok flex items-center justify-center">
            <CheckCircle2 size={28} />
          </div>
          <div className="type-section mb-1">{t('enrol.pageDoneTitle')}</div>
          <p className="text-muted type-secondary mb-0">
            {t('enrol.pageDoneThanks')}{brand.name ? t('enrol.pageDoneArrived', { name: brand.name }) : ''}{t('enrol.pageDoneBody')}
          </p>
        </Card>
      </EnrolShell>
    )
  }

  if (groups.length === 0) {
    return (
      <EnrolMessage
        icon={Users}
        brand={brand}
        title={t('enrol.pageNoGroupsTitle')}
        hint={t('enrol.pageNoGroupsHint')}
      />
    )
  }

  const clearFieldError = (key: 'name' | 'phone' | 'group') =>
    setFieldErrors((prev) => (prev[key] ? { ...prev, [key]: undefined } : prev))

  const onSubmit = async () => {
    setFormError(null)
    // تحقق الحقول دفعة واحدة — كل خطأ على حقله نفسه (ملاحظة مالك
    // 2026-11-28)، فولي الأمر يرى كل ما يحتاج إصلاحه مرة واحدة.
    const errors: typeof fieldErrors = {}
    // (D6): اسم الطالب يُنزع وسومه ويُنظَّف هنا أيضاً — ده المدخل العام
    // الوحيد خارج normalizeStudentInput (قبول الانتظار يمرّ به أصلاً).
    const name = cleanText(stripHtmlTags(studentName))
    if (name.length < 3) errors.name = t('enrol.pageNameError')
    const phone = normalizeGuardianPhone(guardianPhone, guardianCountry)
    if (!phone) errors.phone = t('students.formGuardianPhoneError')
    if (!groupId) errors.group = t('enrol.pageGroupError')
    setFieldErrors(errors)
    if (errors.name || !phone || errors.group) return
    setSubmitting(true)
    try {
      const input = {
        studentName: name,
        guardianPhone: phone,
        groupId,
        wantsTrial,
        note: note.trim() === '' ? null : note.trim(),
        honeypot: website,
      }
      if (token) {
        await submitBooking(token, input)
      } else {
        await submitBookingByProfile(profileSlug, input)
      }
      setDone(true)
    } catch (e) {
      // رفض خادمي مرتبط بحقل (سباق تحقق/حالة تغيّرت) يرجع لحقله نفسه؛
      // ما عداه يبقى خطأ نموذج عاماً مهذباً كما كان.
      const msg = e instanceof Error ? e.message : String(e ?? '')
      if (msg.includes('invalid phone')) {
        setFieldErrors({ phone: t('students.formGuardianPhoneError') })
      } else if (msg.includes('invalid group')) {
        setFieldErrors({ group: t('enrol.pageGroupError') })
      } else if (msg.includes('invalid name')) {
        setFieldErrors({ name: t('enrol.pageNameError') })
      } else {
        const info = enrolErrorInfo(e)
        setFormError(`${info.title} — ${info.hint}`)
      }
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <EnrolShell brand={brand}>
      <Card className="rise-in">
        <div className="flex items-center gap-2 mb-1">
          <CalendarCheck2 size={22} className="text-primary" />
          <h1 className="type-section mt-0 mb-0">{t('enrol.pageFormTitle')}</h1>
        </div>
        <p className="text-muted type-secondary mt-0">
          {t('enrol.pageFormIntro')}
        </p>

        <Field label={t('enrol.pageStudentNameLabel')} error={fieldErrors.name}>
          <TextInput
            value={studentName}
            onChange={(e) => {
              setStudentName(e.target.value)
              clearFieldError('name')
            }}
            placeholder={t('enrol.pageStudentNamePlaceholder')}
            autoComplete="name"
            aria-invalid={fieldErrors.name ? true : undefined}
          />
        </Field>

        <GuardianPhoneField
          label={t('enrol.pageGuardianPhoneLabel')}
          value={guardianPhone}
          country={guardianCountry}
          onChange={(v) => {
            setGuardianPhone(v)
            clearFieldError('phone')
          }}
          onCountryChange={setGuardianCountry}
          error={fieldErrors.phone}
        />

        <Field label={t('enrol.pageGroupLabel')} error={fieldErrors.group}>
          <Select
            value={groupId}
            disabled={Boolean(lockedGroupId)}
            onChange={(e) => {
              setGroupId(e.target.value)
              clearFieldError('group')
            }}
            aria-invalid={fieldErrors.group ? true : undefined}
          >
            <option value="">{t('enrol.pageGroupPlaceholder')}</option>
            {groups.map((g) => (
              <option key={g.id} value={g.id}>
                {t('enrol.pageGroupOption', { name: g.name, days: daysLabel(g.days), time: formatTime12(g.start_time) })}
              </option>
            ))}
          </Select>
        </Field>

        {lockedGroupId && (
          <p className="text-muted text-[13px] -mt-1 mb-3">{t('enrol.pageGroupLockedNote')}</p>
        )}

        {groupId && (
          <p className="text-muted text-[13.5px] -mt-1 mb-3 flex items-center gap-1.5">
            <Clock size={15} className="shrink-0" />
            {(() => {
              const g = groups.find((x) => x.id === groupId)
              return g
                ? t('enrol.pageGroupSchedule', { days: daysLabel(g.days), time: formatTime12(g.start_time), duration: g.duration_minutes })
                : ''
            })()}
          </p>
        )}

        <label className="flex items-center gap-2.5 mb-3 cursor-pointer min-h-[48px]">
          <input
            type="checkbox"
            checked={wantsTrial}
            onChange={(e) => setWantsTrial(e.target.checked)}
            className="w-5 h-5 accent-primary"
          />
          <span className="text-[15px] font-semibold">{t('enrol.pageTrialLabel')}</span>
        </label>

        <Field label={t('enrol.pageNoteLabel')}>
          <TextArea
            value={note}
            onChange={(e) => setNote(e.target.value)}
            placeholder={t('enrol.pageNotePlaceholder')}
            maxLength={500}
          />
        </Field>

        {/* honeypot: حقل مخفي بصرياً بنمط visually-hidden (بلا إزاحات سالبة —
            الإزاحة خارج الشاشة توسّع عرض الصفحة أفقياً خصوصاً في RTL).
            تعبئته تعني بوت، والخادم يسقطه صامتاً */}
        <div
          aria-hidden="true"
          style={{
            position: 'absolute',
            width: 1,
            height: 1,
            overflow: 'hidden',
            clipPath: 'inset(50%)',
            whiteSpace: 'nowrap',
          }}
        >
          <label>
            {t('enrol.pageHoneypotLabel')}
            <input
              type="text"
              name="website"
              tabIndex={-1}
              autoComplete="off"
              value={website}
              onChange={(e) => setWebsite(e.target.value)}
            />
          </label>
        </div>

        {formError && <FormError message={formError} />}
        <Button full onClick={() => void onSubmit()} disabled={submitting}>
          <Send size={18} />
          {submitting ? t('enrol.pageSubmitting') : t('enrol.pageSubmitAction')}
        </Button>
        <p className="text-muted text-[12.5px] text-center mb-0 mt-3">
          {t('enrol.pagePrivacyNote')}
        </p>
      </Card>
    </EnrolShell>
  )
}
