// ============================================================================
// بطارية المساعد الخصومية — الجولة الثالثة (أمر المالك 2026-12-04
// «خوارزمية أقوى» + توسعة «خلي الجولة أعمق»)
// ----------------------------------------------------------------------------
// بطارية مولّدة ذاتياً بدفعات تصاعدية: بذور سليمة تُهاجَم بتشويشات
// حتمية (بذرة RNG ثابتة — نفس الحالات كل تشغيلة):
//   الموجة ١: تشويش واحد (قلب حرفين/حذف حرف/تكرار حرف/فوضى همزات
//            وتطويل/قلب كلمتين) + حالات يدوية موجّهة للقدرات الجديدة
//            (نفي/استثناء/تواريخ نسبية/عامية ثقيلة/فرانكو).
//   الموجة ٢ (أصعب): تشويشان مركّبان + خلط عربي-إنجليزي + عامية
//            أثقل + فخاخ نفي وتاريخ.
// وقسم مستقل لقياس حلقة التعلّم من التصحيحات فعلياً: «صحّح مرة في
// جلسة → اسأل تاني في جلسة جديدة» بمخزن إشارات وهمي مشترك، مع حالة
// تحكّم (تصحيح نحو النية نفسها = لا إشارة = لا تعلّم زائف).
// والجولة السابعة أضافت قسم «الاسترداد»: الحالات الثلاث التي كانت
// تسقط توضيحاً مصمماً بتشويشين مركّبين (اسم مجموعة مشوّش ×٢ +
// كلمة نية مشوّشة) صارت أهداف استرداد صريحة، مع حالات تحكّم
// سلبية: تعادل مسافة بين مرشّحين = توضيح يبقى، واسم داخل ذيل
// استثناء لا يُسترد هدفاً، واسم مختلف فعلاً يبقى «لا حلّ»،
// وكلمة نية مستردة داخل نطاق نفي تبقى مخمَدة.
// كل حالة موسومة بعائلة (صرف/إملاء/قلب/عامية/فرانكو/نفي/تاريخ/
// كيان/سياق) لتصنيف الفشل في تحليل الأخطاء.
//
// التشغيل: node scripts/assistant-adversarial-battery.mjs
// ============================================================================
import {
  DeterministicPlanner,
  normalizeArabicText,
} from '../supabase/functions/assistant-chat/core.ts'

const TEACHER = '33333333-3333-4333-8333-333333333333'
const NOW = Date.parse('2026-11-25T10:00:00Z') // أربعاء 2026-11-25

const oneGroup = [{ id: 'g-sat', name: 'مجموعة السبت' }]
const twoGroups = [
  { id: 'g-sat', name: 'مجموعة السبت' },
  { id: 'g-mon', name: 'مجموعة الاثنين' },
]

