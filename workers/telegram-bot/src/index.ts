/**
 * مستر بوت على Cloudflare Workers — v1 (قراءة فقط).
 *
 * الفكرة: تليجرام بيبعت الـupdate على webhook، والـWorker:
 *   ١) يتحقق من هيدر X-Telegram-Bot-Api-Secret-Token — أي طلب من غيره 401.
 *   ٢) يتحقق من هوية المدرس بمشاركة جهة الاتصال (contact share) ويطابق
 *      الرقم مع جدول teachers في داتابيز البرودكشن.
 *   ٣) يجاوب على الأسئلة بمحرك البوت الموجود في الريبو نفسه
 *      (bots/mister/bot.ts — MisterBot.reply) على بيانات المدرس الحقيقية.
 *
 * صفر كتابة: كل النداءات على سوبابيز GET فقط. مفيش أي endpoint تاني
 * غير مسار الـwebhook — أي مسار آخر 404.
 */
import { MisterBot } from '../../../bots/mister/bot.ts'
import type {
  MisterData,
  Student,
  Group,
  Invoice,
  Attendance,
} from '../../../bots/mister/data.ts'

export interface Env {
  TG_TOKEN: string
  WEBHOOK_SECRET: string
  SUPABASE_URL: string
  SUPABASE_SERVICE_KEY: string
  SESSIONS?: KVNamespace
}

interface Session {
  attempts: number
  locked: boolean
  teacherId?: string
  teacherName?: string
  lastIntent?: string
  lastSeenAt?: number
}

const WEBHOOK_PATH = '/tg/webhook'
const ASK_CONTACT =
  'أهلاً بيك في مستر بوت. عشان أقدر أساعدك، دوس زرار «📱 مشاركة رقمي» اللي تحت وشارك رقم التليفون المسجل في مستر:'
const WRONG_CARD = 'جهة الاتصال دي مش بتاعتك. شارك رقمك إنت من زرار «📱 مشاركة رقمي»:'
const WRONG_NUMBER = 'الرقم ده مش مسجل عندنا كرقم مدرس في مستر. اتأكد من الرقم وحاول تاني:'
const LOCKED =
  'اتحاول التحقق ٣ مرات من غير ما يظبط. ابعت /start عشان تبدأ من جديد، وكلّم إدارة مستر لو محتاج مساعدة.'
const VERIFIED_HINT =
  'تمام، اتأكدت من حسابك. اسألني عن حاجة من شغلك: الحصص، الغياب، المتأخرين في الدفع، حساب طالب، أو عدد طلاب مجموعة.'

/** نص القائمة — بيتبعت لـ/start و /menu و /help بعد الربط. */
function menuText(name?: string): string {
  const who = name ? `أهلاً ${name} 👋` : 'أهلاً بيك 👋'
  return `${who}\nاختار من القائمة تحت، أو اكتب سؤالك:\n• حصص النهارده\n• مين غاب النهارده؟\n• المتأخرين في الدفع\n• ملخص اليوم\n• عدد طلاب مجموعة\n\n(/logout لفصل الحساب)`
}

// ---------------------------------------------------------------------------
// الجلسات — KV لو متاح، وإلا ذاكرة الـisolate
// ---------------------------------------------------------------------------
const memory = new Map<number, Session>()

async function loadSession(env: Env, chatId: number): Promise<Session> {
  if (env.SESSIONS) {
    const raw = await env.SESSIONS.get(`s:${chatId}`)
    if (raw) {
      try {
        return JSON.parse(raw) as Session
      } catch {
        /* جلسة تالفة = جلسة جديدة */
      }
    }
    return { attempts: 0, locked: false }
  }
  return memory.get(chatId) ?? { attempts: 0, locked: false }
}

async function saveSession(env: Env, chatId: number, s: Session): Promise<void> {
  s.lastSeenAt = Date.now()
  if (env.SESSIONS) {
    await env.SESSIONS.put(`s:${chatId}`, JSON.stringify(s), {
      expirationTtl: 60 * 60 * 24 * 7,
    })
    return
  }
  memory.set(chatId, s)
}

