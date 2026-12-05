// ============================================================================
// بطارية صياغات المساعد الحتمي — قياس نسبة نجاح تصنيف النوايا قبل/بعد
// ----------------------------------------------------------------------------
// مجموعة صياغات مصرية متنوعة لكل نية (سليمة، عامية، مختصرة، فيها أخطاء
// إملائية، بصياغات غير مباشرة) + حالات سياق/متابعة ومركّبة وسقوط مصمم.
// النجاح = التوجيه للنية المتوقعة (type+tool)، وللمركّبة = توضيح مصمم
// بخياري النيتين أو تنفيذ إحداهما، وللسقوط = الرد المصمم بشبكة القدرات.
//
// التشغيل: node scripts/assistant-phrasing-battery.mjs
// ============================================================================
import { DeterministicPlanner } from '../supabase/functions/assistant-chat/core.ts'

const TEACHER = '33333333-3333-4333-8333-333333333333'
const GROUP = '44444444-4444-4444-8444-444444444444'
const NOW = Date.parse('2026-11-25T10:00:00Z')

const oneGroup = [{ id: GROUP, name: 'مجموعة السبت' }]
const twoGroups = [
  { id: 'g-sat', name: 'مجموعة السبت' },
  { id: 'g-mon', name: 'مجموعة الاثنين' },
]

