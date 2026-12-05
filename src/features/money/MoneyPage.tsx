import { useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import {
  BookOpen,
  ChevronLeft,
  ClipboardCheck,
  Wallet,
  type LucideIcon,
} from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { t } from '../../i18n'
import { prefetchRoute, prefetchRoutesIdle } from '../../lib/routePrefetch'
import { monthStartStr, todayStr } from '../home/api'
import { periodLabel } from '../invoices/api'
import { MoneyGate } from './MoneyGate'

interface IndexRow {
  path: string
  label: string
  icon: LucideIcon
  value?: string
}

interface IndexGroup {
  title: string
  rows: IndexRow[]
}

/**
 * فهرس المال (قاعدة الإعدادات — MR-D28 مطبّقة على المال بأمر
 * المالك 2026-11-30: الصفحات الطويلة تُقسَّم أقساماً مستقلة
 * بتنقّل واضح): كل قسم مال صفحة مستقلة بمساره تحت ‎/money؛
 * الفهرس هنا مجموعات روابط تنقّل فقط — بلا أي محتوى قسم inline
 * (الأقسام كانت مكدّسة في تمرير واحد طويل: تدقيق اليوم + إغلاق
 * الخزنة + دفتر السنتر + تابات الشهر). بوابة المالك (MoneyGate)
 * هي نفس بوابة الصفحة المجمّعة قديماً حرفياً: غير المالك يرى
 * بطاقة القفل ولا يرى أي صفّ تنقّل. قيمة صفّ الشهر هي اسم الشهر
 * الحالي الحقيقي كما في قيم صفوف فهرس الإعدادات.
 */
export function MoneyPage() {
  const navigate = useNavigate()
  return (
    <MoneyGate>
      {() => <MoneyIndex onNavigate={(path) => navigate(path)} />}
    </MoneyGate>
  )
}

const SECTION_PATHS = ['/money/month', '/money/day', '/money/ledger']

function MoneyIndex({ onNavigate }: { onNavigate: (path: string) => void }) {
  const currentMonth = monthStartStr(todayStr())

  const groups: IndexGroup[] = [
    {
      title: t('money.indexGroupMonth'),
      rows: [
        {
          path: '/money/month',
          label: t('money.indexMonth'),
          icon: Wallet,
          value: periodLabel(currentMonth),
        },
      ],
    },
    {
      title: t('money.indexGroupDay'),
      rows: [
        { path: '/money/day', label: t('money.indexDay'), icon: ClipboardCheck },
        { path: '/money/ledger', label: t('money.ledgerTitle'), icon: BookOpen },
      ],
    },
  ]

  // تسخين حزم وجهات الفهرس عند الخمول (نمط فهرس الإعدادات حرفياً)
  useEffect(() => prefetchRoutesIdle(SECTION_PATHS), [])

  return (
    <div>
      {/* المجموعات: عنوان صغير خافت فوق بطاقة بيضاء مجمّعة، وكل صف
          أيقونة + اسم + قيمة حالية إن وُجدت + سهم تنقّل — نمط فهرس
          الإعدادات حرفياً */}
      {groups.map((group) => (
        <div key={group.title} className="mb-5">
          <h2 className="text-[13px] font-bold text-muted px-1 mt-0 mb-2">{group.title}</h2>
          <Card className="p-0 overflow-hidden">
            {group.rows.map((row, i) => {
              const Icon = row.icon
              return (
                <button
                  key={row.path}
                  type="button"
                  onClick={() => onNavigate(row.path)}
                  onPointerDown={() => prefetchRoute(row.path)}
                  className={`w-full flex items-center gap-3 px-4 min-h-[60px] bg-transparent border-0 cursor-pointer text-start hover:bg-soft active:bg-soft ${
                    i < group.rows.length - 1 ? 'border-b border-border' : ''
                  }`}
                >
                  <span className="w-10 h-10 rounded-xl flex items-center justify-center shrink-0 bg-soft text-primary">
                    <Icon size={22} />
                  </span>
                  {/* صف الشهر (طلب مالك 2026-12-04 من لقطة الديمو):
                      العنوان في سطر واحد وقيمته (الشهر الحالي) تحته
                      على طول — مش قصاده — فالقيمة بتتكدّس تحت التسمية
                      عمودياً بدل ما تزاحمها أفقياً. باقي الصفوف بلا
                      قيمة فتفضل كما هي حرفياً. */}
                  <span className="flex-1 min-w-0 flex flex-col">
                    <span className="font-semibold text-[15px] whitespace-nowrap">{row.label}</span>
                    {row.value && (
                      <span className="text-muted text-[13.5px]">{row.value}</span>
                    )}
                  </span>
                  <ChevronLeft size={20} className="text-muted shrink-0" />
                </button>
              )
            })}
          </Card>
        </div>
      ))}
    </div>
  )
}