// ---------------------------------------------------------------------------
// سوبابيز — قراءة فقط (GET)
// ---------------------------------------------------------------------------
async function getRows<T>(env: Env, path: string): Promise<T[]> {
  const res = await fetch(`${env.SUPABASE_URL}/rest/v1/${path}`, {
    method: 'GET',
    headers: {
      apikey: env.SUPABASE_SERVICE_KEY,
      authorization: `Bearer ${env.SUPABASE_SERVICE_KEY}`,
      accept: 'application/json',
    },
  })
  if (!res.ok) throw new Error(`supabase ${path.split('?')[0]} → ${res.status}`)
  return (await res.json()) as T[]
}

/** تطبيع الرقم المصري: أرقام فقط، وإزالة 20 الدولية و+ */
export function canonicalPhone(raw: string): string {
  let d = (raw ?? '').replace(/[^0-9]/g, '')
  if (d.startsWith('0020')) d = d.slice(4)
  if (d.startsWith('20')) d = d.slice(2)
  if (d.length === 10 && d.startsWith('1')) d = `0${d}`
  return d
}

interface TeacherRow {
  id: string
  display_name: string | null
  phone: string | null
}

async function findTeacherByPhone(env: Env, phone: string): Promise<TeacherRow | null> {
  const rows = await getRows<TeacherRow>(
    env,
    'teachers?select=id,display_name,phone&deleted_at=is.null',
  )
  const wanted = canonicalPhone(phone)
  for (const r of rows) {
    if (r.phone && canonicalPhone(r.phone) === wanted) return r
  }
  return null
}

interface RawStudent { id: string; name: string; phone: string | null }
interface RawEnrollment { student_id: string; group_id: string }
interface RawGroup {
  id: string
  name: string
  capacity: number | null
  days: number[] | null
  start_time: string | null
  billing_type: string | null
  price: number | null
}
interface RawInvoice {
  student_id: string
  period_month: string
  total: number | string | null
  paid: number | string | null
}
interface RawAttendance { student_id: string; session_id: string; status: string }
interface RawSession { id: string; session_date: string }

/** بيانات مدرس واحد بالشكل اللي المحرك بيفهمه — بلا أي اعتماد على node */
class TeacherData implements MisterData {
  constructor(
    private s: Student[],
    private g: Group[],
    private i: Invoice[],
    private a: Attendance[],
  ) {}
  students(): Student[] { return this.s }
  groups(): Group[] { return this.g }
  invoices(): Invoice[] { return this.i }
  attendance(): Attendance[] { return this.a }
  grades() { return [] }
  homework() { return [] }
  submissions() { return [] }
}

/** يبني بيانات المدرس بالشكل اللي المحرك بيفهمه */
async function loadTeacherData(env: Env, teacherId: string): Promise<TeacherData> {
  const t = encodeURIComponent(teacherId)
  const [students, enrollments, groups, invoices, attendance, sessions] = await Promise.all([
    getRows<RawStudent>(env, `students?select=id,name,phone&teacher_id=eq.${t}`),
    getRows<RawEnrollment>(env, `enrollments?select=student_id,group_id&teacher_id=eq.${t}`),
    getRows<RawGroup>(
      env,
      `groups?select=id,name,capacity,days,start_time,billing_type,price&teacher_id=eq.${t}&archived_at=is.null`,
    ),
    getRows<RawInvoice>(
      env,
      `invoice_balances?select=student_id,period_month,total,paid&teacher_id=eq.${t}&voided_at=is.null`,
    ),
    getRows<RawAttendance>(
      env,
      `attendance?select=student_id,session_id,status&teacher_id=eq.${t}`,
    ),
    getRows<RawSession>(env, `sessions?select=id,session_date&teacher_id=eq.${t}`),
  ])

  const groupOf = new Map<string, string>()
  for (const e of enrollments) {
    if (!groupOf.has(e.student_id)) groupOf.set(e.student_id, e.group_id)
  }
  const dateOf = new Map<string, string>()
  for (const s of sessions) dateOf.set(s.id, s.session_date)

  const statusMap: Record<string, 'present' | 'absent' | 'late'> = {
    p: 'present',
    a: 'absent',
    l: 'late',
  }

  const studentsOut: Student[] = students.map((s) => ({
    id: s.id,
    name: s.name,
    phone: s.phone ?? '',
    groupId: groupOf.get(s.id) ?? '',
  }))

  const groupsOut: Group[] = groups.map((g) => ({
    id: g.id,
    name: g.name,
    capacity: g.capacity ?? 0,
    day: g.days && g.days.length ? g.days[0] : 0,
    time: (g.start_time ?? '00:00').slice(0, 5),
    billing: g.billing_type === 'per_session_attended' ? 'per_session' : 'monthly',
    price: Number(g.price ?? 0),
  }))

  const invoicesOut: Invoice[] = invoices.map((i) => ({
    studentId: i.student_id,
    month: String(i.period_month).slice(0, 7),
    amount: Number(i.total ?? 0),
    paid: Number(i.paid ?? 0),
    due: String(i.period_month).slice(0, 10),
  }))

  const attendanceOut: Attendance[] = attendance
    .filter((a) => statusMap[a.status] !== undefined && dateOf.has(a.session_id))
    .map((a) => ({
      studentId: a.student_id,
      date: dateOf.get(a.session_id)!,
      status: statusMap[a.status],
    }))

  return new TeacherData(studentsOut, groupsOut, invoicesOut, attendanceOut)
}