// كل حالة: [الرسالة، التوقع] — التوقع: اسم الأداة، أو 'fallback'، أو
// 'compound:a+b' (توضيح بالخيارين أو تنفيذ أحدهما)، أو {history, tool}
const CASES = [
  // --- المتأخرات (unpaid_students) ---
  ['مين عليه متأخرات؟', 'unpaid_students'],
  ['مين لسه مدفعش؟', 'unpaid_students'],
  ['مين مادفعش لحد دلوقتي؟', 'unpaid_students'],
  ['الطلاب اللي عليهم فلوس', 'unpaid_students'],
  ['مين عليه فلوس لسه؟', 'unpaid_students'],
  ['وريني المتأخرين في الدفع', 'unpaid_students'],
  ['عايز اعرف مين متأخر في الدفع', 'unpaid_students'],
  ['المديونين مين؟', 'unpaid_students'],
  ['مين عليه مستحقات؟', 'unpaid_students'],
  ['مين مدفعش الشهر ده؟', 'unpaid_students'],
  ['مين عليه متاخرت؟', 'unpaid_students'],
  ['ديون الطلاب', 'unpaid_students'],
  // --- الغياب (absence_summary) ---
  ['مين غاب كتير؟', 'absence_summary'],
  ['مين بيغيب كتير؟', 'absence_summary'],
  ['الغايبين مين؟', 'absence_summary'],
  ['مين غايب على طول؟', 'absence_summary'],
  ['وريني اللي بيغيبوا', 'absence_summary'],
  ['مين انقطع عن الحضور؟', 'absence_summary'],
  ['مين غااب كتير؟', 'absence_summary'],
  ['مين غاب اكتر من خمس مرات؟', 'absence_summary:5'],
  ['اللي غابوا كتير مين؟', 'absence_summary'],
  ['مين متغيب كتير؟', 'absence_summary'],
  ['حالات الغياب المتكرر', 'absence_summary'],
  ['مين مبيجيش الحصص؟', 'absence_summary'],
  // --- التحصيل (collection_summary) ---
  ['حصّلت كام الشهر ده؟', 'collection_summary'],
  ['حصلنا كام الشهر اللي فات؟', 'collection_summary'],
  ['الايرادات كام؟', 'collection_summary'],
  ['جمعت كام الشهر ده؟', 'collection_summary'],
  ['لميت كام؟', 'collection_summary'],
  ['كام اتحصل الشهر ده؟', 'collection_summary'],
  ['محصلة الشهر ده', 'collection_summary'],
  ['تحسيل الشهر ده كام؟', 'collection_summary'],
  ['ايرادات نوفمبر كام؟', 'collection_summary'],
  ['كام حصيلة الشهر ده؟', 'collection_summary'],
  ['اجمالي التحصيل الشهر ده', 'collection_summary'],
  ['الفلوس اللي اتلمت الشهر ده كام؟', 'collection_summary'],
  // --- الواجب (homework_summary) ---
  ['واجب مجموعة السبت', 'homework_summary'],
  ['الواجب بتاع مجموعة السبت', 'homework_summary'],
  ['مين عمل الواجب في مجموعة السبت؟', 'homework_summary'],
  ['تكليف مجموعة السبت', 'homework_summary'],
  ['فروض مجموعة السبت', 'homework_summary'],
  ['وريني واجب مجموعة السبت', 'homework_summary'],
  ['واجب مجوعة السبت', 'homework_summary'],
  ['الواجب', 'homework_summary'],
  ['مين سلم الواجب؟ مجموعة السبت', 'homework_summary'],
  ['واجبات مجموعة السبت', 'homework_summary'],
  // --- الحصص/المواعيد (sessions_overview) ---
  ['حصص مجموعة السبت الشهر ده', 'sessions_overview'],
  ['مواعيد مجموعة السبت', 'sessions_overview'],
  ['جدول مجموعة السبت', 'sessions_overview'],
  ['حصص مجموعة السبت في ديسمبر', 'sessions_overview'],
  ['جلسات مجموعة السبت', 'sessions_overview'],
  ['ايه حصص مجموعة السبت؟', 'sessions_overview'],
  ['حصص مجوعة السبت', 'sessions_overview'],
  ['مواعيد حصص مجموعة السبت الشهر اللي فات', 'sessions_overview'],
  // --- توليد الحصص (generate_sessions) ---
  ['ولّد حصص مجموعة السبت الشهر الجاي', 'generate_sessions'],
  ['جهز حصص مجموعة السبت الشهر ده', 'generate_sessions'],
  ['اعمل حصص مجموعة السبت الشهر الجاي', 'generate_sessions'],
  ['انشئ حصص مجموعة السبت الشهر ده', 'generate_sessions'],
  ['طلع حصص مجموعة السبت الشهر الجاي', 'generate_sessions'],
  ['نظم جلسات مجموعة السبت الشهر ده', 'generate_sessions'],
  ['حضر حصص مجموعة السبت ديسمبر', 'generate_sessions'],
  ['عايز اولد حصص مجموعة السبت الشهر الجاي', 'generate_sessions'],
  ['ولد حصص مجوعة السبت الشهر الجاي', 'generate_sessions'],
  // --- إضافة طالب (add_student) ---
  ['أضف طالب كريم سامي في مجموعة السبت', 'add_student'],
  ['ضيف طالب أحمد محمد في مجموعة السبت', 'add_student'],
  ['سجل طالب يوسف علي في مجموعة السبت', 'add_student'],
  ['دخل طالب عمر خالد في مجموعة السبت', 'add_student'],
  ['حط طالب كريم سامي في مجموعة السبت', 'add_student'],
  ['زود طالب سارة أحمد في مجموعة السبت', 'add_student'],
  ['عايز اضيف طالب كريم سامي لمجموعة السبت', 'add_student'],
  ['اضافة طالب جديد كريم سامي مجموعة السبت', 'add_student'],
  ['اضف طالب كريم سامي في مجوعة السبت', 'add_student'],
  ['طالب جديد اسمه كريم سامي في مجموعة السبت', 'add_student'],
  // --- المساعدة (help) ---
  ['مساعدة', 'help'],
  ['ازاي استخدمك؟', 'help'],
  ['بتعرف تعمل ايه؟', 'help'],
  ['ايه الاوامر؟', 'help'],
  ['ساعدني', 'help'],
  ['انت تقدر تعمل ايه؟', 'help'],
  ['ممكن تعمل ايه؟', 'help'],
  // --- سقوط مصمم (fallback) ---
  ['ايه اخبار الطقس النهاردة؟', 'fallback'],
  ['عاوز أطلب أجازة بكرة', 'fallback'],
  ['شكرا', 'fallback'],
  // --- مركّبة (compound) ---
  ['مين غاب كتير ومين عليه متأخرات؟', 'compound:absence_summary+unpaid_students'],
  ['مين عليه ديون ومين تغيب كتير؟', 'compound:unpaid_students+absence_summary'],
  // --- ملخص اليوم (daily_brief — الجيل التالي) ---
  ['ملخص اليوم', 'daily_brief'],
  ['ملخص يومي', 'daily_brief'],
  ['ايه عندي النهارده؟', 'daily_brief'],
  ['عندي ايه النهارده؟', 'daily_brief'],
  ['وريني ملخص اليوم', 'daily_brief'],
  ['ملخص النهارده', 'daily_brief'],
  // --- تقرير مجموعة مركّب (group_report — الجيل التالي) ---
  ['تقرير مجموعة السبت', 'group_report'],
  ['عايز تقرير مجموعة السبت', 'group_report'],
  ['تقرير شامل لمجموعة السبت', 'group_report'],
  ['اديني تقرير مجموعة السبت الشهر ده', 'group_report'],
  // --- مهام متسلسلة بتأكيد واحد مجمّع (batch — الجيل التالي) ---
  ['ولّد حصص مجموعة السبت الشهر الجاي وضيف طالب كريم سامي في مجموعة السبت', 'batch:generate_sessions+add_student'],
  ['ضيف طالب كريم سامي في مجموعة السبت وولّد حصص مجموعة السبت الشهر الجاي', 'batch:add_student+generate_sessions'],
  // --- بحث موحّد عن كيان (entity_search — جولة التطوير الثانية) ---
  ['دوّر على كريم سامي', 'entity_search'],
  ['ابحث عن طالب اسمه كريم', 'entity_search'],
  ['فين مجموعة السبت؟', 'entity_search'],
  ['دور علي مجموعة السبت', 'entity_search'],
  // --- حالة التنبيهات (alert_status — جولة التطوير الثانية) ---
  ['ايه اخبار التنبيهات؟', 'alert_status'],
  ['وريني تنبيهاتي', 'alert_status'],
  ['قواعد التنبيه اللي عندي', 'alert_status'],
  // --- قاعدة تنبيه شرطية (create_alert_rule — جولة التطوير الثانية) ---
  ['لو غاب طالب أكتر من 3 مرات بلّغني', 'create_alert_rule:3'],
  ['لو طالب غاب اكتر من ٥ مرات نبهني', 'create_alert_rule:5'],
  ['اذا غاب حد اكتر من مرتين علمني', 'create_alert_rule:2'],
  // --- تذكير متابعة (create_reminder — جولة التطوير الثانية) ---
  ['ذكّرني أتابع المتأخرين بكرة', 'create_reminder'],
  ['ذكرني اراجع الواجب الاسبوع الجاي', 'create_reminder'],
  // --- توليد متكرر متعدد الشهور (recurring — جولة التطوير الثانية) ---
  ['ولّد حصص مجموعة السبت لمدة 3 شهور من الشهر الجاي', 'batch:generate_sessions+generate_sessions+generate_sessions'],
  ['ولد حصص مجموعة السبت شهرين من الشهر الجاي', 'batch:generate_sessions+generate_sessions'],
]

