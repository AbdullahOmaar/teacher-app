import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { AudioLines, BookMarked, ChartColumn, ChevronLeft, type LucideIcon } from 'lucide-react'
import { t } from '../../i18n'
import { QuranArchScene, QuranSky } from './QuranScene'

/**
 * «الحفظ والقرآن» — جولة تعريفية بملء الشاشة (طلب المالك 2026-12-21):
 * «اعمله ب UI/UX الصورة اللي أنا اخترتها — تابات بيفيجيت بينهم، وصورة
 * بكل الشاشة، وتفاصيل الكلام على كل تاب. اعمل نفس الصورة بالظبط».
 *
 * البنية زي مرجع Layers «Quran App Onboarding»: الخلفية الليلية هي
 * الشاشة نفسها (مش بانل جوه صفحة)، اسم القسم أعلى اليمين/الشمال مع
 * «تخطي» في المقابل، القوس والمشهد في النص، ثم بادج «قريباً» + عنوان
 * التاب ووصفه، نقاط تقدّم (النشطة أطول)، سطر البانل الخافت، وزر pill
 * عريض («يلا نبدأ» ثم «التالي») مع سهم رجوع دايرة في التاني والتالت.
 *
 * التلات تابات = التلات كروت القديمة، ونصوصها من القاموس حرفياً.
 * هوية مستر كما هي: خط IBM Plex Sans Arabic، انحناء 16px، والقشرة
 * (الشريط الجانبي والتوب بار وتاب بار الموبايل) هي قشرة التطبيق.
 */
const STEPS: {
  icon: LucideIcon
  titleKey: 'quran.memorizationTitle' | 'quran.recitationTitle' | 'quran.trackingTitle'
  bodyKey: 'quran.memorizationBody' | 'quran.recitationBody' | 'quran.trackingBody'
}[] = [
  { icon: BookMarked, titleKey: 'quran.memorizationTitle', bodyKey: 'quran.memorizationBody' },
  { icon: AudioLines, titleKey: 'quran.recitationTitle', bodyKey: 'quran.recitationBody' },
  { icon: ChartColumn, titleKey: 'quran.trackingTitle', bodyKey: 'quran.trackingBody' },
]

export function QuranPage() {
  const [step, setStep] = useState(0)
  const navigate = useNavigate()
  const isLast = step === STEPS.length - 1
  const current = STEPS[step]

  return (
    /* المشهد بملء الشاشة (طلب المالك 2026-12-21 «هات باكجراوند على الشاشة
       كلها»): طبقة الخلفية ثابتة على كامل نافذة العرض — تغطي التوب بار
       وتاب بار الموبايل بعد ما بقوا شفافين على المسار ده (.quran-route)،
       فمفيش حواف بيضا ولا بانل محتوى بحواف مدوّرة */
    <div className="quran-scene relative -mx-4 -mt-[14px] -mb-[calc(144px+env(safe-area-inset-bottom,0px))] lg:-mb-10 flex flex-col h-[calc(100dvh-49px)] min-h-[560px]">
      <div className="quran-scene fixed inset-0 z-0 overflow-hidden" aria-hidden="true">
        <QuranSky />
      </div>

      <div className="relative z-10 flex flex-col flex-1 w-full max-w-[680px] mx-auto px-5 pt-3 pb-[108px] lg:pb-6">
        {/* الصف العلوي: اسم القسم + تخطي */}
        <div className="flex items-center justify-end shrink-0">
          {!isLast && (
            <button
              type="button"
              className="q-skip"
              onClick={() => setStep(STEPS.length - 1)}
            >
              {t('quran.skip')}
            </button>
          )}
        </div>

        {/* المشهد في النص */}
        <div className="flex-1 flex items-center justify-center py-1 min-h-0 max-h-[290px] lg:max-h-[430px] overflow-hidden">
          <QuranArchScene />
        </div>

        {/* بادج + عنوان التاب + وصفه */}
        <div className="text-center shrink-0">
          <span className="q-badge mb-2">{t('quran.badge')}</span>
          <h1 key={current.titleKey} className="q-hero-title mb-2 rise-in">
            {t(current.titleKey)}
          </h1>
          <p key={current.bodyKey} className="q-hero-sub mb-0 rise-in">
            {t(current.bodyKey)}
          </p>
        </div>

        {/* نقاط التقدّم */}
        <div className="flex items-center justify-center gap-1.5 mt-5 shrink-0">
          {STEPS.map((s, i) => (
            <button
              key={s.titleKey}
              type="button"
              aria-label={`${t('quran.stepLabel')} ${i + 1}`}
              aria-current={i === step ? 'step' : undefined}
              onClick={() => setStep(i)}
              className={i === step ? 'q-dot q-dot-active' : 'q-dot'}
            />
          ))}
        </div>

        {/* سطر البانل الخافت */}
        <p className="q-hint-text text-center mt-3 mb-0 shrink-0">{t('quran.comingSoonHint')}</p>

        {/* زر pill + سهم الرجوع */}
        <div className="flex items-center gap-3 mt-5 mb-[64px] lg:mb-0 shrink-0 w-full max-w-[440px] mx-auto">
          <button
            type="button"
            className="q-cta flex-1"
            onClick={() => {
              if (isLast) navigate('/more')
              else setStep(step + 1)
            }}
          >
            {step === 0 ? t('quran.start') : t('quran.next')}
          </button>
          {step > 0 && (
            <button
              type="button"
              className="q-back"
              aria-label={t('quran.back')}
              onClick={() => setStep(step - 1)}
            >
              <ChevronLeft size={20} />
            </button>
          )}
        </div>
      </div>
    </div>
  )
}
