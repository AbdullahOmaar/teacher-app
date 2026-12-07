// ============================================================================
// بطارية ذاكرة المساعد الدائمة (0131 — بند تحسينات المالك ٢)
// ----------------------------------------------------------------------------
// ثلاث طبقات قياس:
// أ) توجيه المخطط الحتمي لأوامر الذاكرة (عربي + فرانكو): تذكّر صريح،
//    نسيان (بالمفتاح/بالمطابقة/الكل/لا مطابقة)، اسم مفضل، وعرض.
// ب) محاكاة جلستين كاملة عبر handleAssistantChat باعتماديات وهمية فوق
//    مخزن ذاكرة مشترك: جلسة ١ تحفظ → جلسة ٢ (مخطط واعتماديات جديدة)
//    ترى البند في «إنت فاكر عني إيه؟» — ثم نسيانه من جلسة ٢.
// ج) حقن السياق: كتلة الذاكرة في موجّه النظام (buildSystemPrompt) وفي
//    طلب المزوّد المبني (buildProviderRequest) تحمل البند المحفوظ.
//
// التشغيل: node scripts/assistant-memory-battery.mjs
// ============================================================================
import {
  DeterministicPlanner,
  buildProviderRequest,
  buildSystemPrompt,
  handleAssistantChat,
} from '../supabase/functions/assistant-chat/core.ts'

const TEACHER = '33333333-3333-4333-8333-333333333333'
const GROUP = '44444444-4444-4444-8444-444444444444'
const NOW = Date.parse('2026-12-05T10:00:00Z')
const oneGroup = [{ id: GROUP, name: 'مجموعة السبت' }]

let pass = 0
let total = 0
const misses = []
function check(name, ok, detail = '') {
  total++
  if (ok) pass++
  else misses.push(`  ✗ ${name}${detail ? ` — ${detail}` : ''}`)
}

// ---------------------------------------------------------------------------
// أ) توجيه المخطط
// ---------------------------------------------------------------------------
const seedItems = [
  {
    id: 'm1',
    mem_key: 'الاسم المفضل',
    mem_value: 'أبو كريم',
    source: 'explicit',
    updated_at: '2026-12-04T10:00:00Z',
  },
  {
    id: 'm2',
    mem_key: 'حصتي المفضلة يوم',
    mem_value: 'حصتي المفضلة يوم السبت',
    source: 'explicit',
    updated_at: '2026-12-03T10:00:00Z',
  },
]
const det = new DeterministicPlanner({
  loadGroups: async () => oneGroup,
  loadTeacherMemory: async () => seedItems,
  now: () => NOW,
})
const plan = (message) => det.plan({ message, teacherId: TEACHER, history: [] })

// [الرسالة، نوع الخطوة، الأداة، فحص إضافي على الحمولة]
const PLAN_CASES = [
  ['افتكر إن الامتحانات قربت', 'action', 'memory_remember', (s) => s.payload.mem_value.includes('الامتحانات')],
  ['خليك فاكر إن أولياء الأمور بيحبوا التقرير الشهري', 'action', 'memory_remember', (s) => s.payload.mem_value.includes('التقرير الشهري')],
  ['افتكر: الواتساب: 01001234567', 'action', 'memory_remember', (s) => s.payload.mem_key === 'الواتساب' && s.payload.mem_value === '01001234567'],
  ['افتكر إن', 'answer', null, (s) => s.text.includes('أفتكر إيه')],
  ['انسَ الاسم المفضل', 'action', 'memory_forget', (s) => s.payload.mem_key === 'الاسم المفضل'],
  ['انسَ حصتي المفضلة', 'action', 'memory_forget', (s) => s.payload.mem_key === 'حصتي المفضلة يوم'],
  ['انسَ الكل', 'action', 'memory_forget', (s) => s.payload.mem_key === null],
  ['انسَ حاجة مش موجودة', 'answer', null, (s) => s.text.includes('مش لاقي')],
  ['ناديني مستر أحمد', 'action', 'memory_remember', (s) => s.payload.mem_key === 'الاسم المفضل' && s.payload.mem_value.includes('مستر أحمد')],
  ['إنت فاكر عني إيه؟', 'read', 'memory_list', () => true],
  // فرانكو
  ['eftker en el emtehanat orayeba', 'action', 'memory_remember', () => true],
  ['faker 3any eh?', 'read', 'memory_list', () => true],
]
for (const [message, type, tool, extra] of PLAN_CASES) {
  const step = await plan(message)
  const ok =
    step.type === type &&
    (tool === null || step.tool === tool) &&
    (extra ? extra(step) : true)
  check(`توجيه «${message}»`, ok, JSON.stringify(step).slice(0, 140))
}

