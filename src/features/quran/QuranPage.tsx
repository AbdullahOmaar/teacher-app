import { AudioLines, BookMarked, BookOpen, ChartColumn, type LucideIcon } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { t } from '../../i18n'

/**
 * «الحفظ والقرآن» (قرار مالك 2026-11-30 + تشويق مصمم بطلب المالك
 * 2026-12-02 بعد معاينة الديمو): صفحة مستقلة بمسارها (/quran) من
 * مدخل «المزيد» والشريط الجانبي — المحتوى الحالي صفحة تشويق
 * «قريبًا» مصممة فقط طبقاً لقاعدة الأسطح النايمة (لا خطأ خام ولا
 * عناصر تحكم ميتة): بطاقة بطل بنمط حالات «قريبًا» الموحّد (ميدالية
 * أيقونة دائرية bg-soft + عنوان + نص خافت) ولمحة عرض فقط عمّا يأتي
 * (حفظ / تسميع وتلاوة / متابعة). محتوى الحفظ والتسميع الحقيقي
 * يُبنى في فيز 3 — لا بيانات ولا أفعال هنا.
 */
const FEATURES: {
  icon: LucideIcon
  titleKey: 'quran.memorizationTitle' | 'quran.recitationTitle' | 'quran.trackingTitle'
  bodyKey: 'quran.memorizationBody' | 'quran.recitationBody' | 'quran.trackingBody'
}[] = [
  { icon: BookMarked, titleKey: 'quran.memorizationTitle', bodyKey: 'quran.memorizationBody' },
  { icon: AudioLines, titleKey: 'quran.recitationTitle', bodyKey: 'quran.recitationBody' },
  { icon: ChartColumn, titleKey: 'quran.trackingTitle', bodyKey: 'quran.trackingBody' },
]

export function QuranPage() {
  return (
    <div>
      {/* بطاقة التشويق — نمط «قريبًا» الموحّد (ComingSoonCard /
          ProfileComingSoon): ميدالية أيقونة دائرية + عنوان + نص
          خافت، موسّعاً هنا بشارة «قريباً» وحلقة زخرفية حول الميدالية */}
      <Card className="text-center py-8 rise-in">
        <div className="mx-auto mb-3 w-[76px] h-[76px] rounded-full border border-border flex items-center justify-center">
          <div className="w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
            <BookOpen size={28} />
          </div>
        </div>
        <span className="inline-block text-[12.5px] font-extrabold bg-primary/10 text-primary rounded-full px-2.5 py-0.5 mb-2">
          {t('quran.badge')}
        </span>
        <div className="type-section mb-1">{t('quran.comingSoonTitle')}</div>
        <p className="text-muted type-secondary mb-0 max-w-[420px] mx-auto">{t('quran.intro')}</p>
      </Card>

      {/* لمحة عمّا يأتي — بطاقات عرض فقط، بلا أي عنصر تحكم */}
      <div className="type-section mt-5 mb-2 rise-in" style={{ animationDelay: '35ms' }}>
        {t('quran.featuresTitle')}
      </div>
      <div className="lg:grid lg:grid-cols-3 lg:gap-3">
        {FEATURES.map((f, i) => {
          const Icon = f.icon
          return (
            <Card
              key={f.titleKey}
              className="rise-in lg:mb-0"
              style={{ animationDelay: `${(i + 1) * 35}ms` }}
            >
              <span className="w-10 h-10 rounded-xl bg-soft text-primary flex items-center justify-center shrink-0 mb-2">
                <Icon size={24} />
              </span>
              <div className="font-semibold text-[15px] mb-1">{t(f.titleKey)}</div>
              <p className="text-muted text-[13.5px] leading-[1.8] mb-0">{t(f.bodyKey)}</p>
            </Card>
          )
        })}
      </div>

      <p
        className="text-center text-muted type-secondary mt-4 mb-0 rise-in"
        style={{ animationDelay: '140ms' }}
      >
        {t('quran.comingSoonHint')}
      </p>
    </div>
  )
}
