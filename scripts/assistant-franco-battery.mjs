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

// كل حالة: [الرسالة، التوقع] — التوقع: اسم الأداة، أو 'fallback'، أو
// 'help'، أو 'absence_summary:N' (بحدّ غياب صريح)
const CASES = [
  // --- المتأخرات (unpaid_students) ---
  ['meen elly ma dafa3sh?', 'unpaid_students'],
  ['meen lessa ma dafa3sh?', 'unpaid_students'],
  ['meen 3aleh feloos?', 'unpaid_students'],
  ['el nas elly ma dafa3etsh', 'unpaid_students'],
  ['meen mota2akher fel daf3?', 'unpaid_students'],
  // الجولة الخامسة: أقساط/شهر/صيغ جمع وأفعال دفع بديلة
  ['meen lessa 3aleh aqsat?', 'unpaid_students'],
  ['meen ma dafa3sh el shahr da?', 'unpaid_students'],
  ['el mota2akhereen meen?', 'unpaid_students'],
  ['meen ma5alas el feloos?', 'unpaid_students'],
  ['meen 3aleh feloos el shahr da?', 'unpaid_students'],
  // --- الغياب المتكرر (absence_summary) ---
  ['meen gheeb kteer?', 'absence_summary'],
  ['meen beyegheeb kteer?', 'absence_summary'],
  ['meen ghaab aktar men 5 marat?', 'absence_summary'],
  ['el ghaibeen meen?', 'absence_summary'],
  // الجولة الخامسة: 8=غ حرفية وصيغ تغيّب وحضور منفية
  ['meen 8ayeb kteer?', 'absence_summary'],
  ['meen byet8ayab kteer?', 'absence_summary'],
  ['el gheyab akhbaro eh?', 'absence_summary'],
  ['meen ma7adarsh el hesas?', 'absence_summary'],
  // --- التحصيل (collection_summary) ---
  ['hasalt kam elshahr da?', 'collection_summary'],
  ['gamalt kam elshahr da?', 'collection_summary'],
  ['hasalna kam elshahr elly fat?', 'collection_summary'],
  ['el erad kam elshahr da?', 'collection_summary'],
  // الجولة الخامسة: تواريخ نسبية فرانكو (امبارح/النهارده/أول الشهر)
  ['lamet kam embare7?', 'collection_summary'],
  ['hasalt kam men awel el shahr?', 'collection_summary'],
  ['gama3t kam el shahr elly fat?', 'collection_summary'],
  ['7asalt kam elnaharda?', 'collection_summary'],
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
  // الجولة الخامسة: بكرة وملكية فرانكو («بتاعت»)
  ['hesas bokra eh?', 'sessions_overview'],
  ['3andi hesas bokra?', 'sessions_overview'],
  ['el 7esas beta3t el sapt eh?', 'sessions_overview'],
  // --- الواجب (homework_summary) ---
  ['meen sallem el wageb?', 'homework_summary'],
  ['meen ma sallemsh el wageb?', 'homework_summary'],
  // الجولة الخامسة: واجب بمجموعة فرانكو وتسليم منفي بتاريخ
  ['meen 3amal el wageb?', 'homework_summary'],
  ['el wageb etsallem wala la2?', 'homework_summary'],
  ['wageb magmoo3et el sapt eh?', 'homework_summary'],
  ['meen ma sallemsh el wageb el naharda?', 'homework_summary'],
  // --- ملخص اليوم (daily_brief) ---
  ['eh elly 3andi enaharda?', 'daily_brief'],
  // --- تقرير مجموعة (group_report) ---
  ['taqreer magmoo3et el sapt', 'group_report'],
  // --- بحث كيان (entity_search) ---
  ['dawwar 3ala kareem sami', 'entity_search'],
  // --- التنبيهات (alert_status) ---
  ['eh akhbar el tanbeehat?', 'alert_status'],
  // --- توليد حصص (generate_sessions — إجراء بتأكيد كالعادة) ---
  ['walled hesas magmoo3et el sapt el shahr elly gay', 'generate_sessions'],
  // --- المساعدة (help) ---
  ['sa3edni', 'help'],
  ['enta bte3raf te3mel eh?', 'help'],
  // --- خلط فرانكو + عربي في جملة واحدة (الجولة الخامسة) ---
  ['meen غاب kteer?', 'absence_summary'],
  ['hasalt كام elshahr da?', 'collection_summary'],
  ['مين ma dafa3sh?', 'unpaid_students'],
  // --- فرانكو بأخطاء كتابة (حروف ناقصة/مبدّلة) ---
  ['meen gheb kter?', 'absence_summary'],
  ['hasalt kam elshhr da?', 'collection_summary'],
  // --- ذاكرة دائمة (0131 — بند تحسينات المالك ٢) ---
  ['eftker en el emtehanat orayeba', 'action:memory_remember'],
  ['faker 3any eh?', 'memory_list'],
  // --- سقوط مصمم (خارج النطاق) ---
  ['eh akhbar el taqs enaharda?', 'fallback'],
]

