import { useEffect, useState } from 'react'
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
  // قفل السكرول على المسار ده بالكامل (طلب المالك 2026-12-22 «شيل السكرول»):
  // html وbody وmain كلهم 100dvh وoverflow مخفي — مفيش تمرير عمودي ولا
  // أفقي ولا حتى سحب مطاطي على iOS. بيتشال تلقائياً عند الخروج من الصفحة.
  useEffect(() => {
    const html = document.documentElement
    const body = document.body
    const prev = {
      htmlOverflow: html.style.overflow,
      htmlHeight: html.style.height,
      bodyOverflow: body.style.overflow,
      bodyHeight: body.style.height,
      overscroll: body.style.overscrollBehavior,
    }
    html.style.overflow = 'hidden'
    html.style.height = '100%'
    body.style.overflow = 'hidden'
    body.style.height = '100%'
    body.style.overscrollBehavior = 'none'
    return () => {
      html.style.overflow = prev.htmlOverflow
      html.style.height = prev.htmlHeight
      body.style.overflow = prev.bodyOverflow
      body.style.height = prev.bodyHeight
      body.style.overscrollBehavior = prev.overscroll
    }
  }, [])
  // اتجاهان للخلفية على الديمو (طلب المالك 2026-12-21): ?bg=b للفجر
  const variant =
    typeof window !== 'undefined' &&
    new URLSearchParams(window.location.search).get('bg') === 'b'
      ? 'b'
      : 'a'

  return (
    /* المشهد بملء الشاشة (طلب المالك 2026-12-21 «هات باكجراوند على الشاشة
       كلها»): طبقة الخلفية ثابتة على كامل نافذة العرض — تغطي التوب بار
       وتاب بار الموبايل بعد ما بقوا شفافين على المسار ده (.quran-route)،
       فمفيش حواف بيضا ولا بانل محتوى بحواف مدوّرة */
    <div className={`quran-scene quran-scene--${variant} relative -mx-4 -mt-[calc(49px+14px)] -mb-[calc(144px+env(safe-area-inset-bottom,0px))] lg:-mb-10 flex flex-col h-[100dvh] overflow-hidden`}>
      <div className="fixed inset-0 z-0 overflow-hidden" aria-hidden="true">
        <QuranSky />
      </div>

      {/* تخطي — فوق الفن مباشرة (الفن هو الخلفية، مفيش بانل) */}
      {!isLast && (
        <button
          type="button"
          className="q-skip absolute z-20 top-[calc(49px+10px)] start-5"
          onClick={() => setStep(STEPS.length - 1)}
        >
          {t('quran.skip')}
        </button>
      )}

      <div className="relative z-10 flex flex-col flex-1 min-h-0 w-full max-w-[760px] mx-auto pb-[calc(64px+env(safe-area-inset-bottom,0px)+12px)] lg:pb-4">
        {/* الفن: القبة والمنارتين والقوس بيملوا أعلى الشاشة ويخرجوا برّا الحواف
            (مرجع المالك 2026-12-22 — الصورة هي الشاشة، من غير إطار ولا كارد) */}
        <div className="relative flex-1 min-h-0 w-full overflow-hidden">
          <div className="absolute inset-x-0 bottom-0 top-0 flex items-end justify-center">
            <QuranArchScene className="w-[132%] max-w-none h-full" />
          </div>
        </div>

        {/* النص — على نفس الخلفية المتصلة */}
        <div className="relative shrink-0 w-full px-5">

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
        <div className="flex items-center justify-center gap-1.5 mt-[clamp(10px,2dvh,22px)] shrink-0">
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
        <p className="q-hint-text text-center mt-[clamp(6px,1.4dvh,14px)] mb-0 shrink-0">{t('quran.comingSoonHint')}</p>

        {/* زر pill + سهم الرجوع */}
        <div className="flex items-center gap-3 mt-[clamp(10px,2.2dvh,22px)] shrink-0 w-full max-w-[440px] mx-auto">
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
    </div>
  )
}
