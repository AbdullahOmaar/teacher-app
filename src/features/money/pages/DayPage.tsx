import { ClipboardCheck } from 'lucide-react'
import { t } from '../../../i18n'
import { CashboxSection } from '../CashboxSection'
import { DailyAuditCard } from '../DailyAuditCard'
import { MoneyGate } from '../MoneyGate'
import { MoneySubPage } from '../MoneySubPage'

/**
 * صفحة «الإغلاق اليومي وتدقيق اليوم» (قاعدة الإعدادات — MR-D28
 * مطبّقة على المال بأمر المالك 2026-11-30): قسما اليوم كانا أعلى
 * الصفحة المجمّعة الطويلة؛ صارا صفحة مستقلة بمسارها ‎/money/day —
 * بطاقة تدقيق اليوم ثم قسم الإغلاق اليومي للخزنة بمكوّنيهما
 * وسلوكهما حرفياً (إيقاعهما يومي مستقل عن تنقّل الشهور)، وبوابة
 * المالك وسحب التحديث من قشرة القسم المشتركة كما كانا.
 */
export function DayPage() {
  return (
    <MoneyGate>
      {(teacherId) => (
        <MoneySubPage title={t('money.indexDay')} icon={ClipboardCheck}>
          <DailyAuditCard teacherId={teacherId} />
          <CashboxSection teacherId={teacherId} />
        </MoneySubPage>
      )}
    </MoneyGate>
  )
}
