import { useEffect, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/useAuth'
import { useActiveTeacherId } from '../lib/activeTeacher'
import {
  TEACHER_COLS,
  TEACHER_COLS_BASE,
  claimTeacherInvites,
  ensureGeneratedHandle,
  setTeacherHandle,
  isMissingAccountActivatedColumn,
  resolveActivePermissions,
  toMemberRow,
  withAccountActivatedDefault,
} from '../features/auth/api'
import type { MemberPermissions } from '../features/auth/api'
import { clearPendingHandle, peekPendingHandle } from '../features/auth/pendingHandle'
import type { TeacherMemberRow, TeacherRow } from '../types/database'

export type TeacherResolution =
  | { status: 'loading' }
  | { status: 'signed-out' }
  /** مسجل دخول لكن لا يوجد صف teachers مرتبط ولا عضوية فعّالة — يحتاج Onboarding */
  | { status: 'no-teacher' }
  | {
      status: 'ready'
      teacherId: string
      teacher: TeacherRow | null
      /** owner = مالك السنتر النشط، assistant = عضو فريق بصلاحيات */
      role: 'owner' | 'assistant'
      /** صلاحيات الجلسة النشطة (المالك: الكل؛ المساعد: مفاتيح عضويته) */
      permissions: MemberPermissions
      /** السنتر الأساسي للمستخدم (id = uid إن وُجد، وإلا أقدم سنتر يملكه) */
      ownTeacher: TeacherRow | null
      /** كل السناتر التي يملكها المستخدم (0016) مرتبة بالأقدم — للمبدّل */
      ownTeachers: TeacherRow[]
      /** عضوياته الفعّالة عند مدرسين آخرين */
      memberships: TeacherMemberRow[]
    }

const MEMBER_COLS =
  'id, teacher_id, user_id, invited_email, role, permissions, status, created_at, updated_at'

/**
 * مستخدمون جرت محاولة ادعاء دعواتهم في جلسة التطبيق هذه — الادعاء يُستدعى
 * مرة واحدة لكل مستخدم (الدالة نفسها آمنة التكرار، فهذا مجرد توفير
 * لطلب شبكة عند كل إعادة حلّ للهوية).
 */
const claimAttemptedFor = new Set<string>()

/** سناتر جُرّب توليد اسم مستخدم لها في هذه الجلسة (MR-D121) */
const handleBackfillAttempted = new Set<string>()

/**
 * يحلّ «السنتر النشط» من جلسة Supabase:
 * 0) ادعاء أي دعوات بريد معلّقة ببريد المستخدم (مرة واحدة لكل جلسة)
 *    حتى تُقرأ العضويات بعد تفعيلها مباشرة.
 * 1) كل صفوف teachers التي يملكها المستخدم (owner_user_id = uid، ‏0016) —
 *    قد تكون سنتراً واحداً (الحالة التاريخية) أو عدة سناتر.
 * 2) عضويات teacher_members الفعّالة (مساعد عند مدرسين آخرين).
 *
 * اختيار النشط: معرّف محفوظ في lib/activeTeacher إن كان ما زال صالحاً
 * (سنتر يملكه أو عضوية فعّالة)، وإلا سقوط آمن: أول عضوية فعّالة
 * (سيناريو 46 — المساعد يفتح على سنتر المالك افتراضياً)، ثم السنتر
 * الأساسي (id = uid) ثم أقدم سنتر مملوك. مستخدم السنتر الواحد
 * يرى سلوك ما قبل 0016 حرفياً.
 * الهوكس كلها تعتمد على teacherId الناتج هنا — لا بيانات بلا جلسة.
 *
 * ملحوظة RLS: عند العمل كمساعد لا يُقرأ صف ملف المدرس المضيف
 * (teacher = null) بينما يبقى teacherId صالحاً لاستعلامات البيانات
 * بفضل سياسات المساعد — كما كان قبل 0016.
 */
/**
 * نافذة سماح الحساب الجديد (تدقيق أول استخدام — M1/H1): إنشاء ملف
 * المدرس عند التسجيل يحدث في معالج نموذج التسجيل بالتوازي مع أول حلّ
 * هوية (الذي يبدأ فور تغيّر الجلسة)، فقد يقرأ الحلّ «لا ملف بعد» قبل
 * اكتمال الإنشاء بلحظات. لحساب عُمره أقل من النافذة لا نعتبر القراءة
 * الفارغة نهائية: نعيد الاستطلاع دورياً ونبقي الحالة «تحميل» حتى يظهر
 * الملف أو تنقضي النافذة — فلا يرى المسجّل الجديد شاشة إعداد زائدة،
 * ولا تتأثر الحسابات القديمة إطلاقاً (النافذة منقضية لها دائماً).
 */
const NEW_ACCOUNT_GRACE_MS = 45_000
const GRACE_POLL_MS = 10_000

export interface ActiveTeacherChoice<T, M> {
  teacherId: string
  /** ملف المدرس المضيف لا يُقرأ عند العمل كمساعد (RLS) — null حينها */
  teacher: T | null
  role: 'owner' | 'assistant'
  /** العضوية الفعّالة عند الدور مساعد، وإلا null */
  member: M | null
}

/**
 * اختيار «السنتر النشط» — قاعدة خالصة بلا اعتماديات (تُختبر وحدها):
 * 1) اختيار محفوظ صراحة (مبدّل مساحات العمل) ما زال صالحاً — سنتر
 *    مملوك أو عضوية فعّالة — يفوز دائماً.
 * 2) وإلا: السنتر المملوك (id = uid) ثم أقدم سنتر مملوك — **المالك
 *    يفتح على مساحته هو** حتى لو عنده عضوية فعّالة عند مدرّس آخر،
 *    لأن فتحه على مساحة مساعد كان بيخفيله صفحات المالك («للمالك فقط»
 *    وصفحة «إعدادات متقدمة» فاضية) — QA-3.
 * 3) السنتر المملوك الفاضي (صفر طلاب) لا يُعدّ «سنتراً» للمستخدم: كل
 *    تسجيل بينشئ صف teachers تلقائياً، فالمساعد المدعوّ عنده صف فاضي
 *    بلا بيانات — وده كان بيسقطه على سنتر فاضي وبيضيّع عليه سنتر اللي
 *    دعاه (مفيش مبدّل مساحات في باقة غير سنتر). فلو عنده عضوية فعّالة
 *    وسنتره المملوك فاضي ⇒ يفتح على أول عضوية (سنتر اللي دعاه).
 *    ولو فحص «في طلاب؟» نفسه فشل، بنفترض السنتر مستخدم (فشل مغلق على
 *    السلوك القديم — مش بنسقط مالك سنتر على مساحة مساعد بالغلط).
 * 4) وإلا: أول عضوية فعّالة (مساحة عمل المالك) — المساعد الخالص
 *    (بلا أي سنتر مملوك) يفتح على سنتر اللي دعاه.
 * 5) وإلا: null — لا سنتر ولا عضوية (شاشة إعداد الحساب).
 * الاختيار المحفوظ من مبدّل المساحات يفوز على الحالتين، فالمالك يقدر
 * يبدّل لعضيته والمساعد يقدر يبدّل لسنتره، والقرار بيفضل محفوظ.
 * (سابقاً كانت العضوية تفوز قبل السنتر المملوك — سيناريو 46 — لكن ده
 * كان بيسقط مالك السنتر على مساحة مساعد افتراضياً.)
 */
export function pickActiveTeacher<T extends { id: string }, M extends { teacher_id: string }>(
  uid: string,
  ownTeachers: T[],
  memberships: M[],
  activeTeacherId: string | null,
  /** السنتر المملوك فيه بيانات فعلية؟ (طلاب) — يُفحص في الهوك، افتراضي true */
  ownCentreInUse = true,
): ActiveTeacherChoice<T, M> | null {
  if (activeTeacherId) {
    const ownActive = ownTeachers.find((t) => t.id === activeTeacherId)
    if (ownActive) {
      return { teacherId: ownActive.id, teacher: ownActive, role: 'owner', member: null }
    }
    const active = memberships.find((m) => m.teacher_id === activeTeacherId)
    if (active) {
      return { teacherId: active.teacher_id, teacher: null, role: 'assistant', member: active }
    }
    // اختيار محفوظ لم يعد صالحاً (سنتر حُذف/عضوية انتهت): سقوط آمن للأسفل
  }

  // لا اختيار محفوظ: السنتر المملوك أولاً (المالك يفتح على مساحته هو) —
  // إلا لو السنتر فاضي تماماً والمستخدم عضو مدعوّ فعّال: ده حساب مساعد
  // اتسجّل وعمره ما استخدم سنتره، فيفتح على سنتر اللي دعاه.
  const ownTeacher = ownTeachers.find((t) => t.id === uid) ?? ownTeachers[0] ?? null
  const firstMembership = memberships[0]
  if (ownTeacher && (ownCentreInUse || !firstMembership)) {
    return { teacherId: ownTeacher.id, teacher: ownTeacher, role: 'owner', member: null }
  }

  // مساعد مدعوّ (بلا سنتر مملوك، أو بسنتر فاضي): أول عضوية فعّالة
  if (firstMembership) {
    return {
      teacherId: firstMembership.teacher_id,
      teacher: null,
      role: 'assistant',
      member: firstMembership,
    }
  }

  return null
}

export function useCurrentTeacher(): TeacherResolution {
  const { user, loading: authLoading, configured } = useAuth()
  const activeTeacherId = useActiveTeacherId()

  const createdAtMs = user?.created_at ? new Date(user.created_at).getTime() : NaN
  // oxlint-disable-next-line react/purity
  const nowMs = Date.now()
  const graceEndsAt = Number.isFinite(createdAtMs) ? createdAtMs + NEW_ACCOUNT_GRACE_MS : 0
  // انقضاء النافذة يحدث بمؤقّت صريح لا بقياس الوقت عند العرض: نتيجة
  // الاستطلاع الفارغة لا تتغير قيمتها (null دائماً) فلا تُعيد React
  // Query عرض المكوّن مع كل استطلاع، وبدا الحساب بلا ملف فعلاً عالقاً
  // على «تحميل» للأبد في أول نسخة من النافذة. المؤقّت يفرض إعادة عرض
  // عند الحدّ بالضبط، فيسقط الحساب الجديد بلا ملف إلى شاشة الإعداد.
  const [expiredDeadline, setExpiredDeadline] = useState(0)
  useEffect(() => {
    if (!graceEndsAt) return
    const remaining = graceEndsAt - Date.now()
    if (remaining <= 0) return
    const t = setTimeout(() => setExpiredDeadline(graceEndsAt), remaining)
    return () => clearTimeout(t)
  }, [graceEndsAt])
  const inGrace =
    graceEndsAt > 0 && nowMs < graceEndsAt && expiredDeadline !== graceEndsAt

  const query = useQuery({
    queryKey: ['current-teacher', user?.id ?? null, activeTeacherId],
    enabled: Boolean(supabase && user),
    // داخل نافذة السماح: إعادة استطلاع ما دامت النتيجة فارغة، حتى
    // يلحق الحلّ بإنشاء الملف الجارٍ في الخلفية (أو تنقضي النافذة).
    refetchInterval: (q) => (q.state.data === null && inGrace ? GRACE_POLL_MS : false),
    queryFn: async (): Promise<{
      teacherId: string
      teacher: TeacherRow | null
      role: 'owner' | 'assistant'
      permissions: MemberPermissions
      ownTeacher: TeacherRow | null
      ownTeachers: TeacherRow[]
      memberships: TeacherMemberRow[]
    } | null> => {
      const db = supabase!
      const uid = user!.id

      // (D132 — أداء) قراءات الإقلاع الثلاث كانت متسلسلة: ادعاء الدعوات ←
      // ملفات المدرس ← العضويات، أي ثلاث جولات شبكة قبل أي داتا صفحة، وكل
      // جولة تُضاف كاملة لزمن فتح الشاشة. الآن تنطلق الثلاثة معاً. الادعاء
      // وحده يعتمد عليه شيء: دعوة تصبح عضوية فوراً، فلو ادّعى دعوة فعلية
      // (claimed > 0) نعيد قراءة العضويات مرة واحدة — مسار نادر لا يكلّف
      // شيئاً في الفتح العادي. فشل الادعاء لا يكسر الحلّ (نكمل بالحالة).
      const shouldClaim = !claimAttemptedFor.has(uid)
      if (shouldClaim) claimAttemptedFor.add(uid)
      const claimPromise = shouldClaim
        ? claimTeacherInvites().catch((err) => {
            claimAttemptedFor.delete(uid)
            console.warn('[identity] invite claim failed, will retry on next resolution', err)
            return null
          })
        : Promise.resolve(null)

      const ownPromise = (async () => {
        const first = await db
          .from('teachers')
          .select(TEACHER_COLS)
          .eq('owner_user_id', uid)
          .order('created_at', { ascending: true })
        if (!first.error) return first.data ?? []
        if (!isMissingAccountActivatedColumn(first.error)) throw first.error
        // 0055 غير مطبقة بعد — نرجع لقائمة الأعمدة القديمة مع
        // الافتراضي true (نفس افتراضي المهاجرة).
        const retry = await db
          .from('teachers')
          .select(TEACHER_COLS_BASE)
          .eq('owner_user_id', uid)
          .order('created_at', { ascending: true })
        if (retry.error) throw retry.error
        return (retry.data ?? []).map(withAccountActivatedDefault)
      })()

      const membersQuery = () =>
        db
          .from('teacher_members')
          .select(MEMBER_COLS)
          .eq('user_id', uid)
          .eq('status', 'active')
          .order('created_at', { ascending: true })

      const [claimRes, ownRows, membersFirst] = await Promise.all([
        claimPromise,
        ownPromise,
        membersQuery(),
      ])
      if (membersFirst.error) throw membersFirst.error
      let memberRows = membersFirst.data
      if (claimRes && claimRes.claimed > 0) {
        // الدعوة صارت عضوية الآن، والقراءة المتوازية سبقتها — نعيدها مرة.
        const again = await membersQuery()
        if (again.error) throw again.error
        memberRows = again.data
      }
      let ownTeachers = ownRows
      // السنتر الأساسي: الصف التاريخي id = uid إن وُجد، وإلا الأقدم
      const ownTeacher = ownTeachers.find((t) => t.id === uid) ?? ownTeachers[0] ?? null
      const memberships = (memberRows ?? []).map(toMemberRow)

      // اختيار السنتر النشط — القاعدة الخالصة (pickActiveTeacher):
      // اختيار محفوظ صالح أولاً، وإلا أول عضوية فعّالة (سيناريو 46)،
      // وإلا السنتر المملوك. لا سنتر ولا عضوية = null (شاشة الإعداد).
      // هل سنتره المملوك فيه بيانات فعلية؟ كل تسجيل بينشئ صف teachers
      // فاضي، فالمساعد المدعوّ عنده سنتر فاضي — وده اللي بيسقطه على سنتر
      // فاضي بدل سنتر اللي دعاه. استعلام واحد خفيف (head count) وبيتعمل
      // بس لما يبقى عنده سنتر وعضوية معاً.
      let ownCentreInUse = true
      if (ownTeacher && memberships.length > 0) {
        const probe = await db
          .from('students')
          .select('id', { count: 'exact', head: true })
          .eq('teacher_id', ownTeacher.id)
        ownCentreInUse = probe.error ? true : (probe.count ?? 0) > 0
      }
      const choice = pickActiveTeacher(
        uid,
        ownTeachers,
        memberships,
        activeTeacherId,
        ownCentreInUse,
      )
      if (!choice) return null
      // اسم المستخدم (MR-D121): سنتر مفعّل بلا اسم — سُجّل قبل الإصلاح،
      // أو حجبت بوابة التفعيل (0091) الادعاء لحظة التسجيل — يُولَّد له
      // اسم تلقائياً عند أول فتح. محاولة واحدة لكل سنتر في الجلسة،
      // وفشلها لا يكسر حلّ الهوية إطلاقاً.
      let activeTeacher = choice.teacher
      if (activeTeacher && !activeTeacher.handle && activeTeacher.account_activated) {
        const target = activeTeacher
        if (!handleBackfillAttempted.has(target.id)) {
          handleBackfillAttempted.add(target.id)
          // D121: اسم المستخدم الذي اختاره المدرس في التسجيل يُحفظ معلّقاً
          // لأن بوابة التفعيل (0091) منعته لحظتها — نطبّقه الآن قبل أي
          // اسم مولَّد، فلا يضيع اختياره.
          const pending = peekPendingHandle(target.id)
          try {
            if (pending) {
              const claimed = await setTeacherHandle(target.id, pending)
              clearPendingHandle(target.id)
              const withPending = { ...target, handle: claimed }
              activeTeacher = withPending
              ownTeachers = ownTeachers.map((t) => (t.id === withPending.id ? withPending : t))
            } else {
              const withHandle = await ensureGeneratedHandle(target, target.display_name)
              if (withHandle.handle) {
                activeTeacher = withHandle
                ownTeachers = ownTeachers.map((t) => (t.id === withHandle.id ? withHandle : t))
              }
            }
          } catch (err) {
            // فشل التوليد لا يكسر حلّ الهوية، لكنه لا يُبتلع صامتاً:
            // يُسجَّل هنا، والإعدادات تعرض سطراً واضحاً للمستخدم بدل
            // «مفيش حاجة حصلت» (قرار سند: لا فشل صامت)
            console.warn('[identity] handle auto-generation failed', err)
          }
        }
      }
      return {
        teacherId: choice.teacherId,
        teacher: activeTeacher,
        role: choice.role,
        permissions: resolveActivePermissions(choice.role, choice.member),
        ownTeacher: ownTeacher && activeTeacher && ownTeacher.id === activeTeacher.id ? activeTeacher : ownTeacher,
        ownTeachers,
        memberships,
      }
    },
  })

  if (authLoading) return { status: 'loading' }
  if (!configured || !user) return { status: 'signed-out' }
  if (query.isPending) return { status: 'loading' }
  if (query.isError) return { status: 'no-teacher' }
  if (!query.data) {
    // قراءة فارغة داخل نافذة سماح حساب جديد = غالباً سباق إنشاء ملف
    // لم يكتمل بعد — «تحميل» مؤقتاً (الاستطلاع أعلاه يعيد المحاولة)،
    // وخارج النافذة هي «لا مدرس» الحقيقية (شاشة الإعداد شبكة الأمان).
    return inGrace ? { status: 'loading' } : { status: 'no-teacher' }
  }
  return { status: 'ready', ...query.data }
}