// حالات مقارنة مجموعتين: [الرسالة، المجموعتان المتوقعتان] — بمجموعتين
const COMPARE_CASES = [
  ['قارن بين مجموعة السبت ومجموعة الاثنين', ['g-sat', 'g-mon']],
  ['قارن بين مجموعة السبت ومجموعة الاثنين في الواجب', ['g-sat', 'g-mon']],
  ['ايه الفرق بين مجموعة السبت ومجموعة الاثنين في الحضور؟', ['g-sat', 'g-mon']],
  ['مقارنة مجموعة السبت ومجموعة الاثنين', ['g-sat', 'g-mon']],
]

// حالات استخراج إضافة طالب وحارس التخمين الصامت (عيب حي 2026-12-04):
// الاسم يقف عند محدّد المجموعة بأي إملاء (مجموعة/مجموعه)، ومجموعة
// وحيدة باسم مختلف عن المسمّاة صراحة = توضيح لا تنفيذ صامت عليها
const OTHER_GROUP = [{ id: 'g-ar', name: 'عربي أولى ثانوي' }]
const STUDENT_CASES = [
  { message: 'أضف طالب كريم سامي في مجموعة السبت', groups: oneGroup, expect: 'add', name: 'كريم سامي', group: GROUP },
  { message: 'أضف طالب كريم سامي في مجموعه السبت', groups: oneGroup, expect: 'add', name: 'كريم سامي', group: GROUP },
  { message: 'أضف طالب كريم سامي في مجموعة السبت', groups: OTHER_GROUP, expect: 'clarify' },
  { message: 'واجب مجموعة السبت', groups: OTHER_GROUP, expect: 'clarify' },
]

