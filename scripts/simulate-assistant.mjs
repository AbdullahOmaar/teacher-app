// ============================================================================
// محاكاة محلية كاملة لدالة assistant-chat (Phase 2 T6 — خطة ب، مهاجرة 0048)
// ----------------------------------------------------------------------------
// تشغّل نفس core.ts الذي يعمل في الإنتاج حرفياً، مع اعتماديات وهمية في
// الذاكرة تحاكي عقد دوال RPC في 0048 (حارس الممثل، ربط الهاش، الانتهاء،
// انتقالات الحالة) — بلا أي اتصال بـ Supabase أو أي مزوّد ذكاء. سلوك
// الدوال الحية نفسه تغطيه اختبارات التفويض (scripts/authz_tests.py).
//
// تغطي: Kill switch ‏503 بلا أثر، بلا JWT ‏401، غريب 403، قراءات حتمية
// (متأخرات/غياب/تحصيل) بأرقام محسوبة يدوياً، بوابات الصلاحيات (عضو بلا
// can_view_money لا يلمس البيانات المالية أصلاً)، دوال الحساب النقية،
// ثبات هاش الحمولة ضد ترتيب المفاتيح، ودورة التأكيد كاملة: اقتراح بلا
// أي كتابة ← تأكيد بهاش خاطئ مرفوض ← إيقاف = صفر كتابات ← اقتراح جديد
// ← تأكيد صحيح ينفّذ مرة واحدة ← مقترح منتهٍ مرفوض ← إلغاء = صفر
// كتابات ← فشل إعادة التحقق (مجموعة حُذفت) يغلق التشغيل failed بلا كتابة.
// وجولة التنفيذ (0049 + المخطط الحقيقي): إدارة مفتاح BYOK (حفظ مشفّر
// فقط، حالة بلا نص مشفّر، مالك فقط، متاحة والمساعد مطفأ)، مخطط مزوّد
// بـ HTTP مُحاكى (نداء أداة OpenAI، غياب المفتاح 422 بلا أي نداء، تنقية
// خطأ المزوّد من المفتاح نفسه، إجابة نصية Anthropic مُدقَّقة، مقترح
// Gemini يُنفَّذ بالتأكيد)، وأدوات الواجب/الحصص (قاعدة الصف الفارغ +
// توليد حصص لا يتكرر). والمخطط الحتمي الإنتاجي (3A-924): تطبيع عربي،
// نيّات منمّطة للقراءات الخمس والإجراءات (اقتراح ← تأكيد)، توضيحات
// الغموض بالقوائم، رد مصمم للإدخال غير المفهوم، وحالة needs_key=false
// في الوضع الحتمي. وبوابة تجربة ذكاء المنصة (أمر مالك 2026-11-30):
// قائمة سماح بمفتاح المنصة — المدرج يُخدم بالمزوّد، وفشل المزوّد يرجع
// حتمياً في نفس الطلب، وغير المدرج/القائمة الفارغة/غياب المفتاح =
// حتمي حرفي والمزوّد لا يُستدعى، والحالة تُبلِّغ provider للمدرج فقط،
// وحد الذكاء يسبق البوابة. والردود التفاعلية (تصحيح المالك
// 2026-12-03): خيارات سريعة في الردود النصية (شبكة قدرات لطلب
// المساعدة، أزرار كيانات في التوضيحات، أزرار أشهر في توليد الحصص)
// + تدقيق نسخ يمنع أي صياغة عجز/إنكار فهم في نصوص الردود المصممة.
//
// التشغيل: node scripts/simulate-assistant.mjs
// ============================================================================
import {
  DeterministicPlanner,
  DeterministicTestPlanner,
  GatedAiPlanner,
  PlannerError,
  ProviderPlanner,
  buildPermissionMatrix,
  buildReadAnswerText,
  computeAbsence,
  computeCollection,
  computeHomeworkSummary,
  computeUnpaid,
  deterministicCapabilitiesText,
  batchStepsOf,
  batchSkippedOf,
  entityNameMatches,
  evaluateAlertRules,
  deterministicCapabilityOptions,
  deterministicFallbackText,
  followUpOptionsFor,
  extractAddedStudentName,
  handleAssistantChat,
  hashPayload,
  isAiTeacherAllowed,
  normalizeArabicText,
  parseAiTeacherIds,
  resolvePlatformKeyConfig,
  applyCorrectionBias,
  applyEntityAdjustments,
  applyNegationScope,
  mentionsAnyGroup,
  parseExcludedGroup,
  resolveMonthPhrase,
  resolveRelativeDateRange,
  richTokenSimilarity,
  rootArabicToken,
  scoreSimilarityIntents,
  stemArabicToken,
  trigramDice,
  setHomeworkGuidanceText,
  tokenSimilarity,
} from '../supabase/functions/assistant-chat/core.ts'

const OWNER = '11111111-1111-4111-8111-111111111111'
const MEMBER = '22222222-2222-4222-8222-222222222222'
const STRANGER = '99999999-9999-4999-8999-999999999999'
const TEACHER = '33333333-3333-4333-8333-333333333333'
const GROUP = '44444444-4444-4444-8444-444444444444'
const NOW = Date.parse('2026-11-25T10:00:00Z')

let failures = 0
function check(name, cond, extra = '') {
  if (cond) {
    console.log(`  PASS  ${name}`)
  } else {
    failures++
    console.log(`  FAIL  ${name} ${extra}`)
  }
}

// --- مخزن وهمي يحاكي عقد 0048 ------------------------------------------------
function makeWorld() {
  const world = {
    currentUser: null,
    balances: [
      { invoice_id: 'i1', student_id: 's1', group_id: GROUP, period_month: '2026-10-01', total: 500, paid: 200, balance: 300 },
      { invoice_id: 'i2', student_id: 's1', group_id: GROUP, period_month: '2026-11-01', total: 500, paid: 0, balance: 500 },
      { invoice_id: 'i3', student_id: 's2', group_id: GROUP, period_month: '2026-11-01', total: 400, paid: 400, balance: 0 },
      { invoice_id: 'i4', student_id: 's3', group_id: GROUP, period_month: '2026-09-01', total: 350, paid: 100, balance: 250 },
    ],
    students: [
      { id: 's1', name: 'طالب أول' },
      { id: 's2', name: 'طالب ثانٍ' },
      { id: 's3', name: 'طالب ثالث' },
      { id: 's4', name: 'طالب رابع' },
    ],
    attendance: [
      { student_id: 's1', status: 'a' }, { student_id: 's1', status: 'a' },
      { student_id: 's1', status: 'a' }, { student_id: 's1', status: 'p' },
      { student_id: 's2', status: 'a' }, { student_id: 's2', status: 'l' },
      { student_id: 's3', status: null }, { student_id: 's3', status: 'p' },
    ],
    payments: [
      { amount: 200, method: 'cash', paid_on: '2026-11-03' },
      { amount: 150, method: 'instapay', paid_on: '2026-11-10' },
      { amount: -50, method: 'cash', paid_on: '2026-11-12' }, // عكس دفعة
    ],
    sessions: [
      { id: 'sess1', group_id: GROUP, session_date: '2026-11-20', start_time: '17:00', kind: 'regular', status: 'scheduled' },
      { id: 'sess2', group_id: GROUP, session_date: '2026-11-13', start_time: '17:00', kind: 'regular', status: 'held' },
    ],
    homeworkRows: [
      { session_id: 'sess1', student_id: 's1', status: 'p', homework_done: true, starred: false },
      { session_id: 'sess1', student_id: 's2', status: 'p', homework_done: false, starred: false },
      { session_id: 'sess1', student_id: 's3', status: 'a', homework_done: false, starred: false },
    ],
    generatedMonths: new Set(),
    keyRow: null,
    alertRules: [],
    reminders: [],
    groups: [{ id: GROUP, name: 'مجموعة السبت' }],
    insertedStudents: [],
    enrollments: [],
    runs: [],
    balancesFetched: 0,
  }
  let runSeq = 0
  const contexts = {
    [OWNER]: { role: 'owner', permissions: {} },
    [MEMBER]: {
      role: 'assistant',
      permissions: { can_take_attendance: true }, // بلا مال وبلا إدارة طلاب
    },
  }
  const deps = {
    getUserId: async (req) => {
      const auth = req.headers.get('Authorization') ?? ''
      const token = auth.replace('Bearer ', '')
      world.currentUser = token === 'owner-token' ? OWNER
        : token === 'member-token' ? MEMBER
        : token === 'stranger-token' ? STRANGER
        : null
      return world.currentUser
    },
    getCallerContext: async (_teacherId, userId) => contexts[userId] ?? null,
    fetchBalances: async () => { world.balancesFetched++; return world.balances },
    fetchStudents: async () => world.students,
    fetchAttendance: async () => world.attendance,
    fetchPayments: async () => world.payments,
    fetchGroup: async (_t, groupId) => world.groups.find((g) => g.id === groupId) ?? null,
    insertStudent: async (_t, payload) => {
      const id = `new-${world.insertedStudents.length + 1}`
      world.insertedStudents.push({ id, ...payload })
      world.enrollments.push({ student_id: id, group_id: payload.group_id })
      return { student_id: id }
    },
    beginRead: async (teacherId, tool, request, result) => {
      const id = `run-${++runSeq}`
      world.runs.push({ id, teacher_id: teacherId, actor: world.currentUser, kind: 'read', tool, request, status: 'answered', result })
      return id
    },
    createProposal: async (teacherId, tool, request, payload, payloadHash) => {
      const id = `run-${++runSeq}`
      const expires = new Date(NOW + 600_000).toISOString()
      world.runs.push({
        id, teacher_id: teacherId, actor: world.currentUser, kind: 'action', tool,
        request, payload, payload_hash: payloadHash, status: 'proposed', expires_at: expires,
      })
      return { id, payload_hash: payloadHash, expires_at: expires }
    },
    confirmProposal: async (runId, payloadHash) => {
      const run = world.runs.find((r) => r.id === runId)
      if (!run) return { ok: false, error: 'run not found' }
      if (run.actor !== world.currentUser) return { ok: false, error: 'only the proposer can confirm' }
      if (run.status === 'proposed' && Date.parse(run.expires_at) < NOW) {
        run.status = 'expired'
        return { ok: false, error: 'proposal expired' }
      }
      if (run.status !== 'proposed') return { ok: false, error: 'proposal not pending' }
      if (run.payload_hash !== payloadHash) return { ok: false, error: 'payload hash mismatch' }
      run.status = 'confirmed'
      return { ok: true, teacher_id: run.teacher_id, tool: run.tool, payload: run.payload }
    },
    completeRun: async (runId, success, result, error) => {
      const run = world.runs.find((r) => r.id === runId)
      if (!run || run.status !== 'confirmed') return false
      run.status = success ? 'executed' : 'failed'
      run.result = result
      run.error = error
      return true
    },
    cancelRun: async (runId, reason) => {
      const run = world.runs.find((r) => r.id === runId)
      if (!run) return { ok: false, error: 'run not found' }
      if (run.status !== 'proposed' && run.status !== 'confirmed') {
        return { ok: false, error: 'run already finished' }
      }
      run.status = reason
      return { ok: true }
    },
    fetchGroupSessions: async (_t, groupId, limit) => world.sessions
      .filter((s) => s.group_id === groupId)
      .sort((a, b) => (b.session_date + b.start_time).localeCompare(a.session_date + a.start_time))
      .slice(0, limit),
    fetchHomeworkMarks: async (_t, sessionIds) => world.homeworkRows
      .filter((r) => sessionIds.includes(r.session_id))
      .map((r) => ({
        session_id: r.session_id, student_id: r.student_id,
        status: r.status, homework_done: r.homework_done,
      })),
    fetchSessionsInMonth: async (_t, groupId, month) => world.sessions
      .filter((s) => s.group_id === groupId && s.session_date.startsWith(month))
      .sort((a, b) => (a.session_date + a.start_time).localeCompare(b.session_date + b.start_time)),
    fetchSession: async (_t, sessionId) => world.sessions.find((s) => s.id === sessionId) ?? null,
    fetchStudentById: async (_t, studentId) => world.students.find((s) => s.id === studentId) ?? null,
    setHomeworkMark: async (_t, sessionId, studentId, done) => {
      // نفس قاعدة التطبيق: دمج مع الصف القائم، والقيمة الفارغة تماماً = حذف
      const idx = world.homeworkRows.findIndex(
        (r) => r.session_id === sessionId && r.student_id === studentId)
      const existing = idx >= 0 ? world.homeworkRows[idx] : null
      const status = existing?.status ?? null
      const starred = existing?.starred ?? false
      if (status === null && !done && !starred) {
        if (idx >= 0) world.homeworkRows.splice(idx, 1)
        return
      }
      const row = { session_id: sessionId, student_id: studentId, status, homework_done: done, starred }
      if (idx >= 0) world.homeworkRows[idx] = row
      else world.homeworkRows.push(row)
    },
    generateGroupSessions: async (_t, groupId, monthDate) => {
      const month = monthDate.slice(0, 7)
      const key = `${groupId}:${month}`
      if (world.generatedMonths.has(key)) return 0
      world.generatedMonths.add(key)
      let created = 0
      for (const day of ['05', '12', '19', '26']) {
        world.sessions.push({
          id: `gen-${month}-${day}`, group_id: groupId,
          session_date: `${month}-${day}`, start_time: '17:00',
          kind: 'regular', status: 'scheduled',
        })
        created++
      }
      return created
    },
    encryptApiKey: async (plain) => ({
      ciphertext: `fake-enc(${Buffer.from(plain, 'utf8').toString('base64')})`,
      iv: 'aXYtdGVzdA==',
    }),
    saveProviderKey: async (_t, provider, model, baseUrl, ciphertext, iv) => {
      world.keyRow = {
        provider, model, base_url: baseUrl,
        key_ciphertext: ciphertext, key_iv: iv, updated_at: '2026-11-25T10:00:00Z',
      }
      return { is_set: true, provider, model, updated_at: world.keyRow.updated_at }
    },
    providerKeyStatus: async () => world.keyRow
      ? {
          is_set: true, provider: world.keyRow.provider,
          model: world.keyRow.model, updated_at: world.keyRow.updated_at,
        }
      : { is_set: false },
    listAlertRules: async () => world.alertRules.filter((r) => r.active),
    insertAlertRule: async (_t, minAbsences) => {
      const existing = world.alertRules.find(
        (r) => r.active && r.kind === 'absence' && r.min_absences === minAbsences)
      if (existing) return { id: existing.id }
      const row = {
        id: `rule-${world.alertRules.length + 1}`,
        kind: 'absence', min_absences: minAbsences, active: true,
      }
      world.alertRules.push(row)
      return { id: row.id }
    },
    deleteAlertRules: async (_t, minAbsences) => {
      let n = 0
      for (const r of world.alertRules) {
        if (r.active && (minAbsences === 0 || r.min_absences === minAbsences)) {
          r.active = false
          n++
        }
      }
      return n
    },
    listDueReminders: async (_t, date) =>
      world.reminders.filter((r) => !r.done && r.due_date <= date),
    insertReminder: async (_t, note, dueDate) => {
      const row = {
        id: `rem-${world.reminders.length + 1}`, note, due_date: dueDate, done: false,
      }
      world.reminders.push(row)
      return { id: row.id }
    },
    deleteProviderKey: async () => { world.keyRow = null; return true },
    readProviderKeyRow: async () => world.keyRow
      ? {
          provider: world.keyRow.provider, model: world.keyRow.model,
          base_url: world.keyRow.base_url,
          key_ciphertext: world.keyRow.key_ciphertext, key_iv: world.keyRow.key_iv,
        }
      : null,
    now: () => NOW,
  }
  return { world, deps }
}