// حالات سياقية فرانكو: [طلب سابق فرانكو، الرسالة، التوقع] — المتابعة
// تُقرأ من سياق فرانكو هو الآخر (نقحرة رسائل المحادثة شرط تعرّفها)
const CONTEXT_CASES = [
  { prevUser: 'hasalt kam elshahr da?', message: 'wel shahr elly fat?', expect: 'collection_summary' },
  { prevUser: 'meen ghaab aktar men 3 marat?', message: 'wel ba2y?', expect: 'absence_summary:1' },
  { prevUser: 'meen gheeb kteer?', message: 'la2 asdi el mota2akhereen', expect: 'unpaid_students' },
]

function judge(step, expect) {
  if (expect === 'fallback') return step.type === 'answer' && !step.tool
  if (expect.startsWith('action:')) {
    return step.type === 'action' && step.tool === expect.slice('action:'.length)
  }
  if (expect === 'help') {
    return step.type === 'answer' && (step.options ?? []).some((o) => o.id === 'unpaid_students')
  }
  if (expect === 'generate_sessions' || expect === 'add_student') {
    return step.type === 'action' && step.tool === expect
  }
  const [tool, argStr] = expect.split(':')
  if (tool === 'absence_summary') {
    if (step.type !== 'read' || step.tool !== tool) return false
    if (argStr) return step.args.min_absences === Number(argStr)
    return true
  }
  return step.type === 'read' && step.tool === expect
}

const det = new DeterministicPlanner({
  loadGroups: async () => oneGroup,
  now: () => NOW,
})

// --- نسيان بالاسم مع ذاكرة محفوظة (عيب #330: مطابقة النسيان كانت
// تقارن rest المنقحر للعربي ضد مفتاح مخزن فرانكو من غير نقحرة، فبند
// فرانكو لا يُنسى بالاسم أبدًا — لا بصياغة حرة ولا بزر الاختيار) ---
const MEMORY_ITEMS = [
  {
    id: '11111111-1111-4111-8111-111111111111',
    mem_key: 'eftker en maw3ed',
    mem_value: 'eftker en maw3ed 7eset el riyadiat youm el sabt el sa3a 3',
    source: 'explicit',
    updated_at: '2026-12-07T06:48:32.57357+00:00',
  },
  {
    id: '22222222-2222-4222-8222-222222222222',
    mem_key: 'موعد حصة الرياضيات',
    mem_value: 'يوم السبت الساعة 3',
    source: 'explicit',
    updated_at: '2026-12-07T06:48:32.57357+00:00',
  },
]
const detMemory = new DeterministicPlanner({
  loadGroups: async () => oneGroup,
  loadTeacherMemory: async () => MEMORY_ITEMS,
  now: () => NOW,
})
// كل حالة: [الرسالة، التوقع] — فرانكو وعربي، بنفس المفتاح المخزن
const MEMORY_FORGET_CASES = [
  // الحالة الحية المكتشفة: نفس المفتاح المخزن حرفيًا بفعل عربي
  ['انسَ eftker en maw3ed', 'action:memory_forget'],
  // فعل فرانكو + مفتاح فرانكو
  ['ensa eftker en maw3ed', 'action:memory_forget'],
  // مفتاح عربي (ضابط: كان يمر قبل الإصلاح)
  ['انسَ موعد حصة الرياضيات', 'action:memory_forget'],
]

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
for (const c of CONTEXT_CASES) {
  const history = [
    { role: 'user', text: c.prevUser },
    { role: 'assistant', text: 'نتيجة الطلب السابق' },
  ]
  const step = await det.plan({ message: c.message, teacherId: TEACHER, history })
  if (judge(step, c.expect)) pass++
  else
    misses.push(
      `  ✗ [سياق] «${c.message}» بعد «${c.prevUser}» → توقّع ${c.expect}، فعلي ${JSON.stringify(step).slice(0, 120)}`,
    )
}

for (const [message, expect] of MEMORY_FORGET_CASES) {
  const step = await detMemory.plan({ message, teacherId: TEACHER, history: [] })
  if (judge(step, expect)) pass++
  else
    misses.push(
      `  ✗ [ذاكرة] «${message}» → توقّع ${expect}، فعلي ${JSON.stringify(step).slice(0, 120)}`,
    )
}

const total = CASES.length + CONTEXT_CASES.length + MEMORY_FORGET_CASES.length
console.log(
  `\nنتيجة بطارية الفرانكو: ${pass}/${total} = ${((pass / total) * 100).toFixed(1)}%`,
)
if (misses.length > 0) {
  console.log('الإخفاقات:')
  for (const m of misses) console.log(m)
}
