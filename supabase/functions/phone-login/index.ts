// ===========================================================================
// phone-login — دخول برقم الموبايل + كلمة المرور، بدون SMS.
//
// ليه دالة Edge وليس RPC؟ لأن التحقق من كلمة المرور لازم يحصل داخل
// Supabase Auth (signInWithPassword) — فالباسورد ما بيتخزنش ولا بيتـlogّش
// ولا بيعدّي على قاعدة البيانات. الدالة بتعمل حاجتين بس:
//   1) تجيب إيميل الحساب من الرقم (RPC مسحوب من anon، service_role فقط).
//   2) تنادي signInWithPassword وت رجّع الجلسة.
//
// أمان:
// • رسالة فشل واحدة عامة (invalid_credentials) لكل الحالات: رقم مش مسجّل،
//   باسورد غلط، رقم غير صالح. مفيش أي تمييز يكشف وجود الحساب.
// • حد محاولات: 5 فاشلة / 15 دقيقة لكل رقم (phone_login_rate_ok).
// • مفيش log لأي باسورد أو إيميل.
// ===========================================================================

import { createClient } from 'npm:@supabase/supabase-js@2'

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? ''
const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY') ?? ''

// قرار المالك 2026-12-12: ٥ محاولات فاشلة في نافذة ١٠ دقايق، على الرقم
// لا على الـIP، ومفيش قفل دائم — التبريد بيخلص لوحده والعدّاد بيصفّر بالنجاح.
const WINDOW_MINUTES = 10
const MAX_ATTEMPTS = 5

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

function reply(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  })
}

// خطأ واحد لكل فشل — لا يكشف إن الرقم مسجّل ولا إن الباسورد غلط.
const GENERIC = { error: 'invalid_credentials' }

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS })
  if (req.method !== 'POST') return reply(GENERIC, 405)

  let phone = ''
  let password = ''
  try {
    const body = await req.json()
    phone = typeof body?.phone === 'string' ? body.phone : ''
    password = typeof body?.password === 'string' ? body.password : ''
  } catch {
    return reply(GENERIC, 400)
  }

  if (!phone || password.length < 8) return reply(GENERIC, 400)

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  })

  // تطبيع الرقم مرة واحدة — التخزين والعدّاد على نفس الصيغة دايماً
  const { data: norm, error: normErr } = await admin.rpc('phone_login_norm', { p_phone: phone })
  if (normErr || !norm) return reply(GENERIC, 400)
  const normPhone = norm as string

  // حد المحاولات قبل أي محاولة تحقق: ٥ محاولات فاشلة في نافذة ١٠ دقايق
  const { data: rateOk, error: rateErr } = await admin.rpc('phone_login_rate_ok', {
    p_phone: normPhone,
    p_window_minutes: WINDOW_MINUTES,
    p_max_attempts: MAX_ATTEMPTS,
  })
  if (rateErr) return reply(GENERIC, 500)
  if (rateOk === false) {
    const { data: retry } = await admin.rpc('phone_login_retry_after', {
      p_phone: normPhone,
      p_window_minutes: WINDOW_MINUTES,
      p_max_attempts: MAX_ATTEMPTS,
    })
    const secs = typeof retry === 'number' && retry > 0 ? retry : WINDOW_MINUTES * 60
    return reply({ error: 'too_many_attempts', retry_after_seconds: secs }, 429)
  }

  const { data: email, error: lookupErr } = await admin.rpc('phone_login_email', { p_phone: normPhone })
  if (lookupErr) return reply(GENERIC, 500)

  if (!email) {
    // نسجّل المحاولة الفاشلة عشان العدّاد يشتغل على الأرقام غير المسجّلة كمان
    await admin.from('phone_login_attempts').insert({ phone: normPhone, succeeded: false })
    return reply(GENERIC, 401)
  }

  const client = createClient(SUPABASE_URL, ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  })
  const { data: signIn, error: signInErr } = await client.auth.signInWithPassword({
    email: email as string,
    password,
  })

  if (signInErr || !signIn?.session) {
    await admin.from('phone_login_attempts').insert({ phone: normPhone, succeeded: false })
    return reply(GENERIC, 401)
  }

  // نجاح: العدّاد بيصفّر — مفيش فشل قديم يتحسب على المستخدم بعد دخول صح
  await admin.from('phone_login_attempts').delete().eq('phone', normPhone)

  return reply({
    access_token: signIn.session.access_token,
    refresh_token: signIn.session.refresh_token,
    expires_at: signIn.session.expires_at,
    user_id: signIn.user?.id ?? null,
  })
})