function req(token, body) {
  return new Request('http://local/assistant-chat', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify(body),
  })
}

const planner = new DeterministicTestPlanner()
const ON = { ASSISTANT_ENABLED: 'true' }
const quiet = () => {}

// --- دوال نقية ---------------------------------------------------------------
console.log('PURE FUNCTIONS:')
{
  const unpaid = computeUnpaid(
    [
      { invoice_id: 'a', student_id: 's1', group_id: 'g', period_month: '2026-10-01', total: 500, paid: 200, balance: 300 },
      { invoice_id: 'b', student_id: 's1', group_id: 'g', period_month: '2026-11-01', total: 500, paid: 0, balance: 500 },
      { invoice_id: 'c', student_id: 's2', group_id: 'g', period_month: '2026-11-01', total: 100, paid: 100, balance: 0 },
    ],
    [{ id: 's1', name: 'أول' }, { id: 's2', name: 'ثانٍ' }],
    '2026-11-01',
  )
  check('unpaid aggregates per student and splits overdue',
    unpaid.count === 1 && unpaid.students[0].balance === 800
      && unpaid.students[0].overdue_balance === 300 && unpaid.total_balance === 800,
    JSON.stringify(unpaid))
  const absence = computeAbsence(
    [
      { student_id: 's1', status: 'a' }, { student_id: 's1', status: 'a' },
      { student_id: 's1', status: 'p' }, { student_id: 's2', status: 'a' },
      { student_id: 's2', status: null },
    ],
    [{ id: 's1', name: 'أول' }, { id: 's2', name: 'ثانٍ' }],
    2,
  )
  check('absence counts only a-status and applies the threshold',
    absence.students.length === 1 && absence.students[0].absences === 2
      && absence.total_absences === 3 && absence.marked_rows === 4,
    JSON.stringify(absence))
  const collection = computeCollection([
    { amount: 200, method: 'cash', paid_on: '2026-11-03' },
    { amount: -50, method: 'cash', paid_on: '2026-11-12' },
    { amount: 150, method: 'instapay', paid_on: '2026-11-10' },
  ])
  check('collection is net of reversal rows, split by method',
    collection.total === 300 && collection.by_method.cash === 150
      && collection.by_method.instapay === 150 && collection.count === 3,
    JSON.stringify(collection))
  const h1 = await hashPayload({ name: 'طالب', group_id: 'g', phone: '0100' })
  const h2 = await hashPayload({ phone: '0100', group_id: 'g', name: 'طالب' })
  check('payload hash is key-order independent', h1 === h2 && h1.length === 64)
}

// --- البوابات ----------------------------------------------------------------
console.log('GATES:')
{
  const { world, deps } = makeWorld()
  const off = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    {}, deps, planner, quiet)
  check('kill switch off → 503 and zero side effects',
    off.status === 503 && world.runs.length === 0 && world.balancesFetched === 0)
  const noJwt = await handleAssistantChat(
    req(null, { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    ON, deps, planner, quiet)
  check('missing JWT → 401', noJwt.status === 401)
  const stranger = await handleAssistantChat(
    req('stranger-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    ON, deps, planner, quiet)
  check('non-member → 403', stranger.status === 403)
  const unknown = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'اكتب قصيدة' }),
    ON, deps, planner, quiet)
  const unknownBody = await unknown.json()
  check('unknown message → 422 (test planner is not a model)',
    unknown.status === 422 && String(unknownBody.error.message).includes('not a model'),
    JSON.stringify(unknownBody))
}

// --- القراءات ------------------------------------------------------------------
console.log('READS:')
{
  const { world, deps } = makeWorld()
  const unpaid = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    ON, deps, planner, quiet)
  const unpaidBody = await unpaid.json()
  check('owner unpaid → answered with computed arrears',
    unpaid.status === 200 && unpaidBody.status === 'answered'
      && unpaidBody.result.total_balance === 1050 && unpaidBody.result.count === 2
      && unpaidBody.result.students[0].student_id === 's1',
    JSON.stringify(unpaidBody).slice(0, 200))
  check('read is audited as answered',
    world.runs.length === 1 && world.runs[0].status === 'answered' && world.runs[0].kind === 'read')

  const memberUnpaid = await handleAssistantChat(
    req('member-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    ON, deps, planner, quiet)
  check('member without can_view_money → 403 before any data fetch',
    memberUnpaid.status === 403 && world.balancesFetched === 1,
    `fetched=${world.balancesFetched}`)

  const memberAbsence = await handleAssistantChat(
    req('member-token', { action: 'message', teacher_id: TEACHER, message: 'absence' }),
    ON, deps, planner, quiet)
  const absenceBody = await memberAbsence.json()
  check('attendance member reads absence summary',
    memberAbsence.status === 200 && absenceBody.result.students.length === 1
      && absenceBody.result.students[0].absences === 3,
    JSON.stringify(absenceBody).slice(0, 200))

  const collect = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'collect:2026-11-01:2026-11-30' }),
    ON, deps, planner, quiet)
  const collectBody = await collect.json()
  check('collection summary over the period is net',
    collect.status === 200 && collectBody.result.total === 300,
    JSON.stringify(collectBody).slice(0, 200))
}

// --- دورة التأكيد ---------------------------------------------------------------
console.log('CONFIRMATION FLOW:')
{
  const { world, deps } = makeWorld()
  const propose = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `add-student:طالب جديد:${GROUP}` }),
    ON, deps, planner, quiet)
  const proposeBody = await propose.json()
  check('proposal created with hash and expiry',
    propose.status === 200 && proposeBody.status === 'proposed'
      && typeof proposeBody.payload_hash === 'string' && proposeBody.payload_hash.length === 64,
    JSON.stringify(proposeBody).slice(0, 200))
  check('proposal writes zero business rows',
    world.insertedStudents.length === 0 && world.enrollments.length === 0)

  const wrongHash = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: proposeBody.run_id, payload_hash: 'f'.repeat(64) }),
    ON, deps, planner, quiet)
  check('confirm with wrong hash → 409, still zero writes',
    wrongHash.status === 409 && world.insertedStudents.length === 0
      && world.runs[0].status === 'proposed')

  const stop = await handleAssistantChat(
    req('owner-token', { action: 'stop', teacher_id: TEACHER, run_id: proposeBody.run_id }),
    ON, deps, planner, quiet)
  check('stop cancels the pending proposal',
    stop.status === 200 && world.runs[0].status === 'stopped')
  const confirmStopped = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: proposeBody.run_id, payload_hash: proposeBody.payload_hash }),
    ON, deps, planner, quiet)
  check('confirm after stop → 409 and zero writes',
    confirmStopped.status === 409 && world.insertedStudents.length === 0)

  // مقترح ثانٍ يُنفَّذ
  const propose2 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `add-student:طالب منفذ:${GROUP}` }),
    ON, deps, planner, quiet)
  const propose2Body = await propose2.json()
  const confirm2 = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: propose2Body.run_id, payload_hash: propose2Body.payload_hash }),
    ON, deps, planner, quiet)
  const confirm2Body = await confirm2.json()
  check('confirm with the stored hash executes exactly once',
    confirm2.status === 200 && confirm2Body.status === 'executed'
      && world.insertedStudents.length === 1 && world.enrollments.length === 1
      && world.runs[1].status === 'executed',
    JSON.stringify(confirm2Body).slice(0, 200))

  // مقترح منتهٍ
  const propose3 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `add-student:طالب منتهٍ:${GROUP}` }),
    ON, deps, planner, quiet)
  const propose3Body = await propose3.json()
  world.runs[2].expires_at = new Date(NOW - 1000).toISOString()
  const confirmExpired = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: propose3Body.run_id, payload_hash: propose3Body.payload_hash }),
    ON, deps, planner, quiet)
  check('expired proposal → 409, marked expired, zero writes',
    confirmExpired.status === 409 && world.runs[2].status === 'expired'
      && world.insertedStudents.length === 1)

  // إلغاء صريح
  const propose4 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `add-student:طالب ملغي:${GROUP}` }),
    ON, deps, planner, quiet)
  const propose4Body = await propose4.json()
  const cancel = await handleAssistantChat(
    req('owner-token', { action: 'cancel', teacher_id: TEACHER, run_id: propose4Body.run_id }),
    ON, deps, planner, quiet)
  check('cancel → cancelled with zero writes',
    cancel.status === 200 && world.runs[3].status === 'cancelled'
      && world.insertedStudents.length === 1)

  // فشل إعادة التحقق: المجموعة حُذفت بعد الاقتراح
  const propose5 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `add-student:طالب يتيم:${GROUP}` }),
    ON, deps, planner, quiet)
  const propose5Body = await propose5.json()
  world.groups = []
  const confirm5 = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: propose5Body.run_id, payload_hash: propose5Body.payload_hash }),
    ON, deps, planner, quiet)
  check('re-verify failure → 422, run failed, zero writes',
    confirm5.status === 422 && world.runs[4].status === 'failed'
      && world.insertedStudents.length === 1,
    `status=${confirm5.status} run=${world.runs[4].status}`)

  // عضو بلا can_manage_students لا يقترح كتابة أصلاً
  const memberPropose = await handleAssistantChat(
    req('member-token', { action: 'message', teacher_id: TEACHER, message: `add-student:طالب عضو:${GROUP}` }),
    ON, deps, planner, quiet)
  check('member without can_manage_students → 403 on propose',
    memberPropose.status === 403 && world.runs.length === 5)
}

// --- مفتاح المزوّد BYOK (مهاجرة 0049) ------------------------------------------
console.log('PROVIDER KEY (BYOK):')
{
  const { world, deps } = makeWorld()
  const FAKE_KEY = 'sk-' + ['fake', 'simulated', 'provider', 'key'].join('-') + '-0000'
  // أفعال المفتاح متاحة والمساعد مطفأ — إعداد مالك لا تشغيل مساعد
  const st0 = await handleAssistantChat(
    req('owner-token', { action: 'key_status', teacher_id: TEACHER }),
    {}, deps, planner, quiet)
  const st0Body = await st0.json()
  check('key actions work while the assistant is disabled → is_set false',
    st0.status === 200 && st0Body.is_set === false, JSON.stringify(st0Body).slice(0, 200))
  const save = await handleAssistantChat(
    req('owner-token', { action: 'key_save', teacher_id: TEACHER, provider: 'gemini', api_key: FAKE_KEY }),
    {}, deps, planner, quiet)
  const saveText = JSON.stringify(await save.json())
  check('key_save stores ciphertext only; the plaintext is never in the response',
    save.status === 200 && world.keyRow !== null
      && world.keyRow.key_ciphertext !== FAKE_KEY && !saveText.includes(FAKE_KEY),
    saveText.slice(0, 200))
  const st1 = await handleAssistantChat(
    req('owner-token', { action: 'key_status', teacher_id: TEACHER }),
    {}, deps, planner, quiet)
  const st1Body = await st1.json()
  check('key_status returns metadata only (no ciphertext anywhere)',
    st1Body.is_set === true && st1Body.provider === 'gemini'
      && !('key_ciphertext' in st1Body) && !JSON.stringify(st1Body).includes('fake-enc'),
    JSON.stringify(st1Body).slice(0, 200))
  const memberSave = await handleAssistantChat(
    req('member-token', { action: 'key_save', teacher_id: TEACHER, provider: 'gemini', api_key: FAKE_KEY }),
    ON, deps, planner, quiet)
  check('member cannot save a provider key → 403', memberSave.status === 403)
  const badCompat = await handleAssistantChat(
    req('owner-token', { action: 'key_save', teacher_id: TEACHER, provider: 'openai_compatible', api_key: FAKE_KEY }),
    {}, deps, planner, quiet)
  check('openai_compatible without an https base_url → 400', badCompat.status === 400)
  const del = await handleAssistantChat(
    req('owner-token', { action: 'key_delete', teacher_id: TEACHER }),
    {}, deps, planner, quiet)
  check('key_delete removes the stored row', del.status === 200 && world.keyRow === null)
  const status = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    {}, deps, planner, quiet)
  const statusBody = await status.json()
  check('status action reports enabled=false while the switch is off',
    status.status === 200 && statusBody.enabled === false && statusBody.has_key === false,
    JSON.stringify(statusBody).slice(0, 200))
}