// ---------------------------------------------------------------------------
// الحُكم: نفس عقد البطارية الأساسية + توقعات بنيوية للقدرات الجديدة
// ---------------------------------------------------------------------------
function judge(step, expect) {
  if (typeof expect === 'object' && expect !== null) {
    if (expect.range) {
      return (
        step.type === 'read' &&
        step.tool === 'collection_summary' &&
        step.args.from === expect.range[0] &&
        step.args.to === expect.range[1]
      )
    }
    if (expect.briefGroups) {
      if (step.type !== 'read' || step.tool !== 'daily_brief') return false
      const ids = (step.args.groups ?? []).map((g) => g.id).sort()
      return JSON.stringify(ids) === JSON.stringify([...expect.briefGroups].sort())
    }
    if (expect.optionsGroups) {
      if (step.type !== 'answer') return false
      const ids = (step.options ?? []).map((o) => o.id).sort()
      return (
        JSON.stringify(ids) ===
        JSON.stringify(expect.optionsGroups.map((g) => `group:${g}`).sort())
      )
    }
    if (expect.readGroup) {
      const [tool, gid] = expect.readGroup
      return step.type === 'read' && step.tool === tool && step.args.group_id === gid
    }
    return false
  }
  if (expect === 'fallback') {
    return (
      step.type === 'answer' &&
      (step.options ?? []).some((o) => o.id === 'unpaid_students')
    )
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

// ---------------------------------------------------------------------------
// مولّدات التشويش — حتمية ببذرة ثابتة
// ---------------------------------------------------------------------------
function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a |= 0
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}
const rng = mulberry32(20261204)
const pick = (arr) => arr[Math.floor(rng() * arr.length)]

function longWords(msg) {
  const words = msg.split(' ')
  return words
    .map((w, i) => ({ w, i }))
    .filter(({ w }) => w.replace(/[؟?]/g, '').length >= 4)
}
/** قلب حرفين متجاورين داخل كلمة طويلة عشوائية */
function charSwap(msg) {
  const cands = longWords(msg)
  if (cands.length === 0) return msg
  const { w, i } = pick(cands)
  const at = 1 + Math.floor(rng() * (w.length - 2))
  const words = msg.split(' ')
  words[i] = w.slice(0, at) + w[at + 1] + w[at] + w.slice(at + 2)
  return words.join(' ')
}
/** حذف حرف أوسط من كلمة طويلة */
function charDrop(msg) {
  const cands = longWords(msg)
  if (cands.length === 0) return msg
  const { w, i } = pick(cands)
  const at = 1 + Math.floor(rng() * (w.length - 2))
  const words = msg.split(' ')
  words[i] = w.slice(0, at) + w.slice(at + 1)
  return words.join(' ')
}
/** تكرار حرف داخل كلمة طويلة (مدّ صوتي مكتوب) */
function charDup(msg) {
  const cands = longWords(msg)
  if (cands.length === 0) return msg
  const { w, i } = pick(cands)
  const at = 1 + Math.floor(rng() * (w.length - 2))
  const words = msg.split(' ')
  words[i] = w.slice(0, at) + w[at] + w.slice(at)
  return words.join(' ')
}
/** فوضى همزات/تاء مربوطة/تطويل — أخطاء لوحة المفاتيح الشائعة */
function hamzaChaos(msg) {
  return msg
    .replace(/ا/g, 'أ')
    .replace(/ي(?=\s|$)/g, 'ى')
    .replace(/ة/g, 'ت')
    .replace(/مجموعة/g, 'مجـموعة')
}
/** قلب كلمتين متجاورتين */
function wordSwap(msg) {
  const words = msg.split(' ')
  if (words.length < 3) return msg
  const at = Math.floor(rng() * (words.length - 1))
  ;[words[at], words[at + 1]] = [words[at + 1], words[at]]
  return words.join(' ')
}
const MUTATIONS_1 = [
  ['قلب-حرفين', charSwap, 'صرف'],
  ['حذف-حرف', charDrop, 'إملاء'],
  ['تكرار-حرف', charDup, 'إملاء'],
  ['فوضى-همزات', hamzaChaos, 'إملاء'],
  ['قلب-كلمتين', wordSwap, 'قلب'],
]
const MUTATIONS_2 = [
  ['قلب+حذف', (m) => charDrop(charSwap(m)), 'صرف'],
  ['همزات+قلب', (m) => wordSwap(hamzaChaos(m)), 'إملاء'],
  ['تكرار+حذف', (m) => charDrop(charDup(m)), 'إملاء'],
]

// ---------------------------------------------------------------------------
// البذور والحالات اليدوية
// ---------------------------------------------------------------------------
const SEEDS = [
  ['مين عليه متأخرات؟', 'unpaid_students'],
  ['مين غاب كتير؟', 'absence_summary'],
  ['حصلت كام الشهر ده؟', 'collection_summary'],
  ['واجب مجموعة السبت', 'homework_summary'],
  ['حصص مجموعة السبت الشهر ده', 'sessions_overview'],
  ['ملخص اليوم', 'daily_brief'],
  ['ضيف طالب كريم سامي في مجموعة السبت', 'add_student'],
  ['ولد حصص مجموعة السبت الشهر الجاي', 'generate_sessions'],
  ['تقرير مجموعة السبت', 'group_report'],
  ['مين اتاخر في الدفع؟', 'unpaid_students'],
  // الجولة الخامسة: بذور الواجب/التنبيهات/المتأخرات بشهر صريح —
  // تغطية موجات التشويش لنيّات لم تكن بذوراً من قبل
  ['مين سلم الواجب؟', 'homework_summary'],
  ['ايه اخبار التنبيهات؟', 'alert_status'],
  ['مين اللي مدفعش الشهر ده؟', 'unpaid_students'],
]

const HAND_WAVE1 = [
  // نفي وشرط: المنفيّ يُخمَد والمُثبَت يُوجَّه
  ['مش عايز الغايبين، عايز أعرف مين عليه فلوس', 'unpaid_students', 'نفي'],
  ['مش عايز المتأخرين في الدفع، وريني مين غاب كتير', 'absence_summary', 'نفي'],
  ['مش عايز ملخص الغياب خالص', 'fallback', 'نفي'],
  ['مش طالب حصص، طالب أعرف مين مادفعش', 'unpaid_students', 'نفي'],
  // استثناء: ملخص اليوم بلا المجموعة المستثناة
  ['ملخص اليوم إلا مجموعة السبت', { briefGroups: ['g-mon'] }, 'كيان'],
  ['ملخص اليوم ما عدا مجموعة الاثنين', { briefGroups: ['g-sat'] }, 'كيان'],
  ['ملخص اليوم لكل المجموعات غير مجموعة السبت', { briefGroups: ['g-mon'] }, 'كيان'],
  // تواريخ نسبية على التحصيل
  ['حصلت كام امبارح؟', { range: ['2026-11-24', '2026-11-24'] }, 'تاريخ'],
  ['حصلت كام النهارده؟', { range: ['2026-11-25', '2026-11-25'] }, 'تاريخ'],
  ['حصلت كام من 3 ايام؟', { range: ['2026-11-22', '2026-11-25'] }, 'تاريخ'],
  ['ايرادات الاسبوع ده كام؟', { range: ['2026-11-21', '2026-11-25'] }, 'تاريخ'],
  ['حصلت كام من اول الشهر؟', { range: ['2026-11-01', '2026-11-25'] }, 'تاريخ'],
  ['حصلت كام الاسبوع اللي فات؟', { range: ['2026-11-14', '2026-11-20'] }, 'تاريخ'],
  // عامية ثقيلة
  ['الواد اللي مبيجيش خالص غاب كام مرة؟', 'absence_summary', 'عامية'],
  ['عاوز اشوف اللي لسه مادفعوش حاجة', 'unpaid_students', 'عامية'],
  ['هاتلي كشف اللي بيغيبوا على طول', 'absence_summary', 'عامية'],
  ['لمينا قد ايه الشهر ده؟', 'collection_summary', 'عامية'],
  ['العيال بتوع السبت عملوا الواجب ولا لأ؟', 'homework_summary', 'عامية'],
  // فرانكو (حروف لاتينية) — هجوم معروف الصعوبة
  ['meen elly ma dafa3sh?', 'unpaid_students', 'فرانكو'],
  ['meen gheeb kteer?', 'absence_summary', 'فرانكو'],
  ['hasalt kam elshahr da?', 'collection_summary', 'فرانكو'],
]

const HAND_WAVE2 = [
  // خلط عربي-إنجليزي: الجزء العربي يحمل النية
  ['show me مين غاب كتير', 'absence_summary', 'خلط'],
  ['plz وريني المتأخرات', 'unpaid_students', 'خلط'],
  ['عايز report عن مجموعة السبت', 'group_report', 'خلط'],
  // عامية أثقل وتراكيب ملتوية
  ['الواد ده على طول بيغيب، غاب ييجي كام مرة؟', 'absence_summary', 'عامية'],
  ['فيه عيال مابتجيش بقالها فترة، مين دول؟', 'absence_summary', 'عامية'],
  ['الفلوس اللي لسه بره عند الطلاب قد ايه؟', 'unpaid_students', 'عامية'],
  // فخاخ نفي وتاريخ أصعب
  ['مش عايز أعرف مين غاب، عايز أعرف حصلت كام امبارح', { range: ['2026-11-24', '2026-11-24'] }, 'نفي'],
  ['لا مش المتأخرات، قصدي التحصيل بتاع الاسبوع ده', { range: ['2026-11-21', '2026-11-25'] }, 'نفي'],
  ['حصلت كام من يومين؟', { range: ['2026-11-23', '2026-11-25'] }, 'تاريخ'],
  ['لميت كام في اخر 5 ايام؟', { range: ['2026-11-21', '2026-11-25'] }, 'تاريخ'],
]

// حالات استثناء بمجموعتين (تُشغَّل بسياق السنتر الثنائي)
const HAND_TWO_GROUPS = [
  // بقية واحدة بعد الاستثناء = تُنفَّذ عليها مباشرة (لا سؤال زائد)
  ['حصص كل المجموعات إلا مجموعة السبت', { readGroup: ['sessions_overview', 'g-mon'] }, 'كيان'],
  ['واجب كل المجموعات إلا مجموعة الاثنين', 'homework_summary', 'كيان'],
  ['تقرير كل المجموعات ما عدا مجموعة السبت', { readGroup: ['group_report', 'g-mon'] }, 'كيان'],
]

// الموجة ٣ (الجولة الخامسة): لهجة صعيدية + كلمات ملتصقة + أخطاء
// إملائية شائعة + خلط فرانكو-عربي في الجملة + فخاخ نفي/تاريخ جديدة
const HAND_WAVE3 = [
  // صعيدي: دلوك/العيال/صيغ المحافظات للنيّات الكبرى
  ['مين لسه ما دفعش لحد دلوك؟', 'unpaid_students', 'صعيدي'],
  ['عاوز أعرف مين بيغيب كتير من العيال', 'absence_summary', 'صعيدي'],
  ['جمعنا كام الشهر ده يا مستر؟', 'collection_summary', 'صعيدي'],
  ['مين عليه فلوس من العيال لحد دلوك؟', 'unpaid_students', 'صعيدي'],
  ['العيال سلمت الواجب ولا لسه؟', 'homework_summary', 'صعيدي'],
  ['ايه أخبار الغياب عندنا؟', 'absence_summary', 'صعيدي'],
  ['الفلوس اللي لسه بره عند العيال كام؟', 'unpaid_students', 'صعيدي'],
  ['مين اتأخر في دفع المصاريف؟', 'unpaid_students', 'صعيدي'],
  // كلمات ملتصقة: التصاق فعل الطلب أو «مين» بما بعده
  ['عايزاعرف مين عليه متأخرات', 'unpaid_students', 'لصق'],
  ['حصلتكام الشهر ده؟', 'collection_summary', 'لصق'],
  ['ورينيالمتاخرين', 'unpaid_students', 'لصق'],
  ['عايزاشوف الغايبين', 'absence_summary', 'لصق'],
  ['ميناللي مدفعش؟', 'unpaid_students', 'لصق'],
  ['هاتليالغايبين', 'absence_summary', 'لصق'],
  // أخطاء إملائية: همزات/ة-ه/ي-ى/تكرار حرف/كلمة ملتصقة
  ['مين غاب كتيررر؟', 'absence_summary', 'إملاء'],
  ['المتأخرين فى الدفع مين؟', 'unpaid_students', 'إملاء'],
  ['حصّلت كام الشهرده؟', 'collection_summary', 'إملاء'],
  ['أخبار الغايبين إيه؟', 'absence_summary', 'إملاء'],
  ['مين علية فلوس؟', 'unpaid_students', 'إملاء'],
  ['الواجب بتاع مجموعة السبت اتسلم ولا لسه؟', 'homework_summary', 'إملاء'],
  // خلط فرانكو + عربي في الجملة الواحدة
  ['meen غاب kteer?', 'absence_summary', 'خلط'],
  ['hasalt كام elshahr da?', 'collection_summary', 'خلط'],
  ['مين ma dafa3sh?', 'unpaid_students', 'خلط'],
  ['وريني el mota2akhereen', 'unpaid_students', 'خلط'],
  // فخاخ: نفي يخمّد نية ويحرّر أخرى/عدد بالحروف/غياب بتاريخ نسبي
  ['مش عايز أعرف حصص النهارده، عايز ملخص اليوم', 'daily_brief', 'نفي'],
  ['حصلت كام من تلات ايام؟', { range: ['2026-11-22', '2026-11-25'] }, 'تاريخ'],
  ['مين غاب النهارده؟', 'absence_summary', 'تاريخ'],
  ['عايز أعرف مين مبيجيش بقاله فترة طويلة', 'absence_summary', 'عامية'],
]

// حالات سياقية (الجولة الخامسة): متابعات مجتزأة تُحَلّ من المحادثة
// — [طلب سابق، الرسالة، التوقع، المجموعات؟] (الافتراضي: مجموعة واحدة)
const HAND_HISTORY = [
  ['حصص مجموعة السبت الشهر ده', 'والشهر اللي فات؟', 'sessions_overview', 'سياق'],
  ['تقرير مجموعة السبت الشهر ده', 'والشهر اللي فات؟', 'group_report', 'سياق'],
  ['مين غاب أكتر من 3 مرات؟', 'والباقي؟', 'absence_summary:1', 'سياق'],
  ['مين غاب أكتر من خمس مرات؟', 'كلهم؟', 'absence_summary:1', 'سياق'],
  ['واجب مجموعة السبت', 'طب والتانية؟', 'homework_summary', 'سياق', 'two'],
  ['حصّلت كام الشهر ده؟', 'والاسبوع اللي فات؟', { range: ['2026-11-14', '2026-11-20'] }, 'سياق'],
  ['hasalt kam elshahr da?', 'wel shahr elly fat?', 'collection_summary', 'سياق'],
  ['مين غاب كتير؟', 'والباقي؟', 'absence_summary:1', 'سياق'],
  ['ولد حصص مجموعة السبت', 'الشهر الجاي', 'generate_sessions', 'سياق'],
  ['الواجب', 'مجموعة الاثنين', 'homework_summary', 'سياق', 'two'],
]

// ---------------------------------------------------------------------------
// التشغيل
// ---------------------------------------------------------------------------
async function runCases(cases, groups) {
  const det = new DeterministicPlanner({ loadGroups: async () => groups, now: () => NOW })
  let pass = 0
  const misses = []
  for (const c of cases) {
    const step = await det.plan({ message: c.msg, teacherId: TEACHER, history: [] })
    if (judge(step, c.expect)) pass++
    else {
      misses.push(
        `  ✗ [${c.family}/${c.mut}] «${c.msg}» → توقّع ${JSON.stringify(c.expect)}، فعلي ${JSON.stringify(step).slice(0, 130)}`,
      )
    }
  }
  return { pass, total: cases.length, misses }
}

function buildWave(seeds, mutations, hand, waveName) {
  const cases = []
  for (const [msg, expect] of seeds) {
    cases.push({ msg, expect, mut: 'بذرة', family: 'سليم' })
    for (const [mutName, fn, family] of mutations) {
      cases.push({ msg: fn(msg), expect, mut: `${waveName}/${mutName}`, family })
    }
  }
  for (const [msg, expect, family] of hand) {
    cases.push({ msg, expect, mut: waveName, family })
  }
  return cases
}

const wave1 = buildWave(SEEDS, MUTATIONS_1, HAND_WAVE1, 'موجة١')
const wave2 = buildWave(SEEDS, MUTATIONS_2, HAND_WAVE2, 'موجة٢')

// حالات الاستثناء تحتاج مجموعتين؛ الباقي بمجموعة السنتر الواحدة
async function runWave(cases) {
  const needsTwo = cases.filter((c) => typeof c.expect === 'object' && c.expect !== null && c.expect.briefGroups)
  const rest = cases.filter((c) => !needsTwo.includes(c))
  const a = await runCases(rest, oneGroup)
  const b = await runCases(needsTwo, twoGroups)
  return { pass: a.pass + b.pass, total: a.total + b.total, misses: [...a.misses, ...b.misses] }
}

const r1 = await runWave(wave1)
console.log(`\nالموجة ١ (تشويش واحد + يدوي): ${r1.pass}/${r1.total} = ${((r1.pass / r1.total) * 100).toFixed(1)}%`)
for (const m of r1.misses) console.log(m)

const r2 = await runWave(wave2)
console.log(`\nالموجة ٢ (تشويش مركّب + أصعب): ${r2.pass}/${r2.total} = ${((r2.pass / r2.total) * 100).toFixed(1)}%`)
for (const m of r2.misses) console.log(m)

const twoGroupCases = HAND_TWO_GROUPS.map(([msg, expect, family]) => ({
  msg,
  expect,
  mut: 'ثنائي',
  family,
}))
const r3 = await runCases(twoGroupCases, twoGroups)
console.log(`\nحالات الاستثناء الثنائية: ${r3.pass}/${r3.total} = ${((r3.pass / r3.total) * 100).toFixed(1)}%`)
for (const m of r3.misses) console.log(m)

const wave3Cases = HAND_WAVE3.map(([msg, expect, family]) => ({
  msg,
  expect,
  mut: 'موجة٣',
  family,
}))
const r4 = await runCases(wave3Cases, oneGroup)
console.log(`\nالموجة ٣ (صعيدي/لصق/إملاء/خلط — الجولة الخامسة): ${r4.pass}/${r4.total} = ${((r4.pass / r4.total) * 100).toFixed(1)}%`)
for (const m of r4.misses) console.log(m)

// الحالات السياقية: تُشغَّل بسجل محادثة (طلب سابق + رد مساعد)
async function runHistoryCases() {
  let pass = 0
  const misses = []
  for (const [prevUser, msg, expect, family, scope] of HAND_HISTORY) {
    const groups = scope === 'two' ? twoGroups : oneGroup
    const det = new DeterministicPlanner({ loadGroups: async () => groups, now: () => NOW })
    const history = [
      { role: 'user', text: prevUser },
      { role: 'assistant', text: 'نتيجة الطلب السابق' },
    ]
    const step = await det.plan({ message: msg, teacherId: TEACHER, history })
    if (judge(step, expect)) pass++
    else {
      misses.push(
        `  ✗ [${family}/سياق] «${msg}» بعد «${prevUser}» → توقّع ${JSON.stringify(expect)}، فعلي ${JSON.stringify(step).slice(0, 130)}`,
      )
    }
  }
  return { pass, total: HAND_HISTORY.length, misses }
}
const r5 = await runHistoryCases()
console.log(`\nحالات السياق (متابعات مجتزأة — الجولة الخامسة): ${r5.pass}/${r5.total} = ${((r5.pass / r5.total) * 100).toFixed(1)}%`)
for (const m of r5.misses) console.log(m)

// ---------------------------------------------------------------------------
// قسم الاسترداد (الجولة السابعة): كيان مشوّش بتشويشين مركّبين في
// خانة التسمية الصريحة يُسترد لمرشّح وحيد قوي (قراءةً مع سطر فهم
// مُظهَر، وكتابةً عبر بطاقة الاقتراح) — وحالات التحكّم تثبت أن
// الغموض الحقيقي والاستثناء والاسم المختلف والنفي كلها تبقى كما
// كانت: توضيح/تخميد، لا تخمين.
// [الرسالة، التوقع، العائلة، نطاق المجموعات]
// ---------------------------------------------------------------------------
const manaGroups = [
  { id: 'g-manal', name: 'مجموعة المنال' },
  { id: 'g-manar', name: 'مجموعة المنار' },
]
const HAND_RECOVERY = [
  // استرداد إيجابي: قراءات على المرشّح المسترد
  ['حصص مجموعة استب الشهر ده', { readGroup: ['sessions_overview', 'g-sat'] }, 'استرداد', 'one'],
  ['تقرير مجموعة ابست', { readGroup: ['group_report', 'g-sat'] }, 'استرداد', 'one'],
  ['واجب مجموعة ابست', { readGroup: ['homework_summary', 'g-sat'] }, 'استرداد', 'two'],
  ['واجب مجموعة الاثن', { readGroup: ['homework_summary', 'g-mon'] }, 'استرداد', 'two'],
  // استرداد إيجابي: كتابة — الخطوة إجراء اقتراحي (بطاقة تأكيد باسم
  // المجموعة المحلولة) لا تنفيذ صامت
  ['ولد حصص مجموعة استب الشهر الجاي', 'generate_sessions', 'استرداد', 'two'],
  ['ضيف طالب كريم سامي في مجموعة ابست', 'add_student', 'استرداد', 'one'],
  // تحكّم: مسافة تشويش متعادلة بين مرشّحين متقاربين = التوضيح يبقى
  ['واجب مجموعة المنا', { optionsGroups: ['g-manal', 'g-manar'] }, 'تحكم', 'mana'],
  // تحكّم: اسم مشوّش داخل ذيل استثناء لا يُسترد هدفاً للطلب
  ['واجب كل المجموعات إلا مجموعة ابست', { optionsGroups: ['g-sat', 'g-mon'] }, 'تحكم', 'two'],
  // تحكّم: اسم مختلف فعلاً (مسافة ٣) يبقى «لا حلّ» ولو المجموعة وحيدة
  ['واجب مجموعة الشمس', { optionsGroups: ['g-sat'] }, 'تحكم', 'one'],
  // تحكّم: كلمة نية مستردة («ااوجب») داخل نطاق نفي تبقى مخمَدة
  ['مش عايز ااوجب، عايز الغايبين', 'absence_summary', 'تحكم', 'one'],
]
async function runRecoveryCases() {
  const scopes = { one: oneGroup, two: twoGroups, mana: manaGroups }
  let pass = 0
  const misses = []
  for (const scope of Object.keys(scopes)) {
    const cases = HAND_RECOVERY.filter((c) => c[3] === scope).map(
      ([msg, expect, family]) => ({ msg, expect, mut: 'استرداد', family }),
    )
    if (cases.length === 0) continue
    const r = await runCases(cases, scopes[scope])
    pass += r.pass
    misses.push(...r.misses)
  }
  return { pass, total: HAND_RECOVERY.length, misses }
}
const r6 = await runRecoveryCases()
console.log(`\nقسم الاسترداد (الجولة السابعة): ${r6.pass}/${r6.total} = ${((r6.pass / r6.total) * 100).toFixed(1)}%`)
for (const m of r6.misses) console.log(m)

// ---------------------------------------------------------------------------
// قسم التعلّم من التصحيحات — قياس فعلي عبر الجلسات
// ---------------------------------------------------------------------------
function makeCorrectionStore() {
  const rows = new Map()
  return {
    rows,
    deps: {
      loadIntentCorrections: async () =>
        [...rows.values()].map((r) => ({ ...r })),
      recordIntentCorrection: async (_teacherId, fromIntent, toIntent) => {
        const key = `${fromIntent}→${toIntent}`
        const cur = rows.get(key)
        if (cur) cur.hits++
        else rows.set(key, { from_intent: fromIntent, to_intent: toIntent, hits: 1 })
      },
    },
  }
}
const learnResults = []
{
  // السيناريو: تعادل «ديون وتغيب» → تصحيح نحو الغياب → جلسة جديدة
  const store = makeCorrectionStore()
  const mk = () =>
    new DeterministicPlanner({
      loadGroups: async () => oneGroup,
      now: () => NOW,
      ...store.deps,
    })
  const s1 = await mk().plan({ message: 'ديون وتغيب الطلاب', teacherId: TEACHER, history: [] })
  learnResults.push([
    'جلسة ١: التعادل يبقى توضيحاً قبل أي تعلّم',
    s1.type === 'answer' && (s1.options ?? []).length >= 2,
    JSON.stringify(s1).slice(0, 110),
  ])
  const s2 = await mk().plan({
    message: 'لا قصدي الغايبين',
    teacherId: TEACHER,
    history: [
      { role: 'user', text: 'ديون وتغيب الطلاب' },
      { role: 'assistant', text: 'الصياغة دي قريبة من أكتر من أمر' },
    ],
  })
  learnResults.push([
    'جلسة ١: التصحيح نفسه يُوجَّه للغياب',
    s2.type === 'read' && s2.tool === 'absence_summary',
    JSON.stringify(s2).slice(0, 110),
  ])
  learnResults.push([
    'الإشارة اتحفظت (unpaid_students ← absence_summary)',
    [...store.rows.values()].some(
      (r) => r.from_intent === 'unpaid_students' && r.to_intent === 'absence_summary',
    ),
    JSON.stringify([...store.rows.values()]),
  ])
  const s3 = await mk().plan({ message: 'ديون وتغيب الطلاب', teacherId: TEACHER, history: [] })
  learnResults.push([
    'جلسة ٢: نفس العبارة الغامضة تُوجَّه للمتعلَّم بلا توضيح',
    s3.type === 'read' && s3.tool === 'absence_summary',
    JSON.stringify(s3).slice(0, 110),
  ])
  // تحكّم: تصحيح نحو النية الأعلى نفسها = لا إشارة = لا تغيير
  const ctrl = makeCorrectionStore()
  const mkc = () =>
    new DeterministicPlanner({
      loadGroups: async () => oneGroup,
      now: () => NOW,
      ...ctrl.deps,
    })
  await mkc().plan({
    message: 'لا قصدي الديون',
    teacherId: TEACHER,
    history: [
      { role: 'user', text: 'ديون وتغيب الطلاب' },
      { role: 'assistant', text: 'الصياغة دي قريبة من أكتر من أمر' },
    ],
  })
  const c2 = await mkc().plan({ message: 'ديون وتغيب الطلاب', teacherId: TEACHER, history: [] })
  learnResults.push([
    'تحكّم: تصحيح نحو الأعلى نفسه لا يصنع إشارة ولا يغيّر التعادل',
    ctrl.rows.size === 0 && c2.type === 'answer',
    `rows=${ctrl.rows.size} step=${JSON.stringify(c2).slice(0, 80)}`,
  ])
  // تحكّم ٢: مدرّس آخر بلا إشارات لا يتأثر بتعلّم غيره (العزل في
  // الاختبار = مخزن منفصل؛ في الإنتاج يفرضه RLS وRPC المحروسة)
  const other = makeCorrectionStore()
  const o1 = await new DeterministicPlanner({
    loadGroups: async () => oneGroup,
    now: () => NOW,
    ...other.deps,
  }).plan({ message: 'ديون وتغيب الطلاب', teacherId: 'other-teacher', history: [] })
  learnResults.push([
    'تحكّم ٢: بلا إشارات محفوظة يبقى التعادل توضيحاً',
    o1.type === 'answer',
    JSON.stringify(o1).slice(0, 80),
  ])
}
let learnPass = 0
console.log('\nقياس حلقة التعلّم من التصحيحات:')
for (const [name, ok, detail] of learnResults) {
  if (ok) learnPass++
  console.log(`  ${ok ? '✓' : '✗'} ${name}${ok ? '' : ` — ${detail}`}`)
}
console.log(`  النتيجة: ${learnPass}/${learnResults.length}`)

const totalPass = r1.pass + r2.pass + r3.pass + r4.pass + r5.pass + r6.pass
const totalAll = r1.total + r2.total + r3.total + r4.total + r5.total + r6.total
console.log(
  `\nإجمالي الخصومية: ${totalPass}/${totalAll} = ${((totalPass / totalAll) * 100).toFixed(1)}% · تعلّم: ${learnPass}/${learnResults.length}`,
)
// تلميح للتحليل: normalizeArabicText متاحة للفحص اليدوي عند الحاجة
void normalizeArabicText
