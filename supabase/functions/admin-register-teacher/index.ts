// ============================================================================
// تطبيق المدرس — Edge Function: admin-register-teacher (3A-956)
// ----------------------------------------------------------------------------
// مدخل Deno فقط: المنطق كله في core.ts (نقي وقابل للمحاكاة محلياً).
// تسجيل مدرس من لوحة الأدمن: إنشاء حساب مصادقة عبر Auth Admin API
// + ملف مدرس مولود مفعّلاً بباقته + سطر تدقيق — في تدفق واحد.
//
// verify_jwt مفعّل على مستوى المنصة: المستدعي أدمن بجلسة حقيقية،
// وعضويته في platform_admins تُثبت في core عبر عميل الإدارة.
//
// الأسرار (أسماء فقط): SUPABASE_URL + مفاتيح المنصة المحقونة
// SUPABASE_PUBLISHABLE_KEYS لعميل المستدعي وSUPABASE_SECRET_KEYS
// لعميل الإدارة (مدخل default — وبرجوع للمحفوظين القدماء حتى
// يُعطَّلا). ترحيل المفاتيح 3A-695. مفتاح الإدارة لا يغادر الدالة.
// ============================================================================

import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2'
import {
  handleAdminRegisterTeacher,
  type AdminRegisterDeps,
} from './core.ts'

function injectedKeys(envName: string): Record<string, string> {
  try {
    const raw = Deno.env.get(envName)
    if (!raw) return {}
    const parsed = JSON.parse(raw) as Record<string, unknown>
    const out: Record<string, string> = {}
    for (const [name, value] of Object.entries(parsed)) {
      if (typeof value === 'string' && value) out[name] = value
    }
    return out
  } catch {
    return {}
  }
}
const SERVICE_KEY = injectedKeys('SUPABASE_SECRET_KEYS')['default'] ??
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
const PUBLISHABLE_KEY = injectedKeys('SUPABASE_PUBLISHABLE_KEYS')['default'] ??
  Deno.env.get('SUPABASE_ANON_KEY') ?? ''

function serviceClient(): SupabaseClient {
  return createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    SERVICE_KEY,
    { auth: { persistSession: false, autoRefreshToken: false } },
  )
}

const deps: AdminRegisterDeps = {
  getCallerId: async (req) => {
    const authHeader = req.headers.get('Authorization') ?? ''
    if (!authHeader) return null
    const anon = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      PUBLISHABLE_KEY,
      {
        global: { headers: { Authorization: authHeader } },
        auth: { persistSession: false, autoRefreshToken: false },
      },
    )
    const { data, error } = await anon.auth.getUser()
    if (error || !data.user) return null
    return data.user.id
  },
  isPlatformAdmin: async (userId) => {
    const { data, error } = await serviceClient()
      .from('platform_admins')
      .select('user_id')
      .eq('user_id', userId)
      .maybeSingle()
    return !error && Boolean(data)
  },
  createAuthUser: async ({ email, password, displayName, phone }) => {
    const { data, error } = await serviceClient().auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { display_name: displayName, phone },
    })
    if (error) {
      const message = (error.message ?? '').toLowerCase()
      if (message.includes('already') || message.includes('exists')) {
        return { emailExists: true }
      }
      return null
    }
    return data.user ? { userId: data.user.id } : null
  },
  createTeacherRows: async (rows) => {
    const svc = serviceClient()
    // مرآة عقد التسجيل الذاتي (0057) لكن مولود مفعّلاً: الأدمن هو
    // المفعِّل هنا، فلا بوابة تسجيل ولا انتظار اعتماد.
    const teacher = await svc.from('teachers').insert({
      id: rows.teacherId,
      owner_user_id: rows.teacherId,
      display_name: rows.displayName,
      phone: rows.phone,
      account_activated: true,
    })
    if (teacher.error) return false
    const settings = await svc
      .from('teacher_settings')
      .upsert(
        { teacher_id: rows.teacherId },
        { onConflict: 'teacher_id', ignoreDuplicates: true },
      )
    if (settings.error) return false
    const subscription = await svc.from('subscriptions').upsert(
      {
        teacher_id: rows.teacherId,
        plan_slug: rows.planSlug,
        status: rows.trialEndsAt ? 'trial' : 'active',
        trial_ends_at: rows.trialEndsAt,
      },
      { onConflict: 'teacher_id' },
    )
    if (subscription.error) return false
    const audit = await svc.from('platform_audit_log').insert({
      admin_user_id: rows.adminUserId,
      action: 'account_activated',
      target_teacher_id: rows.teacherId,
      details: {
        plan_slug: rows.planSlug,
        trial_ends_at: rows.trialEndsAt,
        registered_by_admin: true,
        activation_flow: 'admin_registered',
      },
    })
    return !audit.error
  },
  deleteAuthUser: async (userId) => {
    try {
      await serviceClient().auth.admin.deleteUser(userId)
    } catch {
      // تعويض بأفضل جهد: فشله لا يخفي فشل الخطوة الأصلية عن الأدمن
    }
  },
}

Deno.serve((req: Request) => handleAdminRegisterTeacher(req, deps))