// ---------------------------------------------------------------------------
// تليجرام
// ---------------------------------------------------------------------------
/**
 * نوع الكيبورد المرافق للرسالة:
 *   contact — زرار مشاركة الرقم (للمستخدم اللي لسه مش مربوط)
 *   menu    — قائمة الأوامر السريعة (للمستخدم المربوط)
 *   none    — بدون كيبورد (رسائل النظام/التحقق)
 */
type Markup = 'contact' | 'menu' | 'none'

/** أزرار القائمة — كل زرار بيبعت نصه كرسالة، والمحرك بيفهمه زي أي سؤال. */
const MENU_ROWS = [
  [{ text: '📅 حصص النهارده' }, { text: '🙋 مين غاب النهارده؟' }],
  [{ text: '💸 المتأخرين في الدفع' }, { text: '📊 ملخص اليوم' }],
  [{ text: '👥 عدد طلاب مجموعة' }],
]

async function sendMessage(env: Env, chatId: number, text: string, markup: Markup = 'menu') {
  const body: Record<string, unknown> = {
    chat_id: chatId,
    text,
    disable_web_page_preview: true,
  }
  if (markup === 'contact') {
    body.reply_markup = {
      keyboard: [[{ text: '📱 مشاركة رقمي', request_contact: true }]],
      resize_keyboard: true,
      one_time_keyboard: true,
    }
  } else if (markup === 'menu') {
    body.reply_markup = { keyboard: MENU_ROWS, resize_keyboard: true }
  } else {
    body.reply_markup = { remove_keyboard: true }
  }
  const res = await fetch(`https://api.telegram.org/bot${env.TG_TOKEN}/sendMessage`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body),
  })
  if (!res.ok) {
    const detail = await res.text()
    throw new Error(`telegram sendMessage ${res.status}: ${detail.slice(0, 200)}`)
  }
}

interface TgContact {
  phone_number: string
  user_id?: number
}
interface TgMessage {
  message_id: number
  text?: string
  contact?: TgContact
  chat: { id: number; type: string }
  from?: { id: number; is_bot?: boolean }
}
interface TgUpdate { update_id: number; message?: TgMessage }

function todayCairo(): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date())
}

