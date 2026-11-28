import {
  BookOpen,
  Calculator,
  FlaskConical,
  Globe2,
  Landmark,
  Languages,
  Microscope,
  Scale,
  ScrollText,
  Shapes,
  type LucideIcon,
} from 'lucide-react'

/**
 * ثيم بطاقة المجموعة (تصميم المالك المعتمد 2026-11-29 — دمج A+C):
 * لون المادة + أيقونتها. لا عمود «مادة» في جدول المجموعات ولا مصدر
 * ألوان مواد في التطبيق — المادة تُستدل من اسم المجموعة نفسه
 * (الأسماء تحمل «المادة — الصف» عادة) بكلمات مفتاحية، وعند غيابها
 * لون حتمي من معرّف المجموعة مع أيقونة افتراضية.
 */
export interface GroupTheme {
  /** لون المادة الأساسي (الشريط والأيقونة) */
  color: string
  /** تدرّج الشريط العلوي: من اللون إلى درجة أفتح */
  gradient: string
  /** خلفية البطاقة: باستيل خفيف جداً من نفس اللون */
  pastel: string
  Icon: LucideIcon
}

/** مزج لون hex مع الأبيض بنسبة weight للأبيض (0..1) */
function mixWhite(hex: string, weight: number): string {
  const n = parseInt(hex.slice(1), 16)
  const r = (n >> 16) & 255
  const g = (n >> 8) & 255
  const b = n & 255
  const mix = (c: number) => Math.round(c + (255 - c) * weight)
  return `rgb(${mix(r)}, ${mix(g)}, ${mix(b)})`
}

function theme(color: string, Icon: LucideIcon): GroupTheme {
  return {
    color,
    gradient: `linear-gradient(90deg, ${color}, ${mixWhite(color, 0.35)})`,
    pastel: mixWhite(color, 0.88),
    Icon,
  }
}

const SUBJECT_THEMES: { keywords: string[]; color: string; Icon: LucideIcon }[] = [
  { keywords: ['رياضيات', 'حساب', 'جبر', 'هندسة', 'math'], color: '#f97316', Icon: Calculator },
  { keywords: ['فيزياء', 'physics'], color: '#14b8a6', Icon: FlaskConical },
  { keywords: ['كيمياء', 'chemistry'], color: '#3b82f6', Icon: FlaskConical },
  { keywords: ['أحياء', 'احياء', 'بيولوجي', 'biology'], color: '#22c55e', Icon: Microscope },
  { keywords: ['عربي', 'العربية', 'arabic'], color: '#a855f7', Icon: BookOpen },
  { keywords: ['إنجليزي', 'انجليزي', 'english'], color: '#06b6d4', Icon: Languages },
  { keywords: ['فرنساوي', 'فرنسي', 'french'], color: '#ec4899', Icon: Languages },
  { keywords: ['تاريخ', 'history'], color: '#f59e0b', Icon: Landmark },
  { keywords: ['جغرافيا', 'geography'], color: '#84cc16', Icon: Globe2 },
  { keywords: ['دراسات', 'اجتماعيات'], color: '#9333ea', Icon: ScrollText },
  { keywords: ['فلسفة', 'منطق'], color: '#64748b', Icon: Scale },
  { keywords: ['علوم', 'science'], color: '#14b8a6', Icon: FlaskConical },
]

/** ألوان الاحتياط الحتمية عند غياب كلمة مادة في الاسم */
const FALLBACK_COLORS = ['#4f46e5', '#0891b2', '#059669', '#d97706', '#dc2626', '#7c3aed']

export function groupThemeFor(name: string, id: string): GroupTheme {
  const lower = name.toLowerCase()
  for (const s of SUBJECT_THEMES) {
    if (s.keywords.some((k) => lower.includes(k))) return theme(s.color, s.Icon)
  }
  let h = 0
  for (let i = 0; i < id.length; i++) h = (h * 31 + id.charCodeAt(i)) >>> 0
  return theme(FALLBACK_COLORS[h % FALLBACK_COLORS.length], Shapes)
}