// ---------------------------------------------------------------------------
// ب) محاكاة جلستين عبر المعالج الكامل
// ---------------------------------------------------------------------------
const store = new Map() // mem_key -> row
const proposals = new Map() // run_id -> {teacher_id, tool, payload, payload_hash}
let seq = 0
function makeDeps() {
  return {
    getUserId: async () => 'user-1',
    getCallerContext: async () => ({ role: 'owner', permissions: {} }),
    fetchBalances: async () => [],
    fetchStudents: async () => [],
    fetchAttendance: async () => [],
    fetchPayments: async () => [],
    fetchGroup: async () => null,
    insertStudent: async () => ({ student_id: 's1' }),
    beginRead: async () => `run-${++seq}`,
    createProposal: async (teacherId, tool, _request, payload, payloadHash) => {
      const id = `run-${++seq}`
      proposals.set(id, { teacher_id: teacherId, tool, payload, payload_hash: payloadHash })
      return { id, payload_hash: payloadHash, expires_at: '2027-01-01T00:00:00Z' }
    },
    confirmProposal: async (runId, payloadHash) => {
      const p = proposals.get(runId)
      if (!p || p.payload_hash !== payloadHash) return { ok: false, error: 'hash mismatch' }
      return { ok: true, teacher_id: p.teacher_id, tool: p.tool, payload: p.payload }
    },
    completeRun: async () => true,
    cancelRun: async () => ({ ok: true }),
    fetchGroupSessions: async () => [],
    fetchHomeworkMarks: async () => [],
    fetchSessionsInMonth: async () => [],
    fetchSession: async () => null,
    fetchStudentById: async () => null,
    setHomeworkMark: async () => {},
    generateGroupSessions: async () => 0,
    encryptApiKey: async () => ({ ciphertext: '', iv: '' }),
    saveProviderKey: async () => null,
    providerKeyStatus: async () => null,
    deleteProviderKey: async () => false,
    readProviderKeyRow: async () => null,
    listTeacherMemory: async () =>
      [...store.values()].sort((a, b) => b.updated_at.localeCompare(a.updated_at)),
    upsertTeacherMemory: async (_t, memKey, memValue, source) => {
      const row = {
        id: `m-${memKey}`,
        mem_key: memKey,
        mem_value: memValue,
        source,
        updated_at: new Date(NOW + seq).toISOString(),
      }
      store.set(memKey, row)
      return { id: row.id }
    },
    deleteTeacherMemory: async (_t, memKey) => {
      if (memKey === null) {
        const n = store.size
        store.clear()
        return n
      }
      return store.delete(memKey) ? 1 : 0
    },
    now: () => NOW,
  }
}
function makePlanner() {
  return new DeterministicPlanner({
    loadGroups: async () => oneGroup,
    loadTeacherMemory: async () =>
      [...store.values()].sort((a, b) => b.updated_at.localeCompare(a.updated_at)),
    now: () => NOW,
  })
}
const ENV = { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }
async function call(body, planner, deps) {
  const req = new Request('http://local/assistant-chat', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
  const res = await handleAssistantChat(req, ENV, deps, planner, () => {})
  return { status: res.status, json: await res.json() }
}

// جلسة ١: حفظ صريح + تأكيد
{
  const deps = makeDeps()
  const planner = makePlanner()
  const proposed = await call(
    { action: 'message', teacher_id: TEACHER, message: 'افتكر إن حصتي المفضلة يوم السبت', history: [] },
    planner,
    deps,
  )
  check(
    'جلسة١: التذكّر يُقترح كبطاقة تأكيد',
    proposed.json.status === 'proposed' && proposed.json.tool === 'memory_remember',
    JSON.stringify(proposed.json).slice(0, 140),
  )
  const executed = await call(
    {
      action: 'confirm',
      teacher_id: TEACHER,
      run_id: proposed.json.run_id,
      payload_hash: proposed.json.payload_hash,
    },
    planner,
    deps,
  )
  check(
    'جلسة١: التأكيد ينفّذ الحفظ',
    executed.json.status === 'executed' && store.size === 1,
    JSON.stringify(executed.json).slice(0, 140),
  )
  check(
    'جلسة١: رد التنفيذ يحمل زر «انسَ ده»',
    Array.isArray(executed.json.options) &&
      executed.json.options.some((o) => o.id === 'memory_forget_last'),
    JSON.stringify(executed.json.options ?? null),
  )
}

// جلسة ٢: مخطط واعتماديات جديدة فوق نفس المخزن — الذاكرة تعبر الجلسات
{
  const deps = makeDeps()
  const planner = makePlanner()
  const listed = await call(
    { action: 'message', teacher_id: TEACHER, message: 'إنت فاكر عني إيه؟', history: [] },
    planner,
    deps,
  )
  check(
    'جلسة٢: العرض يرى بند الجلسة الأولى',
    listed.json.status === 'answered' &&
      listed.json.tool === 'memory_list' &&
      String(listed.json.answer_text ?? '').includes('حصتي المفضلة يوم السبت'),
    JSON.stringify(listed.json).slice(0, 200),
  )
  check(
    'جلسة٢: العرض يحمل أزرار نسيان',
    Array.isArray(listed.json.options) &&
      listed.json.options.some((o) => o.message.startsWith('انسَ')),
    JSON.stringify(listed.json.options ?? null).slice(0, 140),
  )
  // النسيان من الجلسة الثانية بنفس السيناريو
  const forget = await call(
    { action: 'message', teacher_id: TEACHER, message: 'انسَ حصتي المفضلة', history: [] },
    planner,
    deps,
  )
  const forgotten = await call(
    {
      action: 'confirm',
      teacher_id: TEACHER,
      run_id: forget.json.run_id,
      payload_hash: forget.json.payload_hash,
    },
    planner,
    deps,
  )
  check(
    'جلسة٢: النسيان المؤكد يفرّغ الذاكرة',
    forgotten.json.status === 'executed' && store.size === 0,
    JSON.stringify(forgotten.json).slice(0, 140),
  )
}

// ---------------------------------------------------------------------------
// ج) حقن السياق
// ---------------------------------------------------------------------------
{
  const items = [
    {
      id: 'm9',
      mem_key: 'الاسم المفضل',
      mem_value: 'أبو كريم',
      source: 'explicit',
      updated_at: '2026-12-05T09:00:00Z',
    },
  ]
  const prompt = buildSystemPrompt(oneGroup, items)
  check('حقن: موجّه النظام يحمل بند الذاكرة', prompt.includes('الاسم المفضل: أبو كريم'))
  const req = buildProviderRequest(
    { provider: 'openai', model: 'gpt-4o-mini', base_url: null, api_key: 'sk-test', source: 'byok' },
    { message: 'مين غاب كتير؟', teacherId: TEACHER, history: [] },
    oneGroup,
    items,
  )
  check(
    'حقن: طلب المزوّد يحمل بند الذاكرة في نظامه',
    JSON.stringify(req.body).includes('أبو كريم'),
  )
  const emptyPrompt = buildSystemPrompt(oneGroup, [])
  check('حقن: ذاكرة فارغة = لا قسم ذاكرة', !emptyPrompt.includes('ذاكرة دائمة'))
}

console.log(
  `\nنتيجة بطارية ذاكرة المساعد: ${pass}/${total} = ${((pass / total) * 100).toFixed(1)}%`,
)
if (misses.length > 0) {
  console.log('الإخفاقات:')
  for (const m of misses) console.log(m)
  process.exitCode = 1
}