// --- المخطط الحقيقي بـ HTTP مُحاكى ------------------------------------------------
console.log('PROVIDER PLANNER (mocked HTTP):')
{
  const { world, deps } = makeWorld()
  const API_KEY = 'sk-provider-FAKE-13579'
  const openAiDeps = {
    resolveKey: async () => ({ provider: 'openai', model: null, base_url: null, api_key: API_KEY }),
    loadGroups: async () => world.groups,
  }
  let seenUrl = ''
  let seenAuth = ''
  const openAiPlanner = new ProviderPlanner({
    ...openAiDeps,
    fetchFn: async (url, init) => {
      seenUrl = url
      seenAuth = init.headers.Authorization ?? ''
      return new Response(JSON.stringify({
        choices: [{
          message: {
            tool_calls: [{ function: { name: 'unpaid_students', arguments: '{}' } }],
          },
        }],
      }), { status: 200 })
    },
  })
  const r1 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'مين عليه متأخرات؟' }),
    ON, deps, openAiPlanner, quiet)
  const r1Text = JSON.stringify(await r1.json())
  check('provider tool call runs the read end-to-end with the teacher key',
    r1.status === 200 && seenUrl === 'https://api.openai.com/v1/chat/completions'
      && seenAuth === `Bearer ${API_KEY}` && r1Text.includes('"total_balance":1050'),
    r1Text.slice(0, 200))
  check('the API key never appears in any response', !r1Text.includes(API_KEY))

  let fetchCalled = false
  const noKeyPlanner = new ProviderPlanner({
    resolveKey: async () => null,
    loadGroups: async () => [],
    fetchFn: async () => { fetchCalled = true; return new Response('{}', { status: 200 }) },
  })
  const r2 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'أي حاجة' }),
    ON, deps, noKeyPlanner, quiet)
  const r2Body = await r2.json()
  check('no key → 422 no_api_key and zero provider calls',
    r2.status === 422 && r2Body.error.code === 'no_api_key' && fetchCalled === false,
    JSON.stringify(r2Body).slice(0, 200))

  const errPlanner = new ProviderPlanner({
    ...openAiDeps,
    fetchFn: async () => new Response(JSON.stringify({
      error: { message: `invalid api key ${API_KEY} rejected` },
    }), { status: 401 }),
  })
  const r3 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'أي حاجة' }),
    ON, deps, errPlanner, quiet)
  const r3Text = JSON.stringify(await r3.json())
  check('provider error → 502 with the key stripped from the message',
    r3.status === 502 && r3Text.includes('invalid api key') && !r3Text.includes(API_KEY),
    r3Text.slice(0, 200))

  const anthropicPlanner = new ProviderPlanner({
    resolveKey: async () => ({ provider: 'anthropic', model: null, base_url: null, api_key: API_KEY }),
    loadGroups: async () => world.groups,
    fetchFn: async () => new Response(JSON.stringify({
      content: [{ type: 'text', text: 'أهلاً بك في السنتر' }],
    }), { status: 200 }),
  })
  const runsBefore = world.runs.length
  const r4 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'أهلاً' }),
    ON, deps, anthropicPlanner, quiet)
  const r4Body = await r4.json()
  check('a text answer is audited as a read and returned',
    r4.status === 200 && r4Body.status === 'answered' && r4Body.tool === 'assistant_answer'
      && r4Body.result.text === 'أهلاً بك في السنتر' && world.runs.length === runsBefore + 1,
    JSON.stringify(r4Body).slice(0, 200))

  let geminiUrl = ''
  let geminiKeyHeader = ''
  const geminiPlanner = new ProviderPlanner({
    resolveKey: async () => ({ provider: 'gemini', model: null, base_url: null, api_key: API_KEY }),
    loadGroups: async () => world.groups,
    fetchFn: async (url, init) => {
      geminiUrl = url
      geminiKeyHeader = init.headers['x-goog-api-key'] ?? ''
      return new Response(JSON.stringify({
        candidates: [{
          content: {
            parts: [{
              functionCall: {
                name: 'set_homework',
                args: { session_id: 'sess1', student_id: 's2', done: true },
              },
            }],
          },
        }],
      }), { status: 200 })
    },
  })
  const r5 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'علّم واجب طالب ثانٍ' }),
    ON, deps, geminiPlanner, quiet)
  const r5Body = await r5.json()
  check('gemini functionCall becomes a hash-bound proposal (zero writes yet)',
    r5.status === 200 && r5Body.status === 'proposed' && r5Body.tool === 'set_homework'
      && geminiUrl.includes(':generateContent') && geminiKeyHeader === API_KEY
      && world.homeworkRows.find((r) => r.student_id === 's2').homework_done === false,
    JSON.stringify(r5Body).slice(0, 200))
  const r5c = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: r5Body.run_id, payload_hash: r5Body.payload_hash }),
    ON, deps, geminiPlanner, quiet)
  const s2row = world.homeworkRows.find((r) => r.student_id === 's2')
  check('confirm executes set_homework preserving the attendance status',
    r5c.status === 200 && s2row.homework_done === true && s2row.status === 'p')
}

// --- أدوات الواجب والحصص -----------------------------------------------------------
console.log('HOMEWORK + SESSIONS TOOLS:')
{
  const { world, deps } = makeWorld()
  const pure = computeHomeworkSummary(
    world.sessions[0],
    world.homeworkRows,
    world.students,
  )
  check('pure homework summary counts attended only',
    pure.attended === 2 && pure.submitted === 1 && pure.pending === 1 && pure.rate === 50
      && pure.pending_students.length === 1 && pure.pending_students[0].student_id === 's2',
    JSON.stringify(pure))
  const hw = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `homework:${GROUP}` }),
    ON, deps, planner, quiet)
  const hwBody = await hw.json()
  check('homework read over the latest session',
    hw.status === 200 && hwBody.result.group_id === GROUP
      && hwBody.result.session.id === 'sess1' && hwBody.result.attended === 2
      && hwBody.result.submitted === 1,
    JSON.stringify(hwBody).slice(0, 300))
  const ov = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `sessions:${GROUP}:2026-11` }),
    ON, deps, planner, quiet)
  const ovBody = await ov.json()
  check('sessions overview counts the month',
    ov.status === 200 && ovBody.result.count === 2, JSON.stringify(ovBody).slice(0, 200))

  const p1 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'set-homework:sess1:s4:0' }),
    ON, deps, planner, quiet)
  const p1Body = await p1.json()
  const c1 = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: p1Body.run_id, payload_hash: p1Body.payload_hash }),
    ON, deps, planner, quiet)
  check('set_homework done=false on an empty value creates no row (app rule)',
    c1.status === 200 && !world.homeworkRows.some((r) => r.student_id === 's4'))
  const p2 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'set-homework:sess1:s4:1' }),
    ON, deps, planner, quiet)
  const p2Body = await p2.json()
  const c2 = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: p2Body.run_id, payload_hash: p2Body.payload_hash }),
    ON, deps, planner, quiet)
  const s4row = world.homeworkRows.find((r) => r.student_id === 's4')
  check('set_homework done=true creates the row with null status',
    c2.status === 200 && s4row !== undefined && s4row.homework_done === true && s4row.status === null)

  const g1 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `gen-sessions:${GROUP}:2026-12` }),
    ON, deps, planner, quiet)
  const g1Body = await g1.json()
  const gc1 = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: g1Body.run_id, payload_hash: g1Body.payload_hash }),
    ON, deps, planner, quiet)
  const gc1Body = await gc1.json()
  check('generate_sessions creates the month sessions',
    gc1.status === 200 && gc1Body.result.created === 4, JSON.stringify(gc1Body).slice(0, 200))
  const g2 = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: `gen-sessions:${GROUP}:2026-12` }),
    ON, deps, planner, quiet)
  const g2Body = await g2.json()
  const gc2 = await handleAssistantChat(
    req('owner-token', { action: 'confirm', teacher_id: TEACHER, run_id: g2Body.run_id, payload_hash: g2Body.payload_hash }),
    ON, deps, planner, quiet)
  const gc2Body = await gc2.json()
  check('re-generating the same month creates zero (idempotent RPC)',
    gc2.status === 200 && gc2Body.result.created === 0, JSON.stringify(gc2Body).slice(0, 200))
}

// --- خدمة المنصة ومصفوفة الصلاحيات (مهمة 22) ------------------------------------
console.log('PLATFORM KEY + PERMISSION MATRIX (T22):')
{
  // resolvePlatformKeyConfig: دالة نقية — بلا مفتاح/بمزود غير مدعوم → null
  check('no platform key → null',
    resolvePlatformKeyConfig({ apiKey: '' }) === null
      && resolvePlatformKeyConfig({}) === null)
  check('unsupported provider → null',
    resolvePlatformKeyConfig({ apiKey: 'sk-x', provider: 'nope' }) === null)
  const plat = resolvePlatformKeyConfig({ apiKey: 'sk-platform-test', provider: 'gemini', model: 'gemini-2.0-flash' })
  check('key + provider → platform config (source platform)',
    plat !== null && plat.source === 'platform' && plat.provider === 'gemini'
      && plat.model === 'gemini-2.0-flash' && plat.api_key === 'sk-platform-test')

  // buildPermissionMatrix: مشتقة من سجل الأدوات نفسه — لا قوائم مكررة
  const matrix = buildPermissionMatrix()
  check('matrix derives reads/direct/confirm from the tool registry',
    matrix.reads.length === 11 && matrix.direct.length === 11 && matrix.confirm.length === 9
      && matrix.reads.every((e) => e.tool && e.description)
      && matrix.confirm.map((e) => e.tool).join(',') === 'add_student,set_homework,generate_sessions,batch_actions,create_alert_rule,delete_alert_rule,create_reminder,memory_remember,memory_forget',
    JSON.stringify(matrix))

  const { world, deps } = makeWorld()
  // فعل permissions متاح والمساعد مطفأ — معلومة منشورة لا تشغيل
  const perm = await handleAssistantChat(
    req('owner-token', { action: 'permissions', teacher_id: TEACHER }),
    {}, deps, planner, quiet)
  const permBody = await perm.json()
  check('permissions action works while disabled → 200 + full matrix',
    perm.status === 200 && permBody.status === 'ok'
      && permBody.matrix.reads.length === 11 && permBody.matrix.confirm.length === 9,
    JSON.stringify(permBody).slice(0, 300))

  // status: مفتاح المنصة وحده → key_source platform
  const platDeps = { ...deps, platformKeyStatus: () => ({ configured: true, provider: 'openai', model: 'gpt-4o-mini' }) }
  const stPlat = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    {}, platDeps, planner, quiet)
  const stPlatBody = await stPlat.json()
  check('status key_source platform with platform key and no BYOK',
    stPlat.status === 200 && stPlatBody.key_source === 'platform' && stPlatBody.has_key === true,
    JSON.stringify(stPlatBody).slice(0, 200))

  // status: صف BYOK موجود → BYOK يفوز
  world.keyRow = {
    provider: 'gemini', model: 'gemini-2.0-flash', base_url: null,
    key_ciphertext: 'fake-enc(dGVzdA==)', key_iv: 'aXYtdGVzdA==', updated_at: '2026-11-27T00:00:00Z',
  }
  const stByok = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    {}, platDeps, planner, quiet)
  const stByokBody = await stByok.json()
  check('BYOK wins over the platform key in status',
    stByok.status === 200 && stByokBody.key_source === 'byok' && stByokBody.provider === 'gemini',
    JSON.stringify(stByokBody).slice(0, 200))

  // بوابة الحد: تجاوز الحد → 429 limit_reached بلا آثار جانبية
  const limitedDeps = { ...deps, checkAiLimit: async () => ({ allowed: false, limit: 100, used: 100 }) }
  const blocked = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    ON, limitedDeps, planner, quiet)
  const blockedBody = await blocked.json()
  check('over-limit message → 429 limit_reached, zero side effects',
    blocked.status === 429 && blockedBody.error.code === 'limit_reached' && world.runs.length === 0,
    JSON.stringify(blockedBody).slice(0, 200))

  // لا دالة حد (قبل 0062) → الرسالة تمر عادياً (مسار متسامح)
  const free = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    ON, deps, planner, quiet)
  check('limit dep absent → message flows normally', free.status === 200)
}

