import { Link } from 'react-router-dom'
import { Card } from '../../components/ui/Card'
import { t } from '../../i18n'
import { getLocale } from '../../i18n/locale'

/**
 * صفحة سياسة الخصوصية (مسار عام بلا تسجيل دخول — /privacy).
 *
 * المصدر: سلوك التطبيق نفسه وقت الكتابة، مش نص عام:
 *  - الحقول المخزنة مأخوذة من مخطط قاعدة البيانات (teachers, students,
 *    guardians, groups, sessions, attendance, enrollments, invoices,
 *    payments, assessments, activity_log, web_vitals, push_subscriptions).
 *  - مين بيشوف إيه: المدرس المالك، المساعدون بصلاحيات يحددها المدرس،
 *    ولي الأمر/الطالب عبر رمز بوابة مؤقت، وإدارة المنصة للدعم.
 *  - الحذف: حذف ناعم ٣٠ يوم ثم مسح نهائي (نص إعدادات الحذف نفسه).
 *  - التصدير: تصدير CSV موجود فعلاً في الإعدادات.
 *  - مفيش معالجة بطاقات: المدفوعات يسجّلها المدرس يدوياً.
 *
 * المالك وافق على النص في ١١ ديسمبر ٢٠٢٦ — الصفحة منشورة كسياسة رسمية.
 * النص كله في القاموس (legal.privacy) لأن بوابة i18n تمنع نصاً ظاهراً هنا.
 */

const CONTACT = 'mister.teachers.app@gmail.com'

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="mb-5">
      <h2 className="type-section m-0 mb-2">{title}</h2>
      <div className="text-[14px] leading-7 text-text space-y-2">{children}</div>
    </section>
  )
}

function Bullets({ items }: { items: React.ReactNode[] }) {
  return (
    <ul className="list-disc pr-5 pl-0 m-0 space-y-1">
      {items.map((i, idx) => (
        <li key={idx}>{i}</li>
      ))}
    </ul>
  )
}

function PrivacyBody() {
  const ar = getLocale() !== 'en'
  return (
    <div dir={ar ? undefined : 'ltr'} className={ar ? undefined : 'text-left'}>
      <Section title={t('legal.privacy.s1t')}>
        <p className="m-0">{t('legal.privacy.s1p')}</p>
        <Bullets
          items={[
            t('legal.privacy.s1b1'),
            t('legal.privacy.s1b2'),
            t('legal.privacy.s1b3'),
            t('legal.privacy.s1b4'),
          ]}
        />
        <p className="m-0">{t('legal.privacy.s1p2')}</p>
      </Section>
      <Section title={t('legal.privacy.s2t')}>
        <Bullets
          items={[
            t('legal.privacy.s2b1'),
            t('legal.privacy.s2b2'),
            t('legal.privacy.s2b3'),
            t('legal.privacy.s2b4'),
            t('legal.privacy.s2b5'),
          ]}
        />
        <p className="m-0">{t('legal.privacy.s2p')}</p>
      </Section>
      <Section title={t('legal.privacy.s3t')}>
        <Bullets
          items={[
            t('legal.privacy.s3b1'),
            t('legal.privacy.s3b2'),
            t('legal.privacy.s3b3'),
            t('legal.privacy.s3b4'),
          ]}
        />
        <p className="m-0">{t('legal.privacy.s3p')}</p>
      </Section>
      <Section title={t('legal.privacy.s4t')}>
        <Bullets
          items={[
            t('legal.privacy.s4b1'),
            t('legal.privacy.s4b2'),
            t('legal.privacy.s4b3'),
          ]}
        />
      </Section>
      <Section title={t('legal.privacy.s5t')}>
        <Bullets
          items={[
            t('legal.privacy.s5b1'),
            t('legal.privacy.s5b2'),
            t('legal.privacy.s5b3'),
            <>
              {t('legal.privacy.s5b4')} <span dir="ltr">{CONTACT}</span>.
            </>,
          ]}
        />
      </Section>
      <Section title={t('legal.privacy.s6t')}>
        <p className="m-0">{t('legal.privacy.s6p')}</p>
      </Section>
      <Section title={t('legal.privacy.s7t')}>
        <p className="m-0">{t('legal.privacy.s7p')}</p>
      </Section>
      <Section title={t('legal.privacy.s8t')}>
        <p className="m-0">{t('legal.privacy.s8p')}</p>
      </Section>
      <p className="text-muted text-[13px] m-0">
        {t('legal.privacy.contactLabel')} <span dir="ltr">{CONTACT}</span>{' '}
        {t('legal.privacy.updated')}
      </p>
    </div>
  )
}

export function PrivacyPage() {
  return (
    <div className="min-h-screen bg-bg text-text">
      <div className="mx-auto w-full max-w-[760px] px-4 py-10">
        <h1 className="type-screen m-0 mb-1">{t('legal.privacy.title')}</h1>
        <p className="text-muted text-[13.5px] mt-1 mb-5">{t('legal.privacy.subtitle')}</p>
        <Card>
          <PrivacyBody />
        </Card>
        <p className="text-center mt-5 mb-0">
          <Link to="/login" className="text-primary font-bold text-[14px]">
            {t('legal.privacy.back')}
          </Link>
        </p>
      </div>
    </div>
  )
}