// حالات إحالة لمجموعة أخرى: [طلب سابق, الرسالة, الأداة, معرّف المجموعة]
const REFERENCE_CASES = [
  { prevUser: 'واجب مجموعة السبت', message: 'ومجموعة الاثنين؟', expect: 'homework_summary', group: 'g-mon' },
  { prevUser: 'حصص مجموعة السبت الشهر ده', message: 'ومجموعة الاثنين؟', expect: 'sessions_overview', group: 'g-mon' },
  { prevUser: 'واجب مجموعة السبت', message: 'والتانية؟', expect: 'homework_summary', group: 'g-mon' },
  // الجولة الخامسة: إحالة عارية بـ«طب» — كانت تُخطف ضبابياً لنية
  // التنبيهات («والتانيه» ≈ «التنبيه») قبل إصلاح الإحالة المبكّرة
  { prevUser: 'واجب مجموعة السبت', message: 'طب والتانية؟', expect: 'homework_summary', group: 'g-mon' },
  { prevUser: 'واجب مجموعة الاثنين', message: 'ومجموعة السبت؟', expect: 'homework_summary', group: 'g-sat' },
]

// حالات سياقية: [سياق (رسائل مستخدم سابقة), الرسالة, التوقع, مجموعات]
const CONTEXT_CASES = [
  {
    prevUser: 'ولد حصص مجموعة السبت',
    prevAssistant: 'لأي شهر أولّد الحصص؟',
    message: 'الشهر الجاي',
    expect: 'generate_sessions',
    groups: oneGroup,
  },
  {
    prevUser: 'الواجب',
    prevAssistant: 'محتاج اسم المجموعة في الأمر',
    message: 'مجموعة الاثنين',
    expect: 'homework_summary',
    groups: twoGroups,
  },
  {
    prevUser: 'حصّلت كام الشهر ده؟',
    prevAssistant: 'تحصيل الشهر الحالي',
    message: 'والشهر اللي فات؟',
    expect: 'collection_summary',
    groups: oneGroup,
  },
  // الجولة الخامسة: متابعة الشهر المجتزأة على قراءات شهرية أخرى
  // (حصص/تقرير مجموعة) — كانت تعمل على التحصيل فقط، وبشهر متحقق
  {
    prevUser: 'حصص مجموعة السبت الشهر ده',
    prevAssistant: 'حصص الشهر الحالي',
    message: 'والشهر اللي فات؟',
    expect: 'sessions_overview',
    groups: oneGroup,
    month: '2026-10',
  },
  {
    prevUser: 'تقرير مجموعة السبت الشهر ده',
    prevAssistant: 'تقرير الشهر الحالي',
    message: 'والشهر اللي فات؟',
    expect: 'group_report',
    groups: oneGroup,
    month: '2026-10',
  },
  // الجولة الخامسة: متابعة «الباقي/كلهم» بعد غياب محدود بحدّ —
  // البقية = الكل بلا حدّ (min_absences: 1) لا إعادة نفس الحدّ
  {
    prevUser: 'مين غاب أكتر من 3 مرات؟',
    prevAssistant: 'الغياب فوق الحد',
    message: 'والباقي؟',
    expect: 'absence_summary:1',
    groups: oneGroup,
  },
  {
    prevUser: 'مين غاب أكتر من خمس مرات؟',
    prevAssistant: 'الغياب فوق الحد',
    message: 'كلهم؟',
    expect: 'absence_summary:1',
    groups: oneGroup,
  },
  // تصحيح ذاتي: الشهر المقصود غير شهر الطلب السابق
  {
    prevUser: 'حصّلت كام الشهر ده؟',
    prevAssistant: 'تحصيل الشهر الحالي',
    message: 'لا قصدي الشهر اللي فات',
    expect: 'collection_summary',
    groups: oneGroup,
  },
  // تصحيح ذاتي: المجموعة المقصودة غير مجموعة الطلب السابق
  {
    prevUser: 'واجب مجموعة السبت',
    prevAssistant: 'واجب آخر حصة',
    message: 'لا قصدي مجموعة الاثنين',
    expect: 'homework_summary',
    groups: twoGroups,
  },
  // تصحيح ذاتي: نية مختلفة كلياً عن الطلب السابق
  {
    prevUser: 'مين غاب كتير؟',
    prevAssistant: 'الغياب المتكرر',
    message: 'لا قصدي مين عليه متأخرات',
    expect: 'unpaid_students',
    groups: oneGroup,
  },
  // تصحيح شهر التوليد بعد سؤال المخطط عن الشهر
  {
    prevUser: 'ولّد حصص مجموعة السبت',
    prevAssistant: 'لأي شهر أولّد الحصص؟',
    message: 'لا قصدي الشهر الجاي',
    expect: 'generate_sessions',
    groups: oneGroup,
  },
  // متابعة متباعدة: سؤال شهر يعود لطلب التحصيل رغم سؤال متأخرات بينهما
  {
    history: [
      { role: 'user', text: 'حصّلت كام الشهر ده؟' },
      { role: 'assistant', text: 'تحصيل الشهر الحالي' },
      { role: 'user', text: 'مين عليه متأخرات؟' },
      { role: 'assistant', text: 'المتأخرات الحالية' },
    ],
    message: 'والشهر اللي فات؟',
    expect: 'collection_summary',
    groups: oneGroup,
  },
]