// --- المخطط الحتمي الإنتاجي (3A-924 — أساس المساعد من غير API) ------------------
console.log('DETERMINISTIC PLANNER (3A-924):')
{
  const { world, deps } = makeWorld()
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW, // 2026-11-25
  })
  const plan = (message) => det.plan({ message, teacherId: TEACHER, history: [] })

  // تطبيع: تشكيل + همزات + أرقام عربية
  check('normalize: diacritics/hamza/Arabic-Indic digits',
    normalizeArabicText('المُتأخِّرينَ ٥ مرات') === 'المتاخرين 5 مرات',
    normalizeArabicText('المُتأخِّرينَ ٥ مرات'))

  // القراءات بالعربية المنمّطة
  const unpaid = await plan('مين عليه متأخرات؟')
  check('«مين عليه متأخرات؟» → read unpaid_students',
    unpaid.type === 'read' && unpaid.tool === 'unpaid_students', JSON.stringify(unpaid))
  const absence5 = await plan('مين غاب أكتر من ٥ مرات؟')
  // «أكتر من ٥» صارم: الحد الأدنى 6 (عيب QA 2026-12-11 — كان >= 5)
  check('«غاب أكتر من ٥» → absence_summary min 6 (Arabic-Indic digit, strict)',
    absence5.type === 'read' && absence5.tool === 'absence_summary'
      && absence5.args.min_absences === 6, JSON.stringify(absence5))
  const absenceDefault = await plan('مين غاب كتير؟')
  check('«مين غاب كتير؟» → absence_summary min 3 (default)',
    absenceDefault.type === 'read' && absenceDefault.args.min_absences === 3,
    JSON.stringify(absenceDefault))
  const collMonth = await plan('حصّلت كام الشهر ده؟')
  check('«حصّلت كام الشهر ده؟» → collection 2026-11 full month',
    collMonth.type === 'read' && collMonth.tool === 'collection_summary'
      && collMonth.args.from === '2026-11-01' && collMonth.args.to === '2026-11-30',
    JSON.stringify(collMonth))
  const collPrev = await plan('حصّلت كام الشهر اللي فات؟')
  check('«الشهر اللي فات» → collection 2026-10 full month',
    collPrev.type === 'read' && collPrev.args.from === '2026-10-01'
      && collPrev.args.to === '2026-10-31', JSON.stringify(collPrev))
  const collRange = await plan('التحصيل من 1/11/2026 إلى 20/11/2026')
  check('explicit «من .. إلى ..» range (DD/MM/YYYY) → collection range',
    collRange.type === 'read' && collRange.tool === 'collection_summary'
      && collRange.args.from === '2026-11-01' && collRange.args.to === '2026-11-20',
    JSON.stringify(collRange))
  const hw = await plan('واجب مجموعة السبت')
  check('«واجب مجموعة السبت» → homework_summary for the named group',
    hw.type === 'read' && hw.tool === 'homework_summary' && hw.args.group_id === GROUP,
    JSON.stringify(hw))
  const hwBare = await plan('الواجب')
  check('«الواجب» with a single group in the centre → that group (no ambiguity)',
    hwBare.type === 'read' && hwBare.tool === 'homework_summary'
      && hwBare.args.group_id === GROUP, JSON.stringify(hwBare))
  const sessNamed = await plan('حصص مجموعة السبت شهر ديسمبر')
  check('«حصص .. شهر ديسمبر» → sessions_overview 2026-12',
    sessNamed.type === 'read' && sessNamed.tool === 'sessions_overview'
      && sessNamed.args.group_id === GROUP && sessNamed.args.month === '2026-12',
    JSON.stringify(sessNamed))
  const sessDefault = await plan('حصص مجموعة السبت')
  check('«حصص ..» without a month → current month 2026-11',
    sessDefault.type === 'read' && sessDefault.args.month === '2026-11',
    JSON.stringify(sessDefault))

  // الإجراءات بالعربية المنمّطة → اقتراحات (لا تنفيذ مباشر أبداً)
  const gen = await plan('ولّد حصص مجموعة السبت الشهر الجاي')
  check('«ولّد حصص .. الشهر الجاي» → action generate_sessions 2026-12',
    gen.type === 'action' && gen.tool === 'generate_sessions'
      && gen.payload.group_id === GROUP && gen.payload.month === '2026-12',
    JSON.stringify(gen))
  const genNoMonth = await plan('ولّد حصص مجموعة السبت')
  check('generate without a month → clarification answer (no guess)',
    genNoMonth.type === 'answer' && genNoMonth.text.includes('لأي شهر'),
    JSON.stringify(genNoMonth))
  const add = await plan('أضف طالب كريم سامي في مجموعة السبت')
  check('«أضف طالب ..» → action add_student, raw name preserved',
    add.type === 'action' && add.tool === 'add_student'
      && add.payload.name === 'كريم سامي' && add.payload.group_id === GROUP
      && !('phone' in add.payload), JSON.stringify(add))
  const addPhone = await plan('أضف طالبة فاطمة علي في مجموعة السبت 01001234567')
  check('«أضف طالبة .. <phone>» → name keeps ة + phone extracted',
    addPhone.type === 'action' && addPhone.payload.name === 'فاطمة علي'
      && addPhone.payload.phone === '01001234567', JSON.stringify(addPhone))
  check('extractAddedStudentName: طالباً tanween is not part of the name',
    extractAddedStudentName('أضف طالباً كريم سامي في مجموعة السبت') === 'كريم سامي',
    extractAddedStudentName('أضف طالباً كريم سامي في مجموعة السبت'))

  // التوضيحات والردود المصممة — لا خطأ خام ولا فهم مزيّف
  const detTwo = new DeterministicPlanner({
    loadGroups: async () => [
      { id: 'g-sat', name: 'مجموعة السبت' },
      { id: 'g-sat-tue', name: 'مجموعة السبت والثلاثاء' },
    ],
    now: () => NOW,
  })
  const ambiguous = await detTwo.plan({
    message: 'واجب مجموعة السبت والثلاثاء', teacherId: TEACHER, history: [],
  })
  check('name matching two groups → clarification with both as option buttons (no guess)',
    ambiguous.type === 'answer' && ambiguous.text.includes('بيطابق أكتر من مجموعة')
      && (ambiguous.options ?? []).some((o) => o.label === 'مجموعة السبت والثلاثاء'
        && o.message === 'واجب مجموعة السبت والثلاثاء'), JSON.stringify(ambiguous))
  const detNoName = new DeterministicPlanner({
    loadGroups: async () => [
      { id: 'g-sat', name: 'مجموعة السبت' },
      { id: 'g-mon', name: 'مجموعة الاثنين' },
    ],
    now: () => NOW,
  })
  const noName = await detNoName.plan({ message: 'الواجب', teacherId: TEACHER, history: [] })
  check('group intent without a name (2 groups) → clarification with group option buttons',
    noName.type === 'answer' && noName.text.includes('محتاج اسم المجموعة')
      && (noName.options ?? []).some((o) => o.label === 'مجموعة الاثنين'
        && o.message === 'واجب مجموعة الاثنين'), JSON.stringify(noName))
  const help = await plan('مساعدة')
  check('«مساعدة» → short capabilities headline + capability button grid',
    help.type === 'answer' && help.text.includes('اختار إجراء من الأزرار')
      && help.text.includes('بطاقة تأكيد')
      && (help.options ?? []).some((o) => o.id === 'unpaid_students' && Boolean(o.message)),
    JSON.stringify(help).slice(0, 200))
  const unknown = await plan('إيه أخبار الطقس النهاردة؟')
  check('unknown input → designed fallback headline + grid (never a throw, never inability copy)',
    unknown.type === 'answer' && unknown.text.includes('اختار إجراء من الأزرار دي')
      && (unknown.options ?? []).length >= 7, JSON.stringify(unknown).slice(0, 200))
  const setHw = await plan('علّم واجب أحمد')
  check('natural set-homework → honest patterned-form hint (no execution)',
    setHw.type === 'answer' && setHw.text.includes('set-homework:'),
    JSON.stringify(setHw).slice(0, 200))

  // النحو الحرفي يبقى كما هو داخل المخطط الحتمي
  const strict = await plan('unpaid')
  check('strict «unpaid» still routes via the deterministic planner',
    strict.type === 'read' && strict.tool === 'unpaid_students', JSON.stringify(strict))
  let strictErr = null
  try {
    await plan('collect:bad:dates')
  } catch (e) {
    strictErr = e
  }
  check('malformed strict command → explicit PlannerError (designed, not silent)',
    strictErr instanceof PlannerError, String(strictErr))

  // التوجيه عبر المعالج الكامل: الحالة بلا مفتاح + قراءة تُنفَّذ +
  // إجراء يُقترح بلا كتابة ثم يُنفَّذ بالتأكيد + عضو بلا صلاحية مال 403
  const DET_ON = { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }
  const stDet = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    DET_ON, deps, det, quiet)
  const stDetBody = await stDet.json()
  check('status in deterministic mode → needs_key false + planner_mode deterministic',
    stDet.status === 200 && stDetBody.needs_key === false
      && stDetBody.planner_mode === 'deterministic' && stDetBody.has_key === false,
    JSON.stringify(stDetBody).slice(0, 200))
  const stProv = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    ON, deps, det, quiet)
  const stProvBody = await stProv.json()
  check('status without deterministic mode → needs_key true (provider default)',
    stProv.status === 200 && stProvBody.needs_key === true
      && stProvBody.planner_mode === 'provider', JSON.stringify(stProvBody).slice(0, 200))

  const readMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'مين عليه متأخرات؟' }),
    DET_ON, deps, det, quiet)
  const readBody = await readMsg.json()
  check('handler: Arabic unpaid read executes → 200 answered unpaid_students',
    readMsg.status === 200 && readBody.status === 'answered'
      && readBody.tool === 'unpaid_students', JSON.stringify(readBody).slice(0, 200))
  const hwMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'واجب مجموعة السبت' }),
    DET_ON, deps, det, quiet)
  const hwBody = await hwMsg.json()
  check('handler: Arabic homework read executes → 200 answered homework_summary',
    hwMsg.status === 200 && hwBody.status === 'answered'
      && hwBody.tool === 'homework_summary', JSON.stringify(hwBody).slice(0, 200))
  const unkMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'كلام مش مفهوم خالص' }),
    DET_ON, deps, det, quiet)
  const unkBody = await unkMsg.json()
  check('handler: unknown input → 200 answered assistant_answer with the fallback headline + grid',
    unkMsg.status === 200 && unkBody.status === 'answered'
      && unkBody.tool === 'assistant_answer'
      && unkBody.result.text.includes('اختار إجراء من الأزرار دي')
      && Array.isArray(unkBody.options) && unkBody.options.length >= 7,
    JSON.stringify(unkBody).slice(0, 200))
  const memberMsg = await handleAssistantChat(
    req('member-token', { action: 'message', teacher_id: TEACHER, message: 'مين عليه متأخرات؟' }),
    DET_ON, deps, det, quiet)
  check('handler: member without can_view_money → 403 on the Arabic money read',
    memberMsg.status === 403, String(memberMsg.status))

  const addMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'أضف طالب كريم سامي في مجموعة السبت' }),
    DET_ON, deps, det, quiet)
  const addBody = await addMsg.json()
  check('handler: Arabic add-student → proposal only, zero business writes',
    addMsg.status === 200 && addBody.status === 'proposed'
      && addBody.tool === 'add_student' && world.insertedStudents.length === 0,
    JSON.stringify(addBody).slice(0, 200))
  const addConfirm = await handleAssistantChat(
    req('owner-token', {
      action: 'confirm', teacher_id: TEACHER,
      run_id: addBody.run_id, payload_hash: addBody.payload_hash,
    }),
    DET_ON, deps, det, quiet)
  check('handler: confirming the Arabic proposal executes exactly once',
    addConfirm.status === 200 && world.insertedStudents.length === 1
      && world.insertedStudents[0].name === 'كريم سامي',
    JSON.stringify(world.insertedStudents))
}

// --- طبقة التشابه: تصنيف النية مرحلة 2 (بند 6 «د» — الوثيقة §9) ----------------
// تعمل فقط بعد فشل الطبقات المنمّطة، وتوجّه لمعالجات النيّات نفسها.
console.log('DETERMINISTIC PLANNER — PHASE-2 SIMILARITY (item 6d):')
{
  const { world } = makeWorld()
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW, // 2026-11-25
  })
  const plan = (message) => det.plan({ message, teacherId: TEACHER, history: [] })

  // وحدة التشابه نفسها: إملاء زائد حرف = 0.75، وكلمة بعيدة = 0
  check('tokenSimilarity: one-char typo scores 0.75, unrelated word scores 0',
    tokenSimilarity('غااب', 'غاب') === 0.75 && tokenSimilarity('كتاب', 'غاب') === 0,
    `${tokenSimilarity('غااب', 'غاب')}/${tokenSimilarity('كتاب', 'غاب')}`)
  const tieScores = scoreSimilarityIntents(normalizeArabicText('ديون وتغيب الطلاب'))
  check('scoring: two synonym-only intents both reach 1.0 (tie setup)',
    tieScores.length === 2 && tieScores.every((s) => s.score === 1)
      && tieScores.some((s) => s.intent === 'unpaid_students')
      && tieScores.some((s) => s.intent === 'absence_summary'),
    JSON.stringify(tieScores))

  // مرادفات تفتح النية من غير أي كلمة منمّطة
  const fuzzyUnpaid = await plan('مين عنده ديون لسه؟')
  check('«ديون» (synonym only) → read unpaid_students',
    fuzzyUnpaid.type === 'read' && fuzzyUnpaid.tool === 'unpaid_students',
    JSON.stringify(fuzzyUnpaid))
  const fuzzyAbsence = await plan('مين تغيب النهارده؟')
  check('«تغيب» (synonym only) → absence_summary min 3 (default)',
    fuzzyAbsence.type === 'read' && fuzzyAbsence.tool === 'absence_summary'
      && fuzzyAbsence.args.min_absences === 3, JSON.stringify(fuzzyAbsence))
  const fuzzyAbsenceTypo = await plan('مين غااب أكتر من 4 مرات؟')
  // «أكتر من 4» صارم: الحد الأدنى 5 (عيب QA 2026-12-11 — كان >= 4)
  check('«غااب» (typo, edit distance) → absence_summary min 5 (strict)',
    fuzzyAbsenceTypo.type === 'read' && fuzzyAbsenceTypo.tool === 'absence_summary'
      && fuzzyAbsenceTypo.args.min_absences === 5, JSON.stringify(fuzzyAbsenceTypo))
  const fuzzyColl = await plan('ايرادات الشهر اللي فات كام؟')
  check('«ايرادات الشهر اللي فات» → collection 2026-10 full month',
    fuzzyColl.type === 'read' && fuzzyColl.tool === 'collection_summary'
      && fuzzyColl.args.from === '2026-10-01' && fuzzyColl.args.to === '2026-10-31',
    JSON.stringify(fuzzyColl))
  const fuzzySessions = await plan('مواعيد مجموعة السبت')
  check('«مواعيد مجموعة السبت» → sessions_overview current month',
    fuzzySessions.type === 'read' && fuzzySessions.tool === 'sessions_overview'
      && fuzzySessions.args.group_id === GROUP && fuzzySessions.args.month === '2026-11',
    JSON.stringify(fuzzySessions))
  const fuzzyHw = await plan('تكليف مجموعة السبت')
  check('«تكليف مجموعة السبت» → homework_summary for the named group',
    fuzzyHw.type === 'read' && fuzzyHw.tool === 'homework_summary'
      && fuzzyHw.args.group_id === GROUP, JSON.stringify(fuzzyHw))
  const fuzzyHelp = await plan('ازاي استخدمك؟')
  check('«ازاي استخدمك؟» → capabilities headline + grid via similarity',
    fuzzyHelp.type === 'answer' && fuzzyHelp.text.includes('اختار إجراء من الأزرار')
      && (fuzzyHelp.options ?? []).length >= 7,
    JSON.stringify(fuzzyHelp).slice(0, 200))

  // إجراءات بالتشابه تبقى اقتراحات (آلة التأكيد نفسها — لا تنفيذ مباشر)
  const fuzzyGen = await plan('جهز جلسات مجموعة السبت الشهر الجاي')
  check('«جهز جلسات .. الشهر الجاي» → action generate_sessions 2026-12 (proposal)',
    fuzzyGen.type === 'action' && fuzzyGen.tool === 'generate_sessions'
      && fuzzyGen.payload.group_id === GROUP && fuzzyGen.payload.month === '2026-12',
    JSON.stringify(fuzzyGen))
  const fuzzyAdd = await plan('حط طالب كريم سامي في مجموعة السبت')
  check('«حط طالب ..» → action add_student, raw name preserved (proposal)',
    fuzzyAdd.type === 'action' && fuzzyAdd.tool === 'add_student'
      && fuzzyAdd.payload.name === 'كريم سامي' && fuzzyAdd.payload.group_id === GROUP,
    JSON.stringify(fuzzyAdd))

  // الصدق: تعادل القمة = توضيح بالخيارات، ودون العتبة = الرد المصمم نفسه
  const tie = await plan('ديون وتغيب الطلاب')
  check('tied top intents → designed clarification with both as option buttons (no guess, no read)',
    tie.type === 'answer' && tie.text.includes('قريبة من أكتر من أمر')
      && (tie.options ?? []).some((o) => o.id === 'unpaid_students' && o.message === 'مين عليه متأخرات؟')
      && (tie.options ?? []).some((o) => o.id === 'absence_summary' && o.message === 'مين غاب أكتر من 3 مرات؟'),
    JSON.stringify(tie).slice(0, 300))
  const below = await plan('عاوز أطلب أجازة بكرة')
  check('below threshold → the same designed fallback + grid (never fake understanding)',
    below.type === 'answer' && below.text.includes('اختار إجراء من الأزرار دي')
      && (below.options ?? []).length >= 7,
    JSON.stringify(below).slice(0, 200))

  // غموض المجموعة داخل مسار التشابه يبقى توضيحاً بالقائمة
  const detTwo = new DeterministicPlanner({
    loadGroups: async () => [
      { id: 'g-sat', name: 'مجموعة السبت' },
      { id: 'g-sat-tue', name: 'مجموعة السبت والثلاثاء' },
    ],
    now: () => NOW,
  })
  const fuzzyAmbiguous = await detTwo.plan({
    message: 'مواعيد مجموعة السبت والثلاثاء', teacherId: TEACHER, history: [],
  })
  check('similarity path + two matching groups → clarification with both as option buttons',
    fuzzyAmbiguous.type === 'answer' && fuzzyAmbiguous.text.includes('بيطابق أكتر من مجموعة')
      && (fuzzyAmbiguous.options ?? []).some((o) => o.label === 'مجموعة السبت والثلاثاء'),
    JSON.stringify(fuzzyAmbiguous))
}

