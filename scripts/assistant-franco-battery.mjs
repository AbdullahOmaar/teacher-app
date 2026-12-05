// ============================================================================
// بطارية فرانكو (نقحرة) للمساعد — قياس فهم الأسئلة المكتوبة بحروف لاتينية
// ----------------------------------------------------------------------------
// أسئلة مصرية شائعة مكتوبة فرانكو (Arabizi) كما يكتبها المدرسون فعليًا.
// النجاح = التوجيه للنية المتوقعة، أو السقوط المصمم للحالات خارج النطاق.
// منفصلة عمدًا عن بطارية الصياغات العربية — تُقاس قبل/بعد طبقة النقحرة.
//
// التشغيل: node scripts/assistant-franco-battery.mjs
// ============================================================================
import { DeterministicPlanner } from '../supabase/functions/assistant-chat/core.ts'

const TEACHER = '33333333-3333-4333-8333-333333333333'
const GROUP = '44444444-4444-4444-8444-444444444444'
const NOW = Date.parse('2026-11-25T10:00:00Z')
const oneGroup = [{ id: GROUP, name: 'مجموعة السبت' }]

// كل حالة: [الرسالة، التوقع] — التوقع: اسم الأداة، أو 'fallback'
const CASES = [
  // --- المتأخرات (unpaid_students) ---
  ['meen elly ma dafa3sh?', 'unpaid_students'],
  ['meen lessa ma dafa3sh?', 'unpaid_students'],
  ['meen 3aleh feloos?', 'unpaid_students'],
  ['el nas elly ma dafa3etsh', 'unpaid_students'],
  ['meen mota2akher fel daf3?', 'unpaid_students'],
  // --- الغياب المتكرر (absence_summary) ---
  ['meen gheeb kteer?', 'absence_summary'],
  ['meen beyegheeb kteer?', 'absence_summary'],
  ['meen ghaab aktar men 5 marat?', 'absence_summary'],
  ['el ghaibeen meen?', 'absence_summary'],
  // --- التحصيل (collection_summary) ---
  ['hasalt kam elshahr da?', 'collection_summary'],
  ['gamalt kam elshahr da?', 'collection_summary'],
  ['hasalna kam elshahr elly fat?', 'collection_summary'],
  ['el erad kam elshahr da?', 'collection_summary'],
  // --- الحصص (sessions_overview) ---
  ['3andi hesa enaharda?', 'sessions_overview'],
  ['eh hesas enaharda?', 'sessions_overview'],
  // --- حدّ ملخص اليوم × الحصص (بند تحسينات ٣): أزواج دنيا بين
  // النيتين في الاتجاهين، فرانكو وعربي — سؤال موضوعه الحصص يروح
  // sessions_overview ولو في إطار «النهارده/عندي»، وسؤال الملخص
  // الخالص (بلا موضوع) يفضل daily_brief ---
  // حصص — فرانكو
  ['3andi hesas enaharda?', 'sessions_overview'],
  ['hesasi elnaharda eh?', 'sessions_overview'],
  ['mawa3eed elnaharda eh?', 'sessions_overview'],
  ['gadwali elnaharda eh?', 'sessions_overview'],
  ['3andi hesa bokra?', 'sessions_overview'],
  // حصص — عربي
  ['عندي حصه النهارده؟', 'sessions_overview'],
  ['عندي حصص النهارده؟', 'sessions_overview'],
  ['النهارده عندي حصص ايه؟', 'sessions_overview'],
  ['ايه حصصي النهارده؟', 'sessions_overview'],
  ['مواعيد النهارده ايه؟', 'sessions_overview'],
  // ملخص اليوم — فرانكو
  ['molakhas el youm', 'daily_brief'],
  ['molakhas elnaharda', 'daily_brief'],
  ['wareeni molakhas elnaharda', 'daily_brief'],
  ['eh 3andi enaharda?', 'daily_brief'],
  ['3andi eh enaharda?', 'daily_brief'],
  ['molakhas youmi', 'daily_brief'],
  // ملخص اليوم — عربي
  ['ملخص اليوم', 'daily_brief'],
  ['ملخص النهارده', 'daily_brief'],
  ['ايه عندي النهارده؟', 'daily_brief'],
  ['عندي ايه النهارده؟', 'daily_brief'],
  ['يومي ماشي ازاي؟', 'daily_brief'],
  ['برنامج اليوم', 'daily_brief'],
  // --- الواجب (homework_summary) ---
  ['meen sallem el wageb?', 'homework_summary'],
  ['meen ma sallemsh el wageb?', 'homework_summary'],
  // --- سقوط مصمم (خارج النطاق) ---
  ['eh akhbar el taqs enaharda?', 'fallback'],
]

function judge(step, expect) {
  if (expect === 'fallback') return step.type === 'answer' && !step.tool
  if (expect === 'absence_summary') {
    return step.type === 'read' && step.tool === 'absence_summary'
  }
  return step.type === 'read' && step.tool === expect
}

const det = new DeterministicPlanner({
  loadGroups: async () => oneGroup,
  now: () => NOW,
})

let pass = 0
const misses = []
for (const [message, expect] of CASES) {
  const step = await det.plan({ message, teacherId: TEACHER, history: [] })
  if (judge(step, expect)) pass++
  else
    misses.push(
      `  ✗ «${message}» → توقّع ${expect}، فعلي ${JSON.stringify(step).slice(0, 120)}`,
    )
}

console.log(
  `\nنتيجة بطارية الفرانكو: ${pass}/${CASES.length} = ${((pass / CASES.length) * 100).toFixed(1)}%`,
)
if (misses.length > 0) {
  console.log('الإخفاقات:')
  for (const m of misses) console.log(m)
}