async function handleUpdate(env: Env, update: TgUpdate): Promise<void> {
  const msg = update.message
  if (!msg) return
  const chatId = msg.chat.id
  if (msg.chat.type !== 'private') return
  if (msg.from?.is_bot) return

  const session = await loadSession(env, chatId)
  const text = (msg.text ?? '').trim()

  // /start — مربوط؟ يفتح القائمة. مش مربوط؟ يطلب الرقم.
  // الربط مايتمسحش هنا: مسحه بقى بـ/logout بس (كان بيمسحه فيخلي /start
  // يطلب الرقم تاني كل مرة — عيب بلاغ المالك 2026-12-13).
  if (text === '/start' || text.startsWith('/start@')) {
    if (session.teacherId) {
      await sendMessage(env, chatId, menuText(session.teacherName))
      return
    }
    session.attempts = 0
    session.locked = false
    await saveSession(env, chatId, session)
    await sendMessage(env, chatId, ASK_CONTACT, 'contact')
    return
  }

  // /menu و /help — نفس القائمة (مسجلين في BotFather، وكانوا بيروحوا
  // لمحرك الأسئلة ويردوا رد غلط).
  if (text === '/menu' || text.startsWith('/menu@') || text === '/help' || text.startsWith('/help@')) {
    if (!session.teacherId) {
      await sendMessage(env, chatId, ASK_CONTACT, 'contact')
      return
    }
    await sendMessage(env, chatId, menuText(session.teacherName))
    return
  }

  // /logout — الطريقة الوحيدة لفصل الربط من ناحية المستخدم.
  if (text === '/logout' || text.startsWith('/logout@')) {
    session.teacherId = undefined
    session.teacherName = undefined
    session.lastIntent = undefined
    session.attempts = 0
    session.locked = false
    await saveSession(env, chatId, session)
    await sendMessage(env, chatId, 'تم فصل حسابك. ابعت /start عشان تربط من جديد.', 'none')
    return
  }

  // مشاركة جهة الاتصال = الطريقة الوحيدة للتحقق
  if (msg.contact) {
    if (session.locked) {
      await sendMessage(env, chatId, LOCKED, 'none')
      return
    }
    const cardUserId = msg.contact.user_id
    if (cardUserId !== undefined && msg.from && cardUserId !== msg.from.id) {
      await sendMessage(env, chatId, WRONG_CARD, 'contact')
      return
    }
    const teacher = await findTeacherByPhone(env, msg.contact.phone_number)
    if (!teacher) {
      session.attempts = (session.attempts ?? 0) + 1
      if (session.attempts >= 3) session.locked = true
      await saveSession(env, chatId, session)
      await sendMessage(env, chatId, session.locked ? LOCKED : WRONG_NUMBER, session.locked ? 'none' : 'contact')
      return
    }
    session.teacherId = teacher.id
    session.teacherName = teacher.display_name ?? ''
    session.attempts = 0
    session.locked = false
    await saveSession(env, chatId, session)
    await sendMessage(env, chatId, `${VERIFIED_HINT}\n\nأهلاً ${session.teacherName || ''}`.trim())
    return
  }

  if (!session.teacherId) {
    // رقم مكتوب كتابةً مش إثبات — لازم مشاركة جهة الاتصال
    await sendMessage(env, chatId, ASK_CONTACT, 'contact')
    return
  }

  if (!text) {
    await sendMessage(env, chatId, VERIFIED_HINT)
    return
  }

  const data = await loadTeacherData(env, session.teacherId)
  const bot = new MisterBot({ data, today: todayCairo() })
  const reply = bot.reply(text, { lastIntent: session.lastIntent })
  session.lastIntent = reply.intent
  await saveSession(env, chatId, session)

  if (reply.intent === 'clarify' && reply.clarify?.length) {
    const options = reply.clarify.map((c) => `• ${c.label} — مثال: ${c.example}`).join('\n')
    await sendMessage(env, chatId, `${reply.text}\n\n${options}`)
    return
  }
  await sendMessage(env, chatId, reply.text)
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url)
    // مسار واحد بس — أي حاجة تانية 404
    if (url.pathname !== WEBHOOK_PATH) return new Response('not found', { status: 404 })
    if (request.method !== 'POST') return new Response('method not allowed', { status: 405 })

    const secret = request.headers.get('X-Telegram-Bot-Api-Secret-Token')
    if (!env.WEBHOOK_SECRET || secret !== env.WEBHOOK_SECRET) {
      return new Response('unauthorized', { status: 401 })
    }

    let update: TgUpdate
    try {
      update = (await request.json()) as TgUpdate
    } catch {
      return new Response('bad request', { status: 400 })
    }

    try {
      await handleUpdate(env, update)
    } catch (e) {
      // تليجرام بيعيد المحاولة لو الرد مش 200 — نسجّل ونرد 200 عشان مايتكررش
      console.error('update failed', e instanceof Error ? e.message : String(e))
    }
    return new Response('ok')
  },
}