// --- محرك التصنيف الاحتمالي (إعادة هيكلة 2026-12-03) ---------------------------
// تجذيع/تشابه غني، أعداد بالحروف، حلّ مجموعات ضبابي، حارس واجب لا يعترض
// الأسئلة، متابعات سياقية مجتزأة، وأسئلة مركّبة ببدائل مرتّبة.
console.log('DETERMINISTIC PLANNER — PROBABILISTIC ENGINE (restructure 2026-12-03):')
{
  const { world } = makeWorld()
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW, // 2026-11-25
  })
  const plan = (message, history = []) =>
    det.plan({ message, teacherId: TEACHER, history })

  check('stem: «المتأخرين» and «حصلنا» unify with their base cues',
    stemArabicToken('المتاخرين') === 'متاخر' && stemArabicToken('حصلنا') === 'حصل'
      && stemArabicToken('حصلت') === 'حصل',
    `${stemArabicToken('المتاخرين')}/${stemArabicToken('حصلنا')}`)
  check('rich similarity: inflection = 0.95, substring accident («مين» in «لمينا») stays weak',
    richTokenSimilarity('حصلنا', 'حصلت') === 0.95
      && richTokenSimilarity('مين', 'لمينا') < 0.7,
    `${richTokenSimilarity('حصلنا', 'حصلت')}/${richTokenSimilarity('مين', 'لمينا')}`)

  const inflected = await plan('حصلنا كام الشهر اللي فات؟')
  check('«حصلنا» (inflected verb) → collection 2026-10',
    inflected.type === 'read' && inflected.tool === 'collection_summary'
      && inflected.args.from === '2026-10-01', JSON.stringify(inflected))
  const wordNumber = await plan('مين غاب اكتر من خمس مرات؟')
  // «اكتر من خمس» صارم: الحد الأدنى 6 (عيب QA 2026-12-11 — كان >= 5)
  check('«خمس مرات» (number word) → absence_summary min 6 (strict)',
    wordNumber.type === 'read' && wordNumber.tool === 'absence_summary'
      && wordNumber.args.min_absences === 6, JSON.stringify(wordNumber))
  const noHijack = await plan('مين مبيجيش الحصص؟')
  check('«مين مبيجيش الحصص؟» → absence (sessions weak cue does not veto a full intent)',
    noHijack.type === 'read' && noHijack.tool === 'absence_summary',
    JSON.stringify(noHijack))
  const questionHw = await plan('مين سلم الواجب؟ مجموعة السبت')
  check('«مين سلّم الواجب؟» (question form) → homework read, not the set-homework guard',
    questionHw.type === 'read' && questionHw.tool === 'homework_summary'
      && questionHw.args.group_id === GROUP, JSON.stringify(questionHw))
  const compound = await plan('مين غاب كتير ومين عليه متأخرات؟')
  check('compound question → both intents survive (one read or a ranked clarification)',
    (compound.type === 'read'
      && ['absence_summary', 'unpaid_students'].includes(compound.tool))
      || (compound.type === 'answer'
        && (compound.options ?? []).some((o) => o.id === 'absence_summary')
        && (compound.options ?? []).some((o) => o.id === 'unpaid_students')),
    JSON.stringify(compound).slice(0, 200))

  // متابعات سياقية: جزء مجتزأ بعد سؤال/طلب سابق يكمل من السياق
  const monthFollow = await plan('الشهر الجاي', [
    { role: 'user', text: 'ولد حصص مجموعة السبت' },
    { role: 'assistant', text: 'لأي شهر أولّد الحصص؟' },
  ])
  check('follow-up «الشهر الجاي» after a generate request → generate_sessions 2026-12',
    monthFollow.type === 'action' && monthFollow.tool === 'generate_sessions'
      && monthFollow.payload.month === '2026-12', JSON.stringify(monthFollow))
  const collFollow = await plan('والشهر اللي فات؟', [
    { role: 'user', text: 'حصّلت كام الشهر ده؟' },
    { role: 'assistant', text: 'تحصيل الشهر الحالي' },
  ])
  check('follow-up «والشهر اللي فات؟» after a collection read → collection 2026-10',
    collFollow.type === 'read' && collFollow.tool === 'collection_summary'
      && collFollow.args.from === '2026-10-01', JSON.stringify(collFollow))
  const freshLong = await plan('ايه اخبار الطقس النهاردة؟', [
    { role: 'user', text: 'حصّلت كام الشهر ده؟' },
    { role: 'assistant', text: 'تحصيل الشهر الحالي' },
  ])
  check('a full new question is never hijacked by old context → designed fallback',
    freshLong.type === 'answer' && freshLong.text.includes('اختار إجراء من الأزرار دي'),
    JSON.stringify(freshLong).slice(0, 160))

  // حلّ ضبابي لاسم مجموعة مكتوب بخطأ (مجموعتان — الحرفي لا يكفي)
  const detTypo = new DeterministicPlanner({
    loadGroups: async () => [
      { id: 'g-sat', name: 'مجموعة السبت' },
      { id: 'g-mon', name: 'مجموعة الاثنين' },
    ],
    now: () => NOW,
  })
  const typoGroup = await detTypo.plan({
    message: 'واجب مجوعة السبت', teacherId: TEACHER, history: [],
  })
  check('«واجب مجوعة السبت» (typo in the group name) → homework for مجموعة السبت',
    typoGroup.type === 'read' && typoGroup.tool === 'homework_summary'
      && typoGroup.args.group_id === 'g-sat', JSON.stringify(typoGroup))
}

// --- الردود التفاعلية (تصحيح المالك 2026-12-03: أزرار لا فقرات) ------------------
console.log('INTERACTIVE REPLIES — OPTION BUTTONS + COPY AUDIT (owner 2026-12-03):')
{
  const { world, deps } = makeWorld()
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW, // 2026-11-25
  })
  const plan = (message) => det.plan({ message, teacherId: TEACHER, history: [] })

  // شبكة القدرات: كل نية حقيقية زر نشط برسالة قابلة للإرسال،
  // والقدرات المخططة أزرار معطّلة بشارة «قريبًا» بلا رسالة إرسال
  const grid = deterministicCapabilityOptions()
  const activeGrid = grid.filter((o) => !o.disabled)
  const soonGrid = grid.filter((o) => o.disabled)
  check('capability grid: every real intent is an active button with a sendable message',
    ['unpaid_students', 'absence_summary', 'collection_summary', 'homework_summary',
      'sessions_overview', 'generate_sessions', 'add_student', 'set_homework']
      .every((id) => activeGrid.some(
        (o) => o.id === id && typeof o.message === 'string' && o.message.length > 0)),
    JSON.stringify(grid.map((o) => o.id)))
  check('capability grid: planned capabilities are disabled soon-badged buttons (designed state)',
    soonGrid.length >= 1 && soonGrid.every((o) => o.badge === 'soon' && !o.message),
    JSON.stringify(soonGrid))

  // توضيح الشهر في التوليد: زرا الشهر الحالي/الجاي برسائل كاملة باسم المجموعة
  const monthClar = await plan('ولّد حصص مجموعة السبت')
  check('generate without a month → month option buttons with full group commands',
    monthClar.type === 'answer'
      && (monthClar.options ?? []).some(
        (o) => o.id === 'month_current' && o.message === 'ولّد حصص مجموعة السبت الشهر ده')
      && (monthClar.options ?? []).some(
        (o) => o.id === 'month_next' && o.message === 'ولّد حصص مجموعة السبت الشهر الجاي'),
    JSON.stringify(monthClar))

  // سلسلة تفاعلية كاملة: ضغط زر توضيح مجموعة يصل لمجموعته فعلاً
  const detTwo = new DeterministicPlanner({
    loadGroups: async () => [
      { id: 'g-sat', name: 'مجموعة السبت' },
      { id: 'g-mon', name: 'مجموعة الاثنين' },
    ],
    now: () => NOW,
  })
  const clar = await detTwo.plan({ message: 'الواجب', teacherId: TEACHER, history: [] })
  const monOption = (clar.options ?? []).find((o) => o.label === 'مجموعة الاثنين')
  const followed = monOption
    ? await detTwo.plan({ message: monOption.message ?? '', teacherId: TEACHER, history: [] })
    : null
  check('tapping a group clarification button routes to that group (homework read)',
    followed !== null && followed.type === 'read' && followed.tool === 'homework_summary'
      && followed.args.group_id === 'g-mon',
    JSON.stringify({ clar, followed }))

  // إرشاد تعليم الواجب يحمل زر الخطوة الأولى (ملخص الواجب)
  const guidance = await plan('علّم واجب أحمد')
  check('set-homework guidance carries the homework-summary starter button',
    guidance.type === 'answer'
      && (guidance.options ?? []).some(
        (o) => o.id === 'homework_summary' && o.message === 'واجب مجموعة'),
    JSON.stringify(guidance))

  // العقد على السلك: الرد النصي يحمل الخيارات أعلى جسم الرد (حقل إضافي)
  const helpMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'مساعدة' }),
    { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }, deps, det, quiet)
  const helpBody = await helpMsg.json()
  check('handler: «مساعدة» → answered with the options grid as a top-level additive field',
    helpMsg.status === 200 && helpBody.status === 'answered'
      && helpBody.tool === 'assistant_answer'
      && Array.isArray(helpBody.options) && helpBody.options.length === grid.length
      && helpBody.result.text === deterministicCapabilitiesText(),
    JSON.stringify(helpBody).slice(0, 300))

  // تدقيق النسخ: لا صياغة عجز أو إنكار فهم في أي نص رد مصمم أو اسم زر
  const BANNED_REPLY_COPY =
    /مقدرش|مبيعرفش|لا أستطيع|مش هقدر|مش بقدر|لا يمكنني|غير قادر|مش فاهم|لا أفهم|can't|cannot|unable|don'?t understand/i
  const replyTexts = [
    deterministicCapabilitiesText(),
    deterministicFallbackText(),
    setHomeworkGuidanceText(),
    monthClar.text,
    clar.text,
    guidance.text,
  ]
  check('copy audit: no inability / understanding-denial phrasing in designed reply texts or button labels',
    replyTexts.every((tx) => !BANNED_REPLY_COPY.test(tx))
      && grid.every((o) => !BANNED_REPLY_COPY.test(o.label)),
    JSON.stringify(replyTexts))
}

