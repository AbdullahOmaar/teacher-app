import { BookOpen } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { EmptyState } from '../../components/ui/EmptyState'
import { t } from '../../i18n'

/**
 * «الحفظ والقرآن» (قرار مالك 2026-11-30): صفحة مستقلة بمسارها
 * (/quran) من مدخل «المزيد» والشريط الجانبي — المحتوى الحالي حالة
 * «قريبًا» مصممة فقط طبقاً لقاعدة الأسطح النايمة (لا خطأ خام ولا
 * عناصر تحكم ميتة)؛ محتوى الحفظ والتسميع الحقيقي يُبنى في فيز 3.
 */
export function QuranPage() {
  return (
    <div>
      <p className="text-muted text-[13.5px] leading-[1.8] mb-3 mt-0 rise-in">
        {t('quran.intro')}
      </p>
      <Card>
        <EmptyState
          icon={BookOpen}
          title={t('quran.comingSoonTitle')}
          hint={t('quran.comingSoonHint')}
        />
      </Card>
    </div>
  )
}
