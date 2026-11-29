// ============================================================================
// تطبيق المدرس — Edge Function: admin-register-teacher (3A-956)
// ----------------------------------------------------------------------------
// المنطق النقي القابل للحقن: تسجيل مدرس جديد من لوحة أدمن المنصة —
// الأدمن ينشئ حساب المصادقة ويفعّله بباقته في تدفق واحد (الحساب
// مولود مفعّلاً لأن الأدمن هو المفعِّل، قرار مالك 2026-11-29).
//
// الحارس مزدوج كما في كل سطح أدمن: المنصة تتحقق من JWT المستدعي
// (verify_jwt)، ثم هنا: هوية المستدعي من جلسته نفسها + عضويته في
// platform_admins بعميل الإدارة — لا ثقة بأي معرّف في جسم الطلب.
//
// إنشاء مستخدم مصادقة يحتاج Auth Admin API = مفتاح إدارة (service
// role) — هذا هو الموضع الوحيد المشروع له في منطقة الأدمن، ويبقى
// داخل الدالة فقط. فشل أي خطوة قاعدة بعد إنشاء المستخدم يحذف
// المستخدم (تعويض صريح) فلا حساب يتيم بلا ملف مدرس.
//
// عقد الرد: النجاح 200 ‏{ teacher_id }؛ والأخطاء بمغلف البيت
// { error: { http_code, message, code } } — code مصنّف يقرأه العميل
// (forbidden / email_exists / invalid / failed) فلا نص خام يصل
// للمستخدم أبداً.
// ============================================================================

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', ...CORS_HEADERS },
  })
}

function jsonError(status: number, code: string): Response {
  return json(status, { error: { http_code: status, message: code, code } })
}

/** باقات التفعيل المباشرة المسموحة عند التسجيل (تجربة البرو = pro + نهاية) */
const REGISTER_PLAN_SLUGS = ['free', 'pro', 'center'] as const

export interface RegisterTeacherRows {
  teacherId: string
  adminUserId: string
  displayName: string
  phone: string | null
  planSlug: string
  trialEndsAt: string | null
}

export interface AdminRegisterDeps {
  /** هوية المستدعي من ترويسة Authorization — null بلا جلسة صالحة */
  getCallerId: (req: Request) => Promise<string | null>
  /** عضوية platform_admins بعميل الإدارة */
  isPlatformAdmin: (userId: string) => Promise<boolean>
  /** إنشاء مستخدم المصادقة — emailExists عند تكرار البريد */
  createAuthUser: (input: {
    email: string
    password: string
    displayName: string
    phone: string
  }) => Promise<{ userId: string } | { emailExists: true } | null>
  /** صفوف المدرس + الإعدادات + الاشتراك + سطر التدقيق — false عند أي فشل */
  createTeacherRows: (rows: RegisterTeacherRows) => Promise<boolean>
  /** تعويض: حذف مستخدم مصادقة أُنشئ ثم فشلت خطواته */
  deleteAuthUser: (userId: string) => Promise<void>
}

interface RegisterBody {
  displayName: string
  email: string
  phone: string
  password: string
  planSlug: string
  trialEndsAt: string | null
}

/** تحقق الجسم: اسم غير فارغ، بريد بشكل معقول، كلمة مرور ≥ 8 (قاعدة التطبيق) */
function parseBody(raw: unknown): RegisterBody | null {
  if (typeof raw !== 'object' || raw === null) return null
  const row = raw as Record<string, unknown>
  const displayName = typeof row.display_name === 'string' ? row.display_name.trim() : ''
  const email = typeof row.email === 'string' ? row.email.trim().toLowerCase() : ''
  const phone = typeof row.phone === 'string' ? row.phone.trim() : ''
  const password = typeof row.password === 'string' ? row.password : ''
  const planSlug = typeof row.plan_slug === 'string' ? row.plan_slug : ''
  const trialEndsAt =
    typeof row.trial_ends_at === 'string' && row.trial_ends_at !== ''
      ? row.trial_ends_at
      : null
  if (displayName === '' || displayName.length > 120) return null
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null
  if (password.length < 8) return null
  if (!(REGISTER_PLAN_SLUGS as readonly string[]).includes(planSlug)) return null
  // نهاية التجربة لا تصح إلا مع باقة pro (تجربة برو 30 يوماً)
  if (trialEndsAt !== null && planSlug !== 'pro') return null
  if (trialEndsAt !== null && Number.isNaN(Date.parse(trialEndsAt))) return null
  return { displayName, email, phone, password, planSlug, trialEndsAt }
}

export async function handleAdminRegisterTeacher(
  req: Request,
  deps: AdminRegisterDeps,
): Promise<Response> {
  if (req.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: CORS_HEADERS })
  }
  if (req.method !== 'POST') return jsonError(405, 'invalid')

  const callerId = await deps.getCallerId(req)
  if (!callerId) return jsonError(401, 'unauthorized')
  if (!(await deps.isPlatformAdmin(callerId))) return jsonError(403, 'forbidden')

  let raw: unknown
  try {
    raw = await req.json()
  } catch {
    return jsonError(400, 'invalid')
  }
  const body = parseBody(raw)
  if (!body) return jsonError(400, 'invalid')

  const created = await deps.createAuthUser({
    email: body.email,
    password: body.password,
    displayName: body.displayName,
    phone: body.phone,
  })
  if (!created) return jsonError(500, 'failed')
  if ('emailExists' in created) return jsonError(409, 'email_exists')

  const rowsOk = await deps.createTeacherRows({
    teacherId: created.userId,
    adminUserId: callerId,
    displayName: body.displayName,
    phone: body.phone === '' ? null : body.phone,
    planSlug: body.planSlug,
    trialEndsAt: body.trialEndsAt,
  })
  if (!rowsOk) {
    await deps.deleteAuthUser(created.userId)
    return jsonError(500, 'failed')
  }

  return json(200, { teacher_id: created.userId })
}