// --- بوابة تجربة ذكاء المنصة (قائمة سماح — أمر مالك 2026-11-30) ----------------
console.log('AI GATE — PLATFORM KEY ALLOWLIST:')
{
  const { world, deps } = makeWorld()
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW,
  })
  const OTHER_TEACHER = '55555555-5555-4555-8555-555555555555'
  const AI_ENV = {
    ASSISTANT_ENABLED: 'true',
    ASSISTANT_PLANNER: 'deterministic',
    ASSISTANT_AI_TEACHER_IDS: TEACHER,
  }

  // تحليل القائمة: فواصل ومسافات تُقصّ، والفارغ/الغائب = لا أحد
  check('parseAiTeacherIds: trims, splits, drops empties',
    [...parseAiTeacherIds(` ${TEACHER} , ${OTHER_TEACHER} ,, `)].join('|')
      === `${TEACHER}|${OTHER_TEACHER}`)
  check('parseAiTeacherIds: empty/absent → empty set',
    parseAiTeacherIds('').size === 0 && parseAiTeacherIds(undefined).size === 0
      && parseAiTeacherIds(' , ').size === 0)
  check('isAiTeacherAllowed reads the env list',
    isAiTeacherAllowed(TEACHER, { ASSISTANT_AI_TEACHER_IDS: TEACHER }) === true
      && isAiTeacherAllowed(OTHER_TEACHER, { ASSISTANT_AI_TEACHER_IDS: TEACHER }) === false
      && isAiTeacherAllowed(TEACHER, {}) === false)

  // مخططا مزوّد وهميان: ناجح يعدّ نداءاته، وفاشل يرمي خطأ مزوّد معقّماً
  let okCalls = 0
  const providerOk = {
    plan: async () => { okCalls++; return { type: 'answer', text: 'AI-ANSWER-TEXT' } },
  }
  let failCalls = 0
  const providerFail = {
    plan: async () => {
      failCalls++
      throw new PlannerError('provider error (HTTP 500): boom', 'provider_error', 502)
    },
  }
  const platDeps = {
    ...deps,
    platformKeyStatus: () => ({ configured: true, provider: 'gemini', model: 'gemini-3.1-flash-lite' }),
  }
  const gated = (primary, configured = true) => new GatedAiPlanner({
    primary,
    fallback: det,
    isAllowed: (t) => parseAiTeacherIds(AI_ENV.ASSISTANT_AI_TEACHER_IDS).has(t),
    platformConfigured: () => configured,
  })

  // (أ) مدرج + مفتاح منصة مضبوط → مسار المزوّد هو من يجيب
  const aiMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'سؤال حر تماماً' }),
    AI_ENV, platDeps, gated(providerOk), quiet)
  const aiBody = await aiMsg.json()
  check('allowlisted + platform key → provider path answers',
    aiMsg.status === 200 && aiBody.status === 'answered' && aiBody.tool === 'assistant_answer'
      && aiBody.result.text === 'AI-ANSWER-TEXT' && okCalls === 1,
    JSON.stringify(aiBody).slice(0, 200))

  // (ب) فشل المزوّد → رجوع حتمي داخل نفس الطلب: قراءة منمّطة تُنفَّذ
  const fbMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    AI_ENV, platDeps, gated(providerFail), quiet)
  const fbBody = await fbMsg.json()
  check('provider failure → deterministic fallback answers the same request',
    fbMsg.status === 200 && fbBody.status === 'answered' && fbBody.tool === 'unpaid_students'
      && failCalls === 1, JSON.stringify(fbBody).slice(0, 200))
  // وفشله مع رسالة حرة → الرد الحتمي المصمم، لا خطأ خام أبداً
  const fbFree = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'كلام حر لا يفهمه الحتمي' }),
    AI_ENV, platDeps, gated(providerFail), quiet)
  const fbFreeBody = await fbFree.json()
  check('provider failure on free text → designed deterministic fallback headline + grid',
    fbFree.status === 200 && fbFreeBody.tool === 'assistant_answer'
      && fbFreeBody.result.text.includes('اختار إجراء من الأزرار دي') && failCalls === 2,
    JSON.stringify(fbFreeBody).slice(0, 200))

  // (ج) غير مدرج + مفتاح مضبوط → حتمي حرفياً والمزوّد لا يُستدعى إطلاقاً
  const beforeC = okCalls
  const otherMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: OTHER_TEACHER, message: 'unpaid' }),
    AI_ENV, platDeps, gated(providerOk), quiet)
  const otherBody = await otherMsg.json()
  check('non-allowlisted → deterministic path, provider never called',
    otherMsg.status === 200 && otherBody.tool === 'unpaid_students' && okCalls === beforeC,
    JSON.stringify(otherBody).slice(0, 200))

  // (د) قائمة فارغة → الجميع حتمي والمزوّد لا يُستدعى
  const gatedNone = new GatedAiPlanner({
    primary: providerOk,
    fallback: det,
    isAllowed: (t) => parseAiTeacherIds('').has(t),
    platformConfigured: () => true,
  })
  const beforeD = okCalls
  const noneMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }, platDeps, gatedNone, quiet)
  const noneBody = await noneMsg.json()
  check('empty allowlist → deterministic for everyone, provider never called',
    noneMsg.status === 200 && noneBody.tool === 'unpaid_students' && okCalls === beforeD,
    JSON.stringify(noneBody).slice(0, 200))

  // مدرج لكن مفتاح المنصة غير مضبوط → حتمي والمزوّد لا يُستدعى
  const beforeE = okCalls
  const noKeyMsg = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    AI_ENV, deps, gated(providerOk, false), quiet)
  const noKeyBody = await noKeyMsg.json()
  check('allowlisted but platform key not configured → deterministic, provider never called',
    noKeyMsg.status === 200 && noKeyBody.tool === 'unpaid_students' && okCalls === beforeE,
    JSON.stringify(noKeyBody).slice(0, 200))

  // الحالة: المدرج + مفتاح → provider/platform؛ غيره يبقى حتمياً حرفياً
  const stAi = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    AI_ENV, platDeps, gated(providerOk), quiet)
  const stAiBody = await stAi.json()
  check('status: allowlisted + platform key → planner_mode provider, needs_key true, source platform',
    stAi.status === 200 && stAiBody.planner_mode === 'provider' && stAiBody.needs_key === true
      && stAiBody.has_key === true && stAiBody.key_source === 'platform'
      && stAiBody.provider === 'gemini', JSON.stringify(stAiBody).slice(0, 200))
  const stOther = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: OTHER_TEACHER }),
    AI_ENV, platDeps, gated(providerOk), quiet)
  const stOtherBody = await stOther.json()
  check('status: non-allowlisted → deterministic + needs_key false (unchanged)',
    stOther.status === 200 && stOtherBody.planner_mode === 'deterministic'
      && stOtherBody.needs_key === false, JSON.stringify(stOtherBody).slice(0, 200))
  const stNoKey = await handleAssistantChat(
    req('owner-token', { action: 'status', teacher_id: TEACHER }),
    AI_ENV, deps, gated(providerOk, false), quiet)
  const stNoKeyBody = await stNoKey.json()
  check('status: allowlisted but no platform key → deterministic (unchanged)',
    stNoKey.status === 200 && stNoKeyBody.planner_mode === 'deterministic'
      && stNoKeyBody.needs_key === false && stNoKeyBody.has_key === false,
    JSON.stringify(stNoKeyBody).slice(0, 200))

  // حد رسائل الذكاء يسبق البوابة: تجاوز الحد → 429 والمزوّد لا يُستدعى
  const limitedDeps = {
    ...platDeps,
    checkAiLimit: async () => ({ allowed: false, limit: 100, used: 100 }),
  }
  const beforeF = okCalls
  const limited = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'سؤال حر' }),
    AI_ENV, limitedDeps, gated(providerOk), quiet)
  const limitedBody = await limited.json()
  check('AI limit reached → 429 before the gate, provider never called',
    limited.status === 429 && limitedBody.error.code === 'limit_reached' && okCalls === beforeF,
    JSON.stringify(limitedBody).slice(0, 200))
}

// ============================================================================
// نص الإجابة المختصر (بند 6 «هـ»): buildReadAnswerText دالة نقية فوق
// بيانات القراءة — عنوان + إجماليات + أول 5 أسطر + «…وN كمان» — وتُرفق
// بالرد في answer_text فقط: حمولة التدقيق تبقى البيانات الكاملة.
// ============================================================================
console.log('REPLY SHORTENING (item 6e):')
{
  const sevenUnpaid = {
    count: 7,
    total_balance: 700,
    overdue_total: 0,
    students: Array.from({ length: 7 }, (_, i) => ({
      student_id: `x${i + 1}`,
      name: `طالب ${i + 1}`,
      balance: 100,
      overdue_balance: 0,
      open_invoices: 1,
    })),
  }
  const capped = buildReadAnswerText('unpaid_students', sevenUnpaid)
  const cappedLines = capped ? capped.split('\n') : []
  check('answer text: headline + totals + exactly 5 lines + «…و2 كمان»',
    cappedLines.length === 8
      && cappedLines[0] === 'المتأخرات الحالية'
      && cappedLines[1] === 'الإجمالي: 700 ج — على 7 طلاب'
      && cappedLines.filter((l) => l.startsWith('•')).length === 5
      && cappedLines[7] === '…و2 كمان',
    String(capped))
  const three = buildReadAnswerText('unpaid_students', {
    ...sevenUnpaid,
    count: 3,
    students: sevenUnpaid.students.slice(0, 3),
  })
  check('answer text: at/under the cap there is no rest line',
    three !== null && !three.includes('كمان') && three.split('\n').length === 5,
    String(three))
  check('answer text: empty unpaid read gets its designed empty text',
    buildReadAnswerText('unpaid_students', { count: 0, total_balance: 0, students: [] })
      === 'المتأخرات الحالية\nمفيش طلاب عليهم متأخرات.')
  const coll = buildReadAnswerText('collection_summary', {
    from: '2026-11-01', to: '2026-11-30', total: 150, count: 2,
    by_method: { cash: 100, instapay: 50 },
  })
  check('answer text: collection methods render with Arabic labels',
    coll !== null && coll.includes('• كاش: 100 ج') && coll.includes('• إنستاباي: 50 ج')
      && coll.includes('الإجمالي: 150 ج من 2 دفعتين'),
    String(coll))
  check('answer text: homework without a session gets its designed text',
    buildReadAnswerText('homework_summary', { group_id: GROUP, session: null, attended: 0, submitted: 0, pending: 0, pending_students: [] })
      === 'المجموعة دي لسه ما عندهاش حصص.')
  const sevenSessions = buildReadAnswerText('sessions_overview', {
    group_id: GROUP, month: '2026-11', count: 7,
    sessions: Array.from({ length: 7 }, (_, i) => ({
      id: `ss${i + 1}`, session_date: `2026-11-0${i + 1}`, start_time: '17:00:00', kind: 'regular', status: 'scheduled',
    })),
  })
  check('answer text: sessions cap at 5 lines with the rest line and HH:MM times',
    sevenSessions !== null && sevenSessions.split('\n').length === 8
      && sevenSessions.includes('• 2026-11-01 — 17:00')
      && sevenSessions.endsWith('…و2 كمان'),
    String(sevenSessions))
  check('answer text: unknown tool / malformed data → null (client keeps structured rendering)',
    buildReadAnswerText('future_tool', { a: 1 }) === null
      && buildReadAnswerText('unpaid_students', null) === null
      && buildReadAnswerText('unpaid_students', 'x') === null)

  // تكامل عبر المعالج: الرد يحمل answer_text وحمولة التدقيق هي
  // البيانات الكاملة نفسها بلا الحقل الجديد
  const { world, deps } = makeWorld()
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW,
  })
  const DET_ON = { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }
  const resp = await handleAssistantChat(
    req('owner-token', { action: 'message', teacher_id: TEACHER, message: 'unpaid' }),
    DET_ON, deps, det, quiet)
  const body = await resp.json()
  const auditRun = world.runs.find((r) => r.id === body.run_id)
  check('handler: read response carries answer_text built from the same data',
    resp.status === 200 && typeof body.answer_text === 'string'
      && body.answer_text.startsWith('المتأخرات الحالية')
      && body.answer_text.includes(
        `${body.result.total_balance.toLocaleString('en-US')} ج`),
    JSON.stringify(body).slice(0, 300))
  check('handler: audit payload stays the full data — no answer_text inside',
    !!auditRun && JSON.stringify(auditRun.result) === JSON.stringify(body.result)
      && !('answer_text' in (auditRun.result ?? {})),
    JSON.stringify(auditRun?.result ?? null).slice(0, 200))
}