// حالات توليد متعدد الشهور: الشهور المتوقعة حرفياً في خطوات الحزمة
// (NOW = 2026-11-25 — «من الشهر الجاي» تبدأ 2026-12)
const MULTI_MONTH_CASES = [
  {
    message: 'ولّد حصص مجموعة السبت لمدة 3 شهور من الشهر الجاي',
    groups: oneGroup,
    months: ['2026-12', '2027-01', '2027-02'],
  },
  {
    message: 'ولد حصص مجموعة السبت شهرين من الشهر الجاي',
    groups: oneGroup,
    months: ['2026-12', '2027-01'],
  },
]

// حالات توليد لمجموعتين بطلب واحد: حزمة توليد بخطوتين مختلفتي المجموعة
const MULTI_GROUP_GEN_CASES = [
  {
    message: 'ولّد حصص مجموعة السبت ومجموعة الاثنين الشهر الجاي',
    groups: twoGroups,
    groupIds: ['g-sat', 'g-mon'],
    month: '2026-12',
  },
]

// حالات الحزمة الجزئية عند التخطيط: خطوة سليمة + خطوة ناقصة الكيان
// تُعلَن في skipped ولا تُسقط الحزمة كلها (سد فجوة #315 المعلنة)
const PARTIAL_BATCH_CASES = [
  {
    // إضافة طالب بلا اسم = خطوة غير قابلة للبناء؛ التوليد سليم فيبقى
    message: 'ولّد حصص مجموعة السبت الشهر الجاي وضيف طالب في مجموعة السبت',
    groups: oneGroup,
    steps: ['generate_sessions'],
    skippedTools: ['add_student'],
  },
]

// حالات تلخيص المحادثة: «لخّص اللي عملناه» بعد طلبات سابقة مصنّفة
const SUMMARY_CASES = [
  {
    history: [
      { role: 'user', text: 'مين عليه متأخرات؟' },
      { role: 'assistant', text: 'المتأخرات الحالية' },
      { role: 'user', text: 'مين غاب كتير؟' },
      { role: 'assistant', text: 'الغياب المتكرر' },
    ],
    message: 'لخّص اللي عملناه',
    groups: oneGroup,
    includes: ['المتأخرات', 'الغياب'],
  },
]

