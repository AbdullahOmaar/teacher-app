import type { ReactNode } from 'react'
import type { LucideIcon } from 'lucide-react'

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
 */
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
  return (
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
  )
}