// --- الجيل التالي: قراءات مركّبة + إجراء مجمّع + اقتراحات متابعة ------------
console.log('NEXT-GEN — COMPOSITE READS, BATCH ACTIONS, FOLLOW-UPS:')
{
  const { world, deps } = makeWorld()
  const GROUP2 = '55555555-5555-4555-8555-555555555555'
  world.groups.push({ id: GROUP2, name: 'مجموعة الاثنين' })
  world.sessions.push(
    { id: 'sess-mon', group_id: GROUP2, session_date: '2026-11-24', start_time: '18:00', kind: 'regular', status: 'held' },
    { id: 'sess-today', group_id: GROUP, session_date: '2026-11-25', start_time: '16:00', kind: 'regular', status: 'scheduled' },
  )
  world.homeworkRows.push(
    { session_id: 'sess-mon', student_id: 's1', status: 'p', homework_done: true, starred: false },
    { session_id: 'sess-mon', student_id: 's2', status: 'p', homework_done: true, starred: false },
    { session_id: 'sess-today', student_id: 's1', status: 'p', homework_done: true, starred: false },
    { session_id: 'sess-today', student_id: 's4', status: 'p', homework_done: false, starred: false },
  )
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW,
  })
  const DET_ON = { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }
  const send = (token, message) =>
    handleAssistantChat(
      req(token, { action: 'message', teacher_id: TEACHER, message }),
      DET_ON, deps, det, quiet)

  // ملخص اليوم: حصص النهاردة + تحصيل + إجمالي متأخرات في قراءة واحدة
  // (fetchPayments الوهمية ترجع كل الصفوف كاختبارات التحصيل القائمة)
  const brief = await send('owner-token', 'ملخص اليوم')
  const briefBody = await brief.json()
  check('next-gen: «ملخص اليوم» → daily_brief with today sessions and totals',
    brief.status === 200 && briefBody.tool === 'daily_brief'
      && briefBody.result.date === '2026-11-25'
      && briefBody.result.sessions_count === 1
      && briefBody.result.sessions[0].group_name === 'مجموعة السبت'
      && briefBody.result.collection.total === 300
      && briefBody.result.unpaid.count === 2
      && briefBody.result.unpaid.total_balance === 1050
      && typeof briefBody.answer_text === 'string'
      && briefBody.answer_text.startsWith('ملخص اليوم'),
    JSON.stringify(briefBody).slice(0, 300))
  check('next-gen: read responses carry follow-up options (التالي المحتمل)',
    Array.isArray(briefBody.options)
      && briefBody.options.some((o) => o.id === 'unpaid_students')
      && briefBody.options.some((o) => o.id === 'absence_summary')
      && followUpOptionsFor('unpaid_students').some((o) => o.id === 'daily_brief')
      && followUpOptionsFor('no_such_tool').length === 0,
    JSON.stringify(briefBody.options ?? null))

  // تقرير مجموعة مركّب: حصص الشهر + واجب آخر حصة + متأخرات المجموعة
  const report = await send('owner-token', 'تقرير مجموعة السبت')
  const reportBody = await report.json()
  check('next-gen: «تقرير مجموعة السبت» → group_report composing sessions+homework+unpaid',
    report.status === 200 && reportBody.tool === 'group_report'
      && reportBody.result.group_name === 'مجموعة السبت'
      && reportBody.result.sessions_count === 3
      && reportBody.result.homework.attended === 2
      && reportBody.result.homework.submitted === 1
      && reportBody.result.unpaid.count === 2
      && reportBody.result.unpaid.total_balance === 1050
      && typeof reportBody.answer_text === 'string'
      && reportBody.answer_text.startsWith('تقرير مجموعة السبت'),
    JSON.stringify(reportBody).slice(0, 300))

  // مقارنة مجموعتين جنباً لجنب مع حكم الأعلى في تسليم الواجب
  const cmp = await send('owner-token', 'قارن بين مجموعة السبت ومجموعة الاثنين')
  const cmpBody = await cmp.json()
  check('next-gen: compare → per-group standing and a verdict line',
    cmp.status === 200 && cmpBody.tool === 'compare_groups'
      && cmpBody.result.groups.length === 2
      && cmpBody.result.groups[0].sessions_count === 3
      && cmpBody.result.groups[1].sessions_count === 1
      && cmpBody.result.groups[1].homework.rate === 100
      && typeof cmpBody.answer_text === 'string'
      && cmpBody.answer_text.includes('الأعلى في تسليم الواجب: مجموعة الاثنين'),
    JSON.stringify(cmpBody).slice(0, 300))

  // بوابات التقاطع: عضو الحضور فقط لا يلمس أي قراءة مركّبة
  for (const [label, message] of [
    ['daily_brief', 'ملخص اليوم'],
    ['group_report', 'تقرير مجموعة السبت'],
    ['compare_groups', 'قارن بين مجموعة السبت ومجموعة الاثنين'],
  ]) {
    const denied = await send('member-token', message)
    check(`next-gen: member without the full permission intersection → 403 (${label})`,
      denied.status === 403, `status=${denied.status}`)
  }

  // إجراء مجمّع: اقتراح واحد بهاش واحد ينفّذ خطوتين بعد التأكيد فقط
  check('next-gen: batchStepsOf rejects nested batches and single-step payloads',
    batchStepsOf({ steps: [{ tool: 'batch_actions', payload: {} }, { tool: 'add_student', payload: {} }] }) === null
      && batchStepsOf({ steps: [{ tool: 'add_student', payload: {} }] }) === null
      && batchStepsOf({ steps: [{ tool: 'add_student', payload: {} }, { tool: 'generate_sessions', payload: {} }] }) !== null)
  const studentsBefore = world.insertedStudents.length
  const monthsBefore = world.generatedMonths.size
  const batchMsg = await send(
    'owner-token',
    'ولّد حصص مجموعة السبت الشهر الجاي وضيف طالب كريم سامي في مجموعة السبت')
  const batchBody = await batchMsg.json()
  check('next-gen: compound actions → ONE batch proposal, zero writes before confirm',
    batchMsg.status === 200 && batchBody.status === 'proposed'
      && batchBody.tool === 'batch_actions'
      && Array.isArray(batchBody.preview?.steps) && batchBody.preview.steps.length === 2
      && batchBody.preview.steps.map((s) => s.tool).sort().join(',')
        === 'add_student,generate_sessions'
      && world.insertedStudents.length === studentsBefore
      && world.generatedMonths.size === monthsBefore,
    JSON.stringify(batchBody).slice(0, 300))
  const wrongHash = await handleAssistantChat(
    req('owner-token', {
      action: 'confirm', teacher_id: TEACHER,
      run_id: batchBody.run_id, payload_hash: 'deadbeef',
    }),
    DET_ON, deps, det, quiet)
  check('next-gen: batch confirm with a wrong hash → 409 and still zero writes',
    wrongHash.status === 409
      && world.insertedStudents.length === studentsBefore
      && world.generatedMonths.size === monthsBefore,
    `status=${wrongHash.status}`)
  const confirmed = await handleAssistantChat(
    req('owner-token', {
      action: 'confirm', teacher_id: TEACHER,
      run_id: batchBody.run_id, payload_hash: batchBody.payload_hash,
    }),
    DET_ON, deps, det, quiet)
  const confBody = await confirmed.json()
  check('next-gen: batch confirm executes both steps once, in one run',
    confirmed.status === 200 && confBody.status === 'executed'
      && Array.isArray(confBody.result?.steps) && confBody.result.steps.length === 2
      && world.insertedStudents.length === studentsBefore + 1
      && world.insertedStudents[world.insertedStudents.length - 1].name === 'كريم سامي'
      && world.generatedMonths.has(`${GROUP}:2026-12`),
    JSON.stringify(confBody).slice(0, 300))
  const memberBatch = await send(
    'member-token',
    'ولّد حصص مجموعة السبت الشهر الجاي وضيف طالب كريم سامي في مجموعة السبت')
  check('next-gen: member missing a sub-step permission → batch refused 403, zero writes',
    memberBatch.status === 403
      && world.insertedStudents.length === studentsBefore + 1,
    `status=${memberBatch.status}`)

  // عيب حي (اختبار المالك 2026-12-04): استخراج اسم الطالب يقف عند
  // محدّد المجموعة بأي إملاء، ومجموعة وحيدة باسم مختلف عن المسمّاة
  // صراحة لا تُخمَّن صامتاً — توضيح بدل التنفيذ عليها
  check('defect: student name stops at the group marker in both spellings (مجموعة/مجموعه)',
    extractAddedStudentName('أضف طالب كريم سامي في مجموعة السبت') === 'كريم سامي'
      && extractAddedStudentName('أضف طالب كريم سامي في مجموعه السبت') === 'كريم سامي',
    extractAddedStudentName('أضف طالب كريم سامي في مجموعه السبت'))
  const detOther = new DeterministicPlanner({
    loadGroups: async () => [{ id: 'g-ar', name: 'عربي أولى ثانوي' }],
    now: () => NOW,
  })
  const misAdd = await detOther.plan({
    message: 'أضف طالب كريم سامي في مجموعة السبت', teacherId: TEACHER, history: [],
  })
  const misHw = await detOther.plan({
    message: 'واجب مجموعة السبت', teacherId: TEACHER, history: [],
  })
  check('defect: an explicitly named group that does not match the only group → clarification, never a silent guess',
    misAdd.type === 'answer' && misHw.type === 'answer',
    JSON.stringify({ misAdd, misHw }).slice(0, 200))
}

// --- جولة التطوير الثانية: بحث موحّد + تنبيهات + تذكيرات + حزمة جزئية ------
console.log('ROUND 2 — ENTITY SEARCH, ALERT RULES, REMINDERS, PARTIAL BATCH:')
{
  const { world, deps } = makeWorld()
  const GROUP2 = '55555555-5555-4555-8555-555555555555'
  world.groups.push({ id: GROUP2, name: 'مجموعة الاثنين' })
  const det = new DeterministicPlanner({
    loadGroups: async () => world.groups,
    now: () => NOW,
  })
  const DET_ON = { ASSISTANT_ENABLED: 'true', ASSISTANT_PLANNER: 'deterministic' }
  const send = (token, message, history) =>
    handleAssistantChat(
      req(token, { action: 'message', teacher_id: TEACHER, message, ...(history ? { history } : {}) }),
      DET_ON, deps, det, quiet)
  const confirm = (token, body) =>
    handleAssistantChat(
      req(token, { action: 'confirm', teacher_id: TEACHER, run_id: body.run_id, payload_hash: body.payload_hash }),
      DET_ON, deps, det, quiet)

  // مطابقة أسماء الكيانات: احتواء وتشابه غني بلا تخمين فضفاض
  check('round2: entityNameMatches — containment and rich similarity, no loose guesses',
    entityNameMatches('كريم', 'كريم سامي') === true
      && entityNameMatches('السبت', 'مجموعة السبت') === true
      && entityNameMatches('احمد', 'كريم سامي') === false
      && entityNameMatches('السبت', 'مجموعة الاثنين') === false)

  // بحث موحّد طرف-لطرف: طالب بالاسم + مجموعة وحصتها
  const searchStudent = await send('owner-token', 'دوّر على طالب أول')
  const searchStudentBody = await searchStudent.json()
  check('round2: «دوّر على طالب أول» → entity_search finds the student',
    searchStudent.status === 200 && searchStudentBody.tool === 'entity_search'
      && searchStudentBody.result.students.length === 1
      && searchStudentBody.result.students[0].id === 's1'
      && typeof searchStudentBody.answer_text === 'string'
      && searchStudentBody.answer_text.includes('طالب أول'),
    JSON.stringify(searchStudentBody).slice(0, 300))
  const searchGroup = await send('owner-token', 'فين مجموعة السبت؟')
  const searchGroupBody = await searchGroup.json()
  check('round2: «فين مجموعة السبت؟» → entity_search finds the group and a session',
    searchGroup.status === 200 && searchGroupBody.tool === 'entity_search'
      && searchGroupBody.result.groups.length === 1
      && searchGroupBody.result.groups[0].id === GROUP
      && searchGroupBody.result.sessions.length === 1,
    JSON.stringify(searchGroupBody).slice(0, 300))
  const memberSearch = await send('member-token', 'دوّر على طالب أول')
  check('round2: member without the students+groups intersection → entity_search 403',
    memberSearch.status === 403, `status=${memberSearch.status}`)

  // قاعدة تنبيه شرطية: اقتراح بلا كتابة ← تأكيد يحفظ ← تقييم حي
  const ruleMsg = await send('owner-token', 'لو غاب طالب أكتر من مرتين بلّغني')
  const ruleBody = await ruleMsg.json()
  check('round2: conditional absence alert → ONE proposal, zero writes before confirm',
    ruleMsg.status === 200 && ruleBody.status === 'proposed'
      && ruleBody.tool === 'create_alert_rule'
      && ruleBody.preview.min_absences === 2
      && world.alertRules.length === 0,
    JSON.stringify(ruleBody).slice(0, 300))
  const ruleConf = await confirm('owner-token', ruleBody)
  const ruleConfBody = await ruleConf.json()
  check('round2: alert rule confirm saves the rule once',
    ruleConf.status === 200 && ruleConfBody.status === 'executed'
      && world.alertRules.length === 1 && world.alertRules[0].min_absences === 2,
    JSON.stringify(ruleConfBody).slice(0, 300))
  const statusMsg = await send('owner-token', 'ايه اخبار التنبيهات؟')
  const statusBody = await statusMsg.json()
  check('round2: alert_status evaluates live — s1 (3 absences) triggers the ≥2 rule, s2 (1) does not',
    statusMsg.status === 200 && statusBody.tool === 'alert_status'
      && statusBody.result.rules.length === 1
      && statusBody.result.rules[0].triggered_count === 1
      && statusBody.result.rules[0].triggered[0].student_id === 's1'
      && typeof statusBody.answer_text === 'string'
      && statusBody.answer_text.startsWith('التنبيهات المحفوظة'),
    JSON.stringify(statusBody).slice(0, 300))
  check('round2: evaluateAlertRules pure — threshold 3 triggers exactly s1',
    evaluateAlertRules(
      [{ id: 'r1', kind: 'absence', min_absences: 3, active: true }],
      world.attendance, world.students,
    )[0].triggered_count === 1)
  // إنشاء مكرر لنفس القاعدة = نفس الصف (idempotent) لا قاعدة ثانية
  const dupMsg = await send('owner-token', 'لو غاب طالب أكتر من مرتين بلّغني')
  const dupConf = await confirm('owner-token', await dupMsg.json())
  check('round2: re-creating the same alert rule is idempotent',
    dupConf.status === 200 && world.alertRules.filter((r) => r.active).length === 1)
  // عضو الحضور يقدر يعمل قاعدة تنبيه (صلاحية الغياب نفسها)
  const memberRule = await send('member-token', 'لو غاب طالب أكتر من 3 مرات بلّغني')
  check('round2: attendance member may propose an alert rule (same domain permission)',
    memberRule.status === 200 && (await memberRule.json()).status === 'proposed',
    `status=${memberRule.status}`)
  // حذف القواعد: بلا عدد = الكل، وبعدها حالة التنبيهات فارغة
  const delMsg = await send('owner-token', 'شيل تنبيه الغياب')
  const delBody = await delMsg.json()
  const delConf = await confirm('owner-token', delBody)
  const delConfBody = await delConf.json()
  check('round2: delete alert rules (all) executes and empties the status',
    delBody.tool === 'delete_alert_rule' && delBody.preview.min_absences === 0
      && delConf.status === 200 && delConfBody.result.deleted === 1
      && world.alertRules.filter((r) => r.active).length === 0,
    JSON.stringify(delConfBody).slice(0, 300))

  // تذكير مستحق النهاردة + قاعدة نشطة → قسمان في ملخص اليوم
  const rule2Msg = await send('owner-token', 'لو غاب طالب أكتر من مرتين بلّغني')
  await confirm('owner-token', await rule2Msg.json())
  const remMsg = await send('owner-token', 'ذكّرني أراجع التحصيل النهاردة')
  const remBody = await remMsg.json()
  check('round2: reminder proposal carries the note and today as due date, zero writes before confirm',
    remMsg.status === 200 && remBody.status === 'proposed'
      && remBody.tool === 'create_reminder'
      && remBody.preview.note === 'أراجع التحصيل'
      && remBody.preview.due_date === '2026-11-25'
      && world.reminders.length === 0,
    JSON.stringify(remBody).slice(0, 300))
  await confirm('owner-token', remBody)
  const brief2 = await send('owner-token', 'ملخص اليوم')
  const brief2Body = await brief2.json()
  check('round2: daily brief carries triggered alerts and due reminders sections',
    brief2.status === 200 && brief2Body.tool === 'daily_brief'
      && Array.isArray(brief2Body.result.alerts)
      && brief2Body.result.alerts[0].triggered_count === 1
      && Array.isArray(brief2Body.result.reminders)
      && brief2Body.result.reminders.length === 1
      && brief2Body.answer_text.includes('تنبيه غياب')
      && brief2Body.answer_text.includes('تذكير: أراجع التحصيل'),
    JSON.stringify(brief2Body).slice(0, 400))
  const memberRem = await send('member-token', 'ذكّرني أتابع المتأخرين بكرة')
  check('round2: member without can_manage_groups → reminder refused 403',
    memberRem.status === 403, `status=${memberRem.status}`)

  // اقتراحات متابعة واعية بالبيانات: لا تذكير بلا نتيجة تستحق المتابعة
  check('round2: data-aware follow-ups — reminder/alert options only when data warrants them',
    !followUpOptionsFor('unpaid_students', { count: 0 }).some((o) => o.id === 'remind_unpaid')
      && followUpOptionsFor('unpaid_students', { count: 2 }).some((o) => o.id === 'remind_unpaid')
      && !followUpOptionsFor('absence_summary', { students: [] }).some((o) => o.id === 'alert_rule')
      && followUpOptionsFor('absence_summary', { students: [{ student_id: 's1' }] })
        .some((o) => o.id === 'alert_rule'))

  // تلخيص المحادثة من طلباتها مصنّفة
  const summary = await send('owner-token', 'لخّص اللي عملناه', [
    { role: 'user', text: 'مين عليه متأخرات؟' },
    { role: 'assistant', text: 'المتأخرات الحالية' },
    { role: 'user', text: 'مين غاب كتير؟' },
    { role: 'assistant', text: 'الغياب المتكرر' },
  ])
  const summaryBody = await summary.json()
  check('round2: «لخّص اللي عملناه» → classified summary of the conversation requests',
    summary.status === 200 && summaryBody.tool === 'assistant_answer'
      && summaryBody.result.text.includes('المتأخرات')
      && summaryBody.result.text.includes('الغياب')
      && summaryBody.result.text.includes('2 طلب'),
    JSON.stringify(summaryBody).slice(0, 300))

  // توليد متعدد الشهور: حزمة 3 خطوات من طلب واحد، تأكيد واحد
  const multiMsg = await send('owner-token', 'ولّد حصص مجموعة السبت لمدة 3 شهور من الشهر الجاي')
  const multiBody = await multiMsg.json()
  check('round2: multi-month generation → ONE batch proposal with 3 month steps',
    multiMsg.status === 200 && multiBody.status === 'proposed'
      && multiBody.tool === 'batch_actions'
      && multiBody.preview.steps.map((s) => s.payload.month).join(',')
        === '2026-12,2027-01,2027-02'
      && !world.generatedMonths.has(`${GROUP}:2026-12`),
    JSON.stringify(multiBody).slice(0, 300))
  const multiConf = await confirm('owner-token', multiBody)
  check('round2: multi-month batch confirm generates all three months',
    multiConf.status === 200
      && world.generatedMonths.has(`${GROUP}:2026-12`)
      && world.generatedMonths.has(`${GROUP}:2027-01`)
      && world.generatedMonths.has(`${GROUP}:2027-02`),
    `status=${multiConf.status}`)

  // حزمة جزئية عند التخطيط: خطوة سليمة + إعلان تخطٍّ في الحمولة نفسها
  check('round2: batchSkippedOf parses declared skips and rejects malformed ones',
    batchSkippedOf({ steps: [] }).length === 0
      && batchSkippedOf({ skipped: [{ tool: 'add_student', reason: 'سبب' }] }).length === 1
      && batchSkippedOf({ skipped: [{ tool: 'add_student', reason: '' }] }) === null
      && batchStepsOf({ steps: [{ tool: 'add_student', payload: {} }] }) === null
      && batchStepsOf({
        steps: [{ tool: 'generate_sessions', payload: {} }],
        skipped: [{ tool: 'add_student', reason: 'سبب' }],
      }) !== null)
  const partialPlan = await det.plan({
    message: 'ولّد حصص مجموعة السبت الشهر الجاي وضيف طالب في مجموعة السبت',
    teacherId: TEACHER, history: [],
  })
  check('round2: plan-time partial batch — buildable step kept, unbuildable declared skipped',
    partialPlan.type === 'action' && partialPlan.tool === 'batch_actions'
      && partialPlan.payload.steps.length === 1
      && partialPlan.payload.steps[0].tool === 'generate_sessions'
      && Array.isArray(partialPlan.payload.skipped)
      && partialPlan.payload.skipped[0].tool === 'add_student',
    JSON.stringify(partialPlan).slice(0, 300))

  // حزمة جزئية عند التأكيد: مجموعة ماتت بعد الاقتراح — خطوتها تُتخطّى
  // معلنةً والأخرى تُنفَّذ (لا إسقاط للكل، لا نجاح صامت)
  const twoMsg = await send('owner-token', 'ولّد حصص مجموعة السبت ومجموعة الاثنين الشهر الجاي')
  const twoBody = await twoMsg.json()
  check('round2: two-group generation → batch proposal with both steps',
    twoMsg.status === 200 && twoBody.tool === 'batch_actions'
      && twoBody.preview.steps.length === 2,
    JSON.stringify(twoBody).slice(0, 300))
  world.groups = world.groups.filter((g) => g.id !== GROUP2)
  const twoConf = await confirm('owner-token', twoBody)
  const twoConfBody = await twoConf.json()
  check('round2: confirm-time partial batch — dead group skipped and declared, live group executed',
    twoConf.status === 200 && twoConfBody.status === 'executed'
      && twoConfBody.result.steps.length === 1
      && twoConfBody.result.partial === true
      && twoConfBody.result.skipped.length === 1
      && twoConfBody.result.skipped[0].tool === 'generate_sessions'
      && twoConfBody.result.skipped[0].reason.includes('المجموعة')
      && world.generatedMonths.has(`${GROUP}:2026-12`)
      && !world.generatedMonths.has(`${GROUP2}:2026-12`),
    JSON.stringify(twoConfBody).slice(0, 400))

  // كل الخطوات ماتت قبل التأكيد: صفر تنفيذ + 422 بالأسباب المعلنة
  world.groups.push({ id: GROUP2, name: 'مجموعة الاثنين' })
  const two2Msg = await send('owner-token', 'ولّد حصص مجموعة السبت ومجموعة الاثنين الشهر الجاي')
  const two2Body = await two2Msg.json()
  const monthsBefore = world.generatedMonths.size
  world.groups = []
  const two2Conf = await confirm('owner-token', two2Body)
  check('round2: all steps dead before confirm → 422, zero writes, run closed failed',
    two2Conf.status === 422
      && world.generatedMonths.size === monthsBefore
      && world.runs.find((r) => r.id === two2Body.run_id)?.status === 'failed',
    `status=${two2Conf.status}`)
}