function judge(step, expect) {
  if (expect === 'fallback') {
    return step.type === 'answer' && (step.options ?? []).length >= 7
  }
  if (expect.startsWith('create_alert_rule:')) {
    const min = Number(expect.slice('create_alert_rule:'.length))
    return (
      step.type === 'action' &&
      step.tool === 'create_alert_rule' &&
      step.payload?.min_absences === min
    )
  }
  if (expect === 'create_reminder') {
    return step.type === 'action' && step.tool === 'create_reminder'
  }
  if (expect === 'help') {
    return step.type === 'answer' && (step.options ?? []).some((o) => o.id === 'unpaid_students')
  }
  if (expect.startsWith('batch:')) {
    const tools = expect.slice('batch:'.length).split('+').sort()
    if (step.type !== 'action' || step.tool !== 'batch_actions') return false
    const subs = (step.payload?.steps ?? []).map((s) => s.tool).sort()
    return JSON.stringify(subs) === JSON.stringify(tools)
  }
  if (expect.startsWith('compound:')) {
    const [a, b] = expect.slice('compound:'.length).split('+')
    if (step.type === 'read') return step.tool === a || step.tool === b
    if (step.type === 'answer') {
      const ids = (step.options ?? []).map((o) => o.id)
      return ids.includes(a) && ids.includes(b)
    }
    return false
  }
  const [tool, argStr] = expect.split(':')
  if (tool === 'absence_summary') {
    if (step.type !== 'read' || step.tool !== tool) return false
    if (argStr) return step.args.min_absences === Number(argStr)
    return true
  }
  if (tool === 'generate_sessions' || tool === 'add_student') {
    return step.type === 'action' && step.tool === tool
  }
  return step.type === 'read' && step.tool === tool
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
  else misses.push(`  ✗ «${message}» → توقّع ${expect}، فعلي ${JSON.stringify(step).slice(0, 120)}`)
}
for (const c of CONTEXT_CASES) {
  const d = new DeterministicPlanner({ loadGroups: async () => c.groups, now: () => NOW })
  const history = c.history ?? [
    { role: 'user', text: c.prevUser },
    { role: 'assistant', text: c.prevAssistant },
  ]
  const step = await d.plan({ message: c.message, teacherId: TEACHER, history })
  const ok = judge(step, c.expect) && (!c.month || step.args?.month === c.month)
  if (ok) pass++
  else misses.push(`  ✗ [سياق] «${c.message}» بعد «${c.prevUser ?? 'محادثة'}» → توقّع ${c.expect}${c.month ? ` شهر ${c.month}` : ''}، فعلي ${JSON.stringify(step).slice(0, 120)}`)
}
{
  const d = new DeterministicPlanner({ loadGroups: async () => twoGroups, now: () => NOW })
  for (const [message, groups] of COMPARE_CASES) {
    const step = await d.plan({ message, teacherId: TEACHER, history: [] })
    const ok =
      step.type === 'read' &&
      step.tool === 'compare_groups' &&
      JSON.stringify([step.args.group_id_a, step.args.group_id_b].sort()) ===
        JSON.stringify([...groups].sort())
    if (ok) pass++
    else misses.push(`  ✗ [مقارنة] «${message}» → توقّع compare_groups ${groups}, فعلي ${JSON.stringify(step).slice(0, 120)}`)
  }
  for (const c of REFERENCE_CASES) {
    const history = [
      { role: 'user', text: c.prevUser },
      { role: 'assistant', text: 'نتيجة الطلب السابق' },
    ]
    const step = await d.plan({ message: c.message, teacherId: TEACHER, history })
    const ok = step.type === 'read' && step.tool === c.expect && step.args.group_id === c.group
    if (ok) pass++
    else misses.push(`  ✗ [إحالة] «${c.message}» بعد «${c.prevUser}» → توقّع ${c.expect} لمجموعة ${c.group}، فعلي ${JSON.stringify(step).slice(0, 120)}`)
  }
}
for (const c of STUDENT_CASES) {
  const d = new DeterministicPlanner({ loadGroups: async () => c.groups, now: () => NOW })
  const step = await d.plan({ message: c.message, teacherId: TEACHER, history: [] })
  const ok =
    c.expect === 'add'
      ? step.type === 'action' &&
        step.tool === 'add_student' &&
        step.payload.name === c.name &&
        step.payload.group_id === c.group
      : step.type === 'answer'
  if (ok) pass++
  else misses.push(`  ✗ [طالب] «${c.message}» → توقّع ${c.expect}${c.name ? ` «${c.name}»` : ''}، فعلي ${JSON.stringify(step).slice(0, 120)}`)
}

