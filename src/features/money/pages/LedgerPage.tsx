import { BookOpen } from 'lucide-react'
import { t } from '../../../i18n'
import { LedgerSection } from '../LedgerSection'
import { MoneyGate } from '../MoneyGate'
import { MoneySubPage } from '../MoneySubPage'

/**
 * صفحة «دفتر السنتر» (قاعدة الإعدادات — MR-D28 مطبّقة على المال
 * بأمر المالك 2026-11-30): الدفتر (migration ‏0051 — مشتريات
 * ومبيعات وموردون) كان قسماً بعرض كامل داخل الصفحة المجمّعة
 * الطويلة؛ صار صفحة مستقلة بمسارها ‎/money/ledger — القسم نفسه
 * بمكوّنه وسلوكه حرفياً، وعنوانه الداخلي مخفي اكتفاءً بعنوان
 * الصفحة (معالجة bare في قشرة الإعدادات)، وبوابة المالك وسحب
 * التحديث من قشرة القسم المشتركة كما كانا.
 */
export function LedgerPage() {
  return (
    <MoneyGate>
      {(teacherId) => (
        <MoneySubPage title={t('money.ledgerTitle')} icon={BookOpen} hideInnerTitles>
          <LedgerSection teacherId={teacherId} />
        </MoneySubPage>
      )}
    </MoneyGate>
  )
}
