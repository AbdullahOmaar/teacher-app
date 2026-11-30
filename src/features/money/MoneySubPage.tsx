import type { ReactNode } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import type { LucideIcon } from 'lucide-react'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { invalidatePrefixes } from '../../lib/invalidate'
import { MONEY } from './hooks'

/**
 * قشرة صفحة مال فرعية (قاعدة الإعدادات — MR-D28 مطبّقة على المال
 * بأمر المالك 2026-11-30): كل قسم مال صفحة مستقلة بمساره — ترويسة
 * بعنوان القسم وأيقونته داخل المحتوى، وزر الرجوع هو زر قشرة
 * التطبيق القياسي (AppShell) الذي يعود لفهرس المال في مسار التنقّل
 * الطبيعي كما في كل الشاشات الفرعية. لا طيّ ولا توسّع inline هنا
 * أبداً.
 *
 * hideInnerTitles: عنوان القسم الداخلي المكرّر لعنوان الصفحة
 * (دفتر السنتر يحمل عنوانه داخل مكوّنه) يُخفى اكتفاءً بعنوان
 * الصفحة — نفس معالجة bare في قشرة الإعدادات الفرعية.
 *
 * وسحب التحديث هنا مركزياً لكل صفحات الأقسام: إبطال بادئة المال
 * (MONEY) كما كانت الصفحة المجمّعة قديماً حرفياً — كل استعلامات
 * المال (الشهر/اليوم/الخزنة/الدفتر) تحت البادئة نفسها.
 */
export function MoneySubPage({
  title,
  icon: Icon,
  hideInnerTitles = false,
  children,
}: {
  title: string
  icon: LucideIcon
  hideInnerTitles?: boolean
  children: ReactNode
}) {
  const qc = useQueryClient()
  return (
    <PullToRefresh onRefresh={() => invalidatePrefixes(qc, [MONEY])}>
      <div>
        <h1 className="type-section mt-0 mb-4 flex items-center gap-2">
          <Icon size={24} className="text-primary shrink-0" />
          {title}
        </h1>
        {hideInnerTitles ? <div className="[&_h2]:hidden">{children}</div> : children}
      </div>
    </PullToRefresh>
  )
}
