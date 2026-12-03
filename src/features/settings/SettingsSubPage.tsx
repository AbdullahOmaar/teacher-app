import type { ReactNode } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import type { LucideIcon } from 'lucide-react'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import { invalidatePrefixes } from '../../lib/invalidate'

/**
 * قشرة صفحة إعدادات فرعية (حكم المالك 2026-11-28 — MR-D28): كل قسم
 * إعدادات صفحة مستقلة بمسارها — ترويسة بعنوان القسم وأيقونته داخل
 * المحتوى، وزر الرجوع هو زر قشرة التطبيق القياسي (AppShell) الذي
 * يعود لفهرس الإعدادات في مسار التنقّل الطبيعي كما في كل الشاشات
 * الفرعية. لا طيّ ولا توسّع inline هنا أبداً.
 *
 * boxed: المحتوى داخل بطاقة الإعدادات القياسية (نفس غلاف الأقسام
 * المربّعة في الصفحة المجمّعة قديماً). bare: البطاقات القائمة
 * بعناوينها الداخلية تُعرض كما هي ويُخفى عنوانها الداخلي اكتفاءً
 * بعنوان الصفحة (نفس معالجة bare القديمة).
 *
 * السحب للتحديث (إصلاح عيب مالك 2026-12-03): القشرة تلفّ المحتوى
 * بـPullToRefresh — نفس نمط قشرة المال الفرعية (MoneySubPage) —
 * لأن صفحات الإعدادات لم تدخل آلية السحب أصلاً فبقيت بلا تحديث
 * بالإيماءة بينما بقية التطبيق يعمل بها. الإفلات يعيد جلب ما تقرؤه
 * صفحات الإعدادات فعلاً (خريطة القراءة أدناه)؛ الإبطال لا يفكّك
 * المكوّنات فتبقى حالة النماذج المحلية (تجاوزات null في الصفحات)
 * كما هي — تحديث بيانات فقط، لا إعادة تركيب.
 */
const SETTINGS_REFRESH_PREFIXES = [
  'settings', // إعدادات المدرس + واتساب (إعدادات/قوالب/سجل) — SETTINGS في hooks الوحدة
  'current-teacher', // الهوية والسنتر المُدار الذي تُبنى عليه الصفحات
  'platform-admin', // الاشتراك/الاستحقاقات/الاستخدام (صفحة الباقة) — PLATFORM_ADMIN
  'profile', // حالة الصفحة الشخصية (بطاقة الباقة) — PROFILE في profile/hooks
  'brand-identity', // كاش هوية العرض (صفحة الهوية)
  'team', // أعضاء الفريق وحدّ الباقة (صفحة الفريق)
  'print-font', // خط الطباعة (صفحته)
  'error-log', // سجل الأخطاء (صفحته)
  'assistant-key-status', // حالة مفتاح المزوّد (صفحة BYOK)
  'enrol', // رابط الحجز (صفحته)
] as const

export function SettingsSubPage({
  title,
  icon: Icon,
  bare = false,
  children,
}: {
  title: string
  icon: LucideIcon
  bare?: boolean
  children: ReactNode
}) {
  const qc = useQueryClient()
  return (
    <PullToRefresh
      onRefresh={() => invalidatePrefixes(qc, SETTINGS_REFRESH_PREFIXES)}
    >
      <div>
        <h1 className="type-section mt-0 mb-4 flex items-center gap-2">
          <Icon size={24} className="text-primary shrink-0" />
          {title}
        </h1>
        {bare ? (
          <div className="[&_h2]:hidden">{children}</div>
        ) : (
          <div className="bg-card border border-border rounded-2xl p-4 shadow-card">{children}</div>
        )}
      </div>
    </PullToRefresh>
  )
}