console.log('ROUND 3 — STRONGER ALGORITHM: ROOTS, ENTITIES, NEGATION, RELATIVE DATES, CORRECTION LEARNING:')
{
  const twoGroups = [
    { id: 'g-sat', name: 'مجموعة السبت' },
    { id: 'g-mon', name: 'مجموعة الاثنين' },
  ]

  // صرف: الجذر يلتقط الصيغ المشتقة والمحذوفة، والأصدقاء الزائفون
  // («مجموعت»/«جمعت»، «طالب»/«أطلب») لا يخترقون العتبات.
  // (عقد الدوال: رموز مطبّعة — كل نداءات الإنتاج تمرّ بالتطبيع)
  const rt = (s) => rootArabicToken(normalizeArabicText(s))
  const rs = (a, b) => richTokenSimilarity(normalizeArabicText(a), normalizeArabicText(b))
  check('round3: root stemmer unifies derived forms',
    rt('المجموعات') === rt('مجموعة'))
  check('round3: root-level match survives prefix deletion (اتخر ~ متأخر)',
    rs('اتخر', 'متأخر') >= 0.85,
    `got ${rs('اتخر', 'متأخر')}`)
  check('round3: root false friend blocked (مجموعت ≠ جمعت)',
    rs('مجموعت', 'جمعت') < 0.9,
    `got ${rs('مجموعت', 'جمعت')}`)
  check('round3: anagram false friend blocked (طالب ≠ أطلب)',
    rs('طالب', 'أطلب') < 0.85,
    `got ${rs('طالب', 'أطلب')}`)
  check('round3: anagram path sees swapped letters (السبت ~ البست)',
    rs('السبت', 'البست') >= 0.8,
    `got ${rs('السبت', 'البست')}`)
  check('round3: trigram dice overlaps shared stems (متاخرين ~ متاخر)',
    trigramDice('متاخرين', 'متاخر') > 0.4,
    `got ${trigramDice('متاخرين', 'متاخر')}`)

  // تواريخ نسبية تُحل لنطاقات فعلية (ساعة البطارية: 2026-11-25)
  const rel = (s) => resolveRelativeDateRange(normalizeArabicText(s), NOW)
  check('round3: relative date — yesterday (with attached ؟)',
    JSON.stringify(rel('حصلت كام امبارح؟')) === JSON.stringify({ from: '2026-11-24', to: '2026-11-24' }),
    JSON.stringify(rel('حصلت كام امبارح؟')))
  check('round3: relative date — last 5 days',
    JSON.stringify(rel('لميت كام في اخر 5 ايام؟')) === JSON.stringify({ from: '2026-11-21', to: '2026-11-25' }),
    JSON.stringify(rel('لميت كام في اخر 5 ايام؟')))
  check('round3: relative date — month start',
    JSON.stringify(rel('من أول الشهر')) === JSON.stringify({ from: '2026-11-01', to: '2026-11-25' }),
    JSON.stringify(rel('من أول الشهر')))
  check('round3: relative date — last week (Sat..Fri)',
    JSON.stringify(rel('الاسبوع اللي فات')) === JSON.stringify({ from: '2026-11-14', to: '2026-11-20' }),
    JSON.stringify(rel('الاسبوع اللي فات')))

  // نطاق النفي: المنفيّ يُخمَّد والمُثبَت بعده يبقى هو المقصود
  {
    const norm = normalizeArabicText('مش طالب حصص، طالب أعرف مين مادفعش')
    const after = applyNegationScope(norm, scoreSimilarityIntents(norm))
    check('round3: negation scope — affirmed intent survives, negated demoted',
      after[0]?.intent === 'unpaid_students',
      JSON.stringify(after.slice(0, 3)))
  }

  // وعي بالكيانات: نية كيانها حاضر تُرجَّح، وغياب الكيان المطلوب يُخفَّض
  {
    const norm = normalizeArabicText('تقرير مجموعة السبت')
    const scored = scoreSimilarityIntents(norm)
    const adj = applyEntityAdjustments(scored, {
      groupMentioned: mentionsAnyGroup(norm, twoGroups),
      monthMentioned: resolveMonthPhrase(norm, NOW) !== null,
      rangeMentioned: false,
    })
    check('round3: entity-aware scoring — group_report wins with its group present',
      adj[0]?.intent === 'group_report',
      JSON.stringify(adj.slice(0, 3)))
  }

  // الاستثناء: «إلا مجموعة السبت» تُقصيها من ملخص اليوم فعلاً
  check('round3: excluded group parses to the named group only',
    parseExcludedGroup(normalizeArabicText('ملخص اليوم إلا مجموعة السبت'), twoGroups)?.id === 'g-sat')
  check('round3: «غير مدفوعة» is not an exception marker',
    parseExcludedGroup(normalizeArabicText('فواتير غير مدفوعة'), twoGroups) === null)
  {
    const det = new DeterministicPlanner({ loadGroups: async () => twoGroups, now: () => NOW })
    const brief = await det.plan({
      message: 'ملخص اليوم لكل المجموعات إلا مجموعة السبت',
      teacherId: TEACHER, history: [],
    })
    check('round3: daily brief excludes the excepted group',
      brief.type === 'read' && brief.tool === 'daily_brief'
        && Array.isArray(brief.args.groups)
        && brief.args.groups.length === 1
        && brief.args.groups[0].id === 'g-mon',
      JSON.stringify(brief).slice(0, 300))
  }

  // انحياز التعلّم كدالة نقية: إشارة من الفائز إلى منافس داخل
  // الهامش تحسم، وإشارة لا تخصّ الفائز لا تفعل شيئاً
  {
    const tie = [
      { intent: 'unpaid_students', score: 1 },
      { intent: 'absence_summary', score: 1 },
    ]
    const hit = applyCorrectionBias(tie, [
      { from_intent: 'unpaid_students', to_intent: 'absence_summary', hits: 1 },
    ])
    check('round3: correction bias — learned winner breaks the tie',
      hit.learnedWinner === 'absence_summary' && hit.scored[0].intent === 'absence_summary')
    const miss = applyCorrectionBias(tie, [
      { from_intent: 'collection_summary', to_intent: 'absence_summary', hits: 3 },
    ])
    check('round3: correction bias — unrelated signal changes nothing',
      miss.learnedWinner === null && miss.scored[0].intent === 'unpaid_students')
  }

  // الحلقة كاملة عبر المخطط: صحّح مرة ← اسأل تاني (جلسة جديدة،
  // مخزن إشارات مشترك) — والتصحيح نفسه يُسجَّل أثناء توجيهه
  {
    const store = []
    const deps = {
      loadGroups: async () => twoGroups,
      now: () => NOW,
      loadIntentCorrections: async () => [...store],
      recordIntentCorrection: async (_t, fromIntent, toIntent) => {
        const row = store.find((s) => s.from_intent === fromIntent && s.to_intent === toIntent)
        if (row) row.hits += 1
        else store.push({ from_intent: fromIntent, to_intent: toIntent, hits: 1 })
      },
    }
    const s1 = new DeterministicPlanner(deps)
    const tieStep = await s1.plan({ message: 'ديون وتغيب الطلاب', teacherId: TEACHER, history: [] })
    check('round3: learning — ambiguous phrase clarifies before any learning',
      tieStep.type === 'answer' && (tieStep.options ?? []).length >= 2,
      JSON.stringify(tieStep).slice(0, 200))
    const fixStep = await s1.plan({
      message: 'لا قصدي الغايبين',
      teacherId: TEACHER,
      history: [
        { role: 'user', text: 'ديون وتغيب الطلاب' },
        { role: 'assistant', text: 'الصياغة دي قريبة من أكتر من أمر' },
      ],
    })
    check('round3: learning — the correction itself routes and records a signal',
      fixStep.type === 'read' && fixStep.tool === 'absence_summary'
        && store.length === 1
        && store[0].from_intent === 'unpaid_students'
        && store[0].to_intent === 'absence_summary',
      JSON.stringify({ fixStep, store }).slice(0, 300))
    const s2 = new DeterministicPlanner(deps)
    const againStep = await s2.plan({ message: 'ديون وتغيب الطلاب', teacherId: TEACHER, history: [] })
    check('round3: learning — same phrase next session routes to the learned intent',
      againStep.type === 'read' && againStep.tool === 'absence_summary',
      JSON.stringify(againStep).slice(0, 200))
  }
}

console.log(failures === 0 ? '\nALL SIMULATION CHECKS PASSED' : `\n${failures} SIMULATION CHECK(S) FAILED`)
process.exit(failures === 0 ? 0 : 1)