for (const c of MULTI_MONTH_CASES) {
  const d = new DeterministicPlanner({ loadGroups: async () => c.groups, now: () => NOW })
  const step = await d.plan({ message: c.message, teacherId: TEACHER, history: [] })
  const months =
    step.type === 'action' && step.tool === 'batch_actions'
      ? (step.payload?.steps ?? []).map((s) => s.payload?.month)
      : []
  const ok = JSON.stringify(months) === JSON.stringify(c.months)
  if (ok) pass++
  else misses.push(`  ✗ [متعدد الشهور] «${c.message}» → توقّع شهور ${c.months}، فعلي ${JSON.stringify(step).slice(0, 160)}`)
}
for (const c of MULTI_GROUP_GEN_CASES) {
  const d = new DeterministicPlanner({ loadGroups: async () => c.groups, now: () => NOW })
  const step = await d.plan({ message: c.message, teacherId: TEACHER, history: [] })
  const steps =
    step.type === 'action' && step.tool === 'batch_actions' ? (step.payload?.steps ?? []) : []
  const ok =
    steps.length === 2 &&
    JSON.stringify(steps.map((s) => s.payload?.group_id).sort()) ===
      JSON.stringify([...c.groupIds].sort()) &&
    steps.every((s) => s.tool === 'generate_sessions' && s.payload?.month === c.month)
  if (ok) pass++
  else misses.push(`  ✗ [مجموعتان] «${c.message}» → توقّع توليد ${c.groupIds} لشهر ${c.month}، فعلي ${JSON.stringify(step).slice(0, 160)}`)
}
for (const c of PARTIAL_BATCH_CASES) {
  const d = new DeterministicPlanner({ loadGroups: async () => c.groups, now: () => NOW })
  const step = await d.plan({ message: c.message, teacherId: TEACHER, history: [] })
  const steps =
    step.type === 'action' && step.tool === 'batch_actions' ? (step.payload?.steps ?? []) : []
  const skipped =
    step.type === 'action' && step.tool === 'batch_actions' ? (step.payload?.skipped ?? []) : []
  const ok =
    JSON.stringify(steps.map((s) => s.tool)) === JSON.stringify(c.steps) &&
    JSON.stringify(skipped.map((s) => s.tool).sort()) ===
      JSON.stringify([...c.skippedTools].sort()) &&
    skipped.every((s) => typeof s.reason === 'string' && s.reason.length > 0)
  if (ok) pass++
  else misses.push(`  ✗ [حزمة جزئية] «${c.message}» → توقّع خطوات ${c.steps} ومتخطّى ${c.skippedTools}، فعلي ${JSON.stringify(step).slice(0, 200)}`)
}
for (const c of SUMMARY_CASES) {
  const d = new DeterministicPlanner({ loadGroups: async () => c.groups, now: () => NOW })
  const step = await d.plan({ message: c.message, teacherId: TEACHER, history: c.history })
  const ok =
    step.type === 'answer' &&
    c.includes.every((s) => (step.text ?? '').includes(s))
  if (ok) pass++
  else misses.push(`  ✗ [تلخيص] «${c.message}» → توقّع ملخصاً فيه ${c.includes}، فعلي ${JSON.stringify(step).slice(0, 200)}`)
}

const total =
  CASES.length + CONTEXT_CASES.length + COMPARE_CASES.length + REFERENCE_CASES.length + STUDENT_CASES.length +
  MULTI_MONTH_CASES.length + MULTI_GROUP_GEN_CASES.length + PARTIAL_BATCH_CASES.length + SUMMARY_CASES.length
console.log(`\nنتيجة البطارية: ${pass}/${total} = ${((pass / total) * 100).toFixed(1)}%`)
if (misses.length > 0) {
  console.log('الإخفاقات:')
  for (const m of misses) console.log(m)
}
