// ============================================================================
// تطبيق المدرس — Edge Function: assistant-chat (Phase 2 T6 — خطة ب)
// ----------------------------------------------------------------------------
// المساعد المنفّذ بلا إطار (قرار المدير ق1، 2026-11-25 ~01:07 EET):
// كود صريح على بنية التطبيق الحالية، بنمط دوال الواتساب (0045):
// منطق نقي هنا (اعتماديات محقونة) حتى تحاكيه المحاكاة المحلية
// (scripts/simulate-assistant.mjs) بنفس كود الإنتاج؛ مدخل Deno في
// index.ts يمرّر عميل Supabase بتوكن المستدعي فقط.
//
// قواعد حاكمة (وثيقة التجهيز PHASE2-T6-PREP §2):
// • هوية المستدعي دائماً: لا مفتاح إدارة (service) في هذه الدالة إطلاقاً —
//   كل قراءة وكتابة تمر بعميل المستدعي فتخضع لـ RLS كما تخضع الواجهة.
// • المالية للمالك فقط: أدوات المال تتطلب can_view_money عند العضو،
//   وRLS المالك-فقط على invoices/payments خط الدفاع الثاني.
// • لا كتابة قبل التأكيد: الاقتراح يخزّن الحمولة وهاشها خادمياً (0048)،
//   والتأكيد لا يقبل إلا الهاش المطابق، والتنفيذ يقرأ الحمولة المخزّنة.
// • الإيقاف/الإلغاء قبل التنفيذ = صفر كتابات أعمال بنيوياً.
// • التدقيق لا يحبس الإجابة (MR-D131/D132): فشل كتابة قيد assistant_runs
//   على مساري القراءة والإجابة النصية يُسجَّل صراحةً ويكمل الرد بـ
//   run_id = null — درس حاجب بوابة التفعيل (0091): قيد التدقيق نفسه صار
//   نقطة فشل كلي لكل حساب غير مفعّل. أما مسار الاقتراحات فيبقى صارماً:
//   لا اقتراح بلا قيد (500)، لأن التأكيد يقرأ الحمولة من القيد نفسه
//   فلا تنفيذ آمناً بلا سجل.
//
// حالة المزوّد (ق5): **محسوم من المالك 2026-11-25 ~02:16 EET — BYOK.**
// المدرّس يضيف مفتاح مزوّده بنفسه من إعدادات الأدمن؛ لا مفاتيح مركزية
// على حساب المنصة إطلاقاً. المفتاح يُشفَّر خادمياً هنا (AES-GCM بمفتاح
// تشفير من بيئة الدالة — ASSISTANT_KEY_ENCRYPTION_KEY، الاسم فقط) ويُخزَّن
// نصُّه المشفّر في teacher_ai_keys (مهاجرة 0049 — صفر وصول من العميل)،
// ولا يخرج صريحاً لأي عميل بعد حفظه. «المخطط» الافتراضي الآن هو
// ProviderPlanner الحقيقي (OpenAI / Anthropic / Gemini / OpenAI-compatible)
// خلف واجهة AssistantPlanner نفسها، والمخطط الاختباري الحتمي
// DeterministicTestPlanner يبقى للاختبارات والطيار (يُختار بعلم بيئة
// ASSISTANT_PLANNER=test في index.ts — افتراضياً المزوّد الحقيقي).
// والمخطط الحتمي الإنتاجي DeterministicPlanner (3A-924 — أساس المساعد
// من غير API: قواعد ثابتة فوق سطح التنفيذ نفسه، بلا نموذج ولا مفتاح)
// يُختار بـ ASSISTANT_PLANNER=deterministic — تفعيله الحي يركب نشر
// تجميد المرحلة الثانية كعلم ASSISTANT_ENABLED تماماً.
// أفعال إدارة المفتاح (key_status/key_save/key_delete) ليست خاضعة لعلم
// القتل: تهيئة المفتاح إعداد مالك، لا تشغيل مساعد — كإعدادات واتساب
// التي تُحفَظ حتى والمنصة مطفأة. أفعال المحادثة وحدها خلف العلم.
// ============================================================================

export interface AssistantEnv {
  ASSISTANT_ENABLED?: string
  /**
   * وضع المخطط المضبوط على المنصة (اسم فقط — يُمرَّر من index.ts):
   * 'deterministic' = المخطط الحتمي الإنتاجي (3A-924 — قواعد ثابتة،
   * بلا نموذج وبلا مفتاح)، 'test' = البديل الاختباري، وغيابه/أي قيمة
   * أخرى = مخطط المزوّد (BYOK/منصة). الحالة تستخدمه لتقرير هل يلزم
   * مفتاح أصلاً — الوضع الحتمي لا يحتاج مفتاحاً.
   */
  ASSISTANT_PLANNER?: string
  /**
   * قائمة سماح مسار ذكاء المنصة (اسم فقط — يُمرَّر من index.ts):
   * معرّفات مدرّسين مفصولة بفواصل من ASSISTANT_AI_TEACHER_IDS. تُقرأ
   * في الوضع الحتمي فقط: المدرّس المدرج + مفتاح منصة مضبوط = مخطط
   * المزوّد له وحده مع رجوع حتمي عند أي فشل (GatedAiPlanner)؛
   * وغيابها/فراغها = لا أحد — السلوك الحالي حرفياً للجميع.
   */
  ASSISTANT_AI_TEACHER_IDS?: string
}

export type AssistantRole = 'owner' | 'assistant'

export interface CallerContext {
  role: AssistantRole
  /** صلاحيات العضو من teacher_members.permissions (المالك يتجاوزها كلها) */
  permissions: Record<string, boolean>
}

export interface BalanceRow {
  invoice_id: string
  student_id: string
  group_id: string
  period_month: string
  total: number
  paid: number
  balance: number
}

export interface StudentRow {
  id: string
  name: string
  /**
   * موبايل الطالب — اختياري: نشر أقدم للمستدعي/محاكاة بلا عمود الموبايل
   * يتركه غائباً، فكشف التكرار بالاسم وحده (لا تخمين ولا تعطيل).
   */
  phone?: string | null
}

export interface AttendanceRow {
  student_id: string
  status: string | null
  /**
   * تاريخ حصة صف الحضور (YYYY-MM-DD) — اختياري بنفس منطق phone:
   * غيابه (نشر أقدم/محاكاة) = صف بلا تاريخ، يُستثنى من فلترة الفترة
   * فقط ولا يُسقط القراءة.
   */
  session_date?: string | null
}

export interface PaymentRow {
  amount: number
  method: string
  paid_on: string
}

export interface SessionRow {
  id: string
  group_id: string
  session_date: string
  start_time: string
  kind: string
  status: string
}

export interface HomeworkMarkRow {
  session_id: string
  student_id: string
  status: string | null
  homework_done: boolean
}

/** صف مفتاح المزوّد كما يرجع من RPC القراءة (0049) — نص مشفّر فقط */
export interface StoredKeyRow {
  provider: string
  model: string | null
  base_url: string | null
  key_ciphertext: string
  key_iv: string
}

export interface ProviderKeyStatus {
  is_set: boolean
  provider?: string
  model?: string | null
  updated_at?: string
}

/**
 * قاعدة تنبيه محفوظة (جولة التطوير الثانية — مهاجرة 0123): شرط قراءة
 * يُقيَّم عند الطلب (حالة التنبيهات/ملخص اليوم) — لا إرسال تلقائياً.
 * النوع الوحيد المبني الآن: غياب طالب فوق حدّ معيّن.
 */
export interface AlertRuleRow {
  id: string
  kind: 'absence'
  min_absences: number
  active: boolean
}

/** تذكير متابعة محفوظ (0123): ملاحظة بتاريخ استحقاق تظهر في ملخص يومها */
export interface ReminderRow {
  id: string
  note: string
  due_date: string
}

/**
 * بند ذاكرة مدرّس دائمة (0131 — بند تحسينات المالك ٢): معلومة صريحة
 * بيحفظها المدرّس عبر الجلسات («افتكر إن…») أو يلتقطها النظام في
 * حدود ثابتة (source='auto')، وتُحقن في سياق العقل أول كل طلب.
 */
export interface TeacherMemoryRow {
  id: string
  mem_key: string
  mem_value: string
  source: 'explicit' | 'auto'
  updated_at: string
}

export interface ProposalReceipt {
  id: string
  payload_hash: string
  expires_at: string
}

export type ConfirmOutcome =
  | { ok: true; teacher_id: string; tool: string; payload: Record<string, unknown> }
  | { ok: false; error: string }

export interface AssistantDeps {
  /** يتحقق من JWT الترويسة ويرجع معرّف المستخدم أو null */
  getUserId: (req: Request) => Promise<string | null>
  /** دور المستدعي وصلاحياته داخل هذا السنتر، أو null إن لم يكن مالكاً/عضواً نشطاً */
  getCallerContext: (teacherId: string, userId: string) => Promise<CallerContext | null>
  /** أرصدة الفواتير من view ‏invoice_balances (security_invoker — RLS فعّال) */
  fetchBalances: (teacherId: string) => Promise<BalanceRow[]>
  fetchStudents: (teacherId: string) => Promise<StudentRow[]>
  /** كل صفوف الحضور للسنتر (أداة الغياب تجمع الكل في هذه الجولة) */
  fetchAttendance: (teacherId: string) => Promise<AttendanceRow[]>
  fetchPayments: (teacherId: string, from: string, to: string) => Promise<PaymentRow[]>
  fetchGroup: (teacherId: string, groupId: string) => Promise<{ id: string; name: string } | null>
  /** تنفيذ add_student بعميل المستدعي: صف طالب + تسجيل في المجموعة */
  insertStudent: (
    teacherId: string,
    payload: AddStudentPayload,
  ) => Promise<{ student_id: string }>
  /** RPC ‏assistant_begin_read — قيد قراءة مجابة أو null عند الفشل */
  beginRead: (
    teacherId: string,
    tool: string,
    request: string,
    result: unknown,
  ) => Promise<string | null>
  /** RPC ‏assistant_create_proposal — إيصال المقترح أو null عند الفشل */
  createProposal: (
    teacherId: string,
    tool: string,
    request: string,
    payload: Record<string, unknown>,
    payloadHash: string,
  ) => Promise<ProposalReceipt | null>
  /** RPC ‏assistant_confirm_proposal — يرجع الحمولة المخزّنة خادمياً */
  confirmProposal: (runId: string, payloadHash: string) => Promise<ConfirmOutcome>
  /** RPC ‏assistant_complete_run */
  completeRun: (
    runId: string,
    success: boolean,
    result: unknown,
    error: string | null,
  ) => Promise<boolean>
  /** RPC ‏assistant_cancel_run */
  cancelRun: (
    runId: string,
    reason: 'cancelled' | 'stopped',
  ) => Promise<{ ok: boolean; error?: string }>
  /** حصص مجموعة (الأحدث أولاً) — لأداة ملخص الواجب */
  fetchGroupSessions: (
    teacherId: string,
    groupId: string,
    limit: number,
  ) => Promise<SessionRow[]>
  /** علامات الواجب/الحضور لحصص معينة */
  fetchHomeworkMarks: (
    teacherId: string,
    sessionIds: string[],
  ) => Promise<HomeworkMarkRow[]>
  /** حصص مجموعة في شهر واحد (YYYY-MM) — لأداة نظرة الحصص */
  fetchSessionsInMonth: (
    teacherId: string,
    groupId: string,
    month: string,
  ) => Promise<SessionRow[]>
  fetchSession: (teacherId: string, sessionId: string) => Promise<SessionRow | null>
  fetchStudentById: (teacherId: string, studentId: string) => Promise<StudentRow | null>
  /**
   * كتابة علامة واجب طالب في حصة بعميل المستدعي — بنفس دلالة مسار حفظ
   * الحضور الموحّد في التطبيق: دمج مع الصف القائم (status/starred
   * محفوظة)، وحذف الصف إن صارت القيمة فارغة تماماً.
   */
  setHomeworkMark: (
    teacherId: string,
    sessionId: string,
    studentId: string,
    done: boolean,
  ) => Promise<void>
  /** RPC ‏generate_group_sessions (0020) بعميل المستدعي — يرجع عدد المنشأة */
  generateGroupSessions: (
    teacherId: string,
    groupId: string,
    monthDate: string,
  ) => Promise<number>
  // --- إدارة مفتاح المزوّد (BYOK — مهاجرة 0049) ---
  /** تشفير المفتاح الصريح خادمياً (AES-GCM) — يرمي عند غياب مفتاح التشفير */
  encryptApiKey: (plaintext: string) => Promise<{ ciphertext: string; iv: string }>
  /** RPC ‏assistant_save_provider_key — يستقبل النص المشفّر فقط */
  saveProviderKey: (
    teacherId: string,
    provider: string,
    model: string | null,
    baseUrl: string | null,
    ciphertext: string,
    iv: string,
  ) => Promise<ProviderKeyStatus | null>
  /** RPC ‏assistant_provider_key_status — metadata فقط */
  providerKeyStatus: (teacherId: string) => Promise<ProviderKeyStatus | null>
  /** RPC ‏assistant_delete_provider_key */
  deleteProviderKey: (teacherId: string) => Promise<boolean>
  /** RPC ‏assistant_read_provider_key — النص المشفّر فقط (للمخطط/الحالة) */
  readProviderKeyRow: (teacherId: string) => Promise<StoredKeyRow | null>
  /**
   * هل مفتاح المنصة المركزي مضبوط (بلا قيمة السر) — اختياري: غيابه =
   * غير مضبوط. يُنفَّذ في index.ts من متغيرات البيئة فقط.
   */
  platformKeyStatus?: () => { configured: boolean; provider: string | null; model: string | null }
  /**
   * هل حساب السنتر مفعّل (teachers.account_activated — 0055/0090)؟
   * اختياري بنمط بقية الاعتماديات: غيابه = مفعّل (نشر أقدم/محاكاة).
   * الحساب غير المفعّل كان ياخد شات كامل ويرفض عند الكتابة فقط
   * (عيب QA 2026-12-11) — الآن يُرفض من أول رسالة برسالة واضحة.
   */
  isTeacherActivated?: (teacherId: string) => Promise<boolean>
  /**
   * فحص حد رسائل الذكاء (0062 ‏check_usage_limit) — اختياري: غيابه أو
   * أي خطأ فيه = بلا حد (يُسمح). الحد قاعدة أعمال لا حدود أمنية،
   * والملكية فُحصت قبل الوصول هنا (نمط الخطوة 5 في واتساب).
   */
  checkAiLimit?: (teacherId: string) => Promise<{
    allowed: boolean
    limit: number | null
    used: number
  } | null>
  // --- قواعد التنبيه والتذكيرات (جولة التطوير الثانية — مهاجرة 0123) ---
  // كلها اختيارية بنمط checkAiLimit نفسه: غياب الدالة (نشر أقدم للدالة
  // أو مهاجرة غير مطبّقة بعد) = الميزة غائبة بهدوء — القراءات تعمل
  // بلا أقسام التنبيهات/التذكيرات، والإجراءات الجديدة تفشل عند التأكيد
  // برسالة صريحة لا بنجاح وهمي.
  /** قواعد التنبيه النشطة للسنتر (RPC ‏assistant_list_alert_rules) */
  listAlertRules?: (teacherId: string) => Promise<AlertRuleRow[]>
  /** إدراج قاعدة تنبيه (RPC ‏assistant_add_alert_rule) — idempotent */
  insertAlertRule?: (
    teacherId: string,
    minAbsences: number,
  ) => Promise<{ id: string } | null>
  /** حذف قواعد تنبيه الغياب بحدّ معيّن (0 = الكل) — يرجع عدد المحذوف */
  deleteAlertRules?: (teacherId: string, minAbsences: number) => Promise<number>
  /** التذكيرات المستحقة حتى تاريخ (RPC ‏assistant_list_due_reminders) */
  listDueReminders?: (teacherId: string, date: string) => Promise<ReminderRow[]>
  /** إدراج تذكير (RPC ‏assistant_add_reminder) */
  insertReminder?: (
    teacherId: string,
    note: string,
    dueDate: string,
  ) => Promise<{ id: string } | null>
  // --- ذاكرة المدرّس الدائمة بين الجلسات (بند تحسينات المالك ٢ — 0131) ---
  // اختيارية بنمط قواعد التنبيه نفسه: غيابها (نشر أقدم أو مهاجرة غير
  // مطبّقة) = الذاكرة غائبة بهدوء — القراءات تعمل بلا قسم الذاكرة،
  // والإجراءات تفشل عند التأكيد برسالة صريحة لا بنجاح وهمي.
  /** ذاكرة المدرّس (الأحدث أولاً، حدّ 20 — RPC ‏assistant_list_teacher_memory) */
  listTeacherMemory?: (teacherId: string) => Promise<TeacherMemoryRow[]>
  /** حفظ/تحديث بند ذاكرة (RPC ‏assistant_remember_teacher_memory) — upsert بالمفتاح */
  upsertTeacherMemory?: (
    teacherId: string,
    memKey: string,
    memValue: string,
    source: 'explicit' | 'auto',
  ) => Promise<{ id: string } | null>
  /** نسيان بند بمفتاحه (أو الكل حين المفتاح null) — يرجع عدد المحذوف */
  deleteTeacherMemory?: (teacherId: string, memKey: string | null) => Promise<number>
  now: () => number
}

// ----------------------------------------------------------------------------
// وصلة المخطط (provider seam) — الواجهة التي سيركب عليها مخطط المزوّد بعد ق5
// ----------------------------------------------------------------------------

/**
 * خيار سريع في رد المساعد (تصحيح المالك 2026-12-03 — المساعد تفاعلي
 * بأزرار لا فقرات): زر يعرضه العميل تحت الرد، وضغطه يرسل `message`
 * كرسالة مدرّس جديدة في نفس مسار المحادثة. الخيار المعطّل يُعرض
 * للعرض فقط (قدرة مخططة غير مبنية) وبشارة 'soon' = «قريبًا» —
 * لا جُمل عجز في أي نسخة رد أبداً.
 */
export interface AssistantReplyOption {
  id: string
  label: string
  /** الرسالة المرسلة عند الضغط — غائبة في الخيارات المعروضة فقط */
  message?: string
  disabled?: boolean
  /** شارة حالة للقدرات غير الجاهزة: 'soon' = «قريبًا» */
  badge?: 'soon'
}

export type PlannedStep =
  | {
      type: 'read'
      tool: string
      args: Record<string, unknown>
      /** سطر إظهار فهم يتصدّر نص الإجابة (استرداد كيان مشوّش — الجولة السابعة) */
      note?: string
    }
  | { type: 'action'; tool: string; payload: Record<string, unknown> }
  | { type: 'answer'; text: string; options?: AssistantReplyOption[] }

export interface ChatHistoryTurn {
  role: 'user' | 'assistant'
  text: string
}

export interface PlanInput {
  message: string
  teacherId: string
  history: ChatHistoryTurn[]
}

export interface AssistantPlanner {
  plan: (input: PlanInput) => Promise<PlannedStep>
}

/**
 * خطأ مخطط مرمّز: code ثابت تترجمه الواجهة لحالة صادقة (مثلاً
 * no_api_key → «أضف مفتاحك من الإعدادات»)، وhttpStatus يقرّر فئة الرد.
 * الرسالة نفسها آمنة دائماً: لا تحتوي أي مفتاح أو سر (انظر تعقيم
 * أخطاء المزوّد في ProviderPlanner).
 */
export class PlannerError extends Error {
  code: string
  httpStatus: number
  constructor(message: string, code = 'planner_error', httpStatus = 422) {
    super(message)
    this.code = code
    this.httpStatus = httpStatus
  }
}

/**
 * ⚠️ مخطط اختباري حتمي — بديل اختبار (test double)، ليس نموذج ذكاء.
 * يفهم أوامر ثابتة حرفية فقط حتى تُختبر آلة التأكيد والأدوات والتدقيق
 * طرف-لطرف قبل وصول أي مزوّد (ق5). القواعد:
 *   unpaid                      → أداة المتأخرات
 *   absence[:<حد الغياب>]       → أداة الغياب (الحد افتراضياً 3)
 *   collect:<من>:<إلى>          → ملخص تحصيل فترة (YYYY-MM-DD)
 *   add-student:<الاسم>:<groupId> → اقتراح إضافة طالب
 *   homework:<groupId>          → ملخص واجب آخر حصة للمجموعة
 *   sessions:<groupId>:<YYYY-MM> → نظرة حصص المجموعة في شهر
 *   set-homework:<sessionId>:<studentId>:<0|1> → اقتراح تعليم واجب
 *   gen-sessions:<groupId>:<YYYY-MM> → اقتراح توليد حصص شهر
 * أي رسالة أخرى تُرفض صراحةً — لا تخمين ولا فهم لغوي هنا.
 */
/**
 * نحو الصيغ الحرفية المنمّطة نفسه — دالة نقية مشتركة: المخطط الاختباري
 * أعلاه يرفض ما عداها، والمخطط الحتمي الإنتاجي (3A-924) يجرّبها أولاً
 * ثم ينتقل للأوامر العربية المنمّطة. `msg` مُقلَّم مسبقاً.
 */
export function planStrictAssistantCommand(msg: string): PlannedStep {
    if (msg === 'unpaid') return { type: 'read', tool: 'unpaid_students', args: {} }
    if (msg === 'absence' || msg.startsWith('absence:')) {
      const raw = msg === 'absence' ? '' : msg.slice('absence:'.length)
      const min = raw === '' ? 3 : Number(raw)
      if (!Number.isInteger(min) || min < 1) {
        throw new PlannerError('absence threshold must be a positive integer')
      }
      return { type: 'read', tool: 'absence_summary', args: { min_absences: min } }
    }
    if (msg.startsWith('collect:')) {
      const parts = msg.split(':')
      if (parts.length !== 3 || !isIsoDate(parts[1]) || !isIsoDate(parts[2])) {
        throw new PlannerError('collect expects collect:<from>:<to> as YYYY-MM-DD')
      }
      return {
        type: 'read',
        tool: 'collection_summary',
        args: { from: parts[1], to: parts[2] },
      }
    }
    if (msg.startsWith('add-student:')) {
      const rest = msg.slice('add-student:'.length)
      const cut = rest.lastIndexOf(':')
      if (cut <= 0 || cut === rest.length - 1) {
        throw new PlannerError('add-student expects add-student:<name>:<groupId>')
      }
      return {
        type: 'action',
        tool: 'add_student',
        payload: { name: rest.slice(0, cut).trim(), group_id: rest.slice(cut + 1).trim() },
      }
    }
    if (msg.startsWith('homework:')) {
      const groupId = msg.slice('homework:'.length).trim()
      if (!groupId) throw new PlannerError('homework expects homework:<groupId>')
      return { type: 'read', tool: 'homework_summary', args: { group_id: groupId } }
    }
    if (msg.startsWith('sessions:')) {
      const parts = msg.split(':')
      if (parts.length !== 3 || !parts[1] || !/^\d{4}-\d{2}$/.test(parts[2])) {
        throw new PlannerError('sessions expects sessions:<groupId>:<YYYY-MM>')
      }
      return {
        type: 'read',
        tool: 'sessions_overview',
        args: { group_id: parts[1], month: parts[2] },
      }
    }
    if (msg.startsWith('set-homework:')) {
      const parts = msg.split(':')
      if (parts.length !== 4 || !parts[1] || !parts[2] || !['0', '1'].includes(parts[3])) {
        throw new PlannerError(
          'set-homework expects set-homework:<sessionId>:<studentId>:<0|1>',
        )
      }
      return {
        type: 'action',
        tool: 'set_homework',
        payload: { session_id: parts[1], student_id: parts[2], done: parts[3] === '1' },
      }
    }
    if (msg.startsWith('gen-sessions:')) {
      const parts = msg.split(':')
      if (parts.length !== 3 || !parts[1] || !/^\d{4}-\d{2}$/.test(parts[2])) {
        throw new PlannerError('gen-sessions expects gen-sessions:<groupId>:<YYYY-MM>')
      }
      return {
        type: 'action',
        tool: 'generate_sessions',
        payload: { group_id: parts[1], month: parts[2] },
      }
    }
    throw new PlannerError(
      'unrecognized command (deterministic test planner — not a model)',
    )
}

/** البديل الاختباري: النحو الحرفي وحده — وما عداه رفض صريح بلا تخمين */
export class DeterministicTestPlanner implements AssistantPlanner {
  async plan(input: PlanInput): Promise<PlannedStep> {
    return planStrictAssistantCommand(input.message.trim())
  }
}

// ----------------------------------------------------------------------------
// مخطط المزوّد الحقيقي (ق5 — BYOK): ينادي API المزوّد بمفتاح المدرّس نفسه
// (يُفكّ خادمياً في index.ts ويصل هنا صريحاً في الذاكرة فقط — لا يُسجَّل
// ولا يدخل أي رسالة خطأ؛ انظر sanitizeProviderError).
// البُناة والمحلّلات دوال نقية تُختبر بمحاكاة HTTP، والنداء نفسه عبر
// fetchFn محقون. خطوة واحدة لكل رسالة (نفس دلالة آلة التأكيد): أول
// استدعاء أداة يقرّره النموذج هو الخطوة، وما عداه يُترك للرسالة التالية
// وسياق المحادثة يحمل النتائج.
// ----------------------------------------------------------------------------

export type ProviderId = 'openai' | 'anthropic' | 'gemini' | 'openai_compatible'

export interface ProviderKeyConfig {
  provider: ProviderId
  model: string | null
  base_url: string | null
  api_key: string
  /** مصدر المفتاح: مفتاح المدرس (BYOK) أو مفتاح المنصة المركزي */
  source?: 'byok' | 'platform'
}

/**
 * حلّ مفتاح المنصة المركزي من متغيرات بيئة الدالة (أسماء فقط — بلا قيم
 * في الكود): ASSISTANT_PLATFORM_API_KEY (+ PROVIDER/MODEL/BASE_URL).
 * دالة نقية تُختبر مباشرة. غياب المفتاح = null (المسار نائم — التفعيل
 * الحي قرار مالك تجاري، لا يُضبط هنا أبداً). مزوّد غير مدعوم = null.
 */
export interface PlatformKeyEnv {
  apiKey?: string
  provider?: string
  model?: string | null
  baseUrl?: string | null
}

export function resolvePlatformKeyConfig(env: PlatformKeyEnv): ProviderKeyConfig | null {
  const apiKey = (env.apiKey ?? '').trim()
  if (!apiKey) return null
  const provider = (env.provider ?? 'openai').trim()
  if (!['openai', 'anthropic', 'gemini', 'openai_compatible'].includes(provider)) {
    return null
  }
  return {
    provider: provider as ProviderId,
    model: env.model ?? null,
    base_url: env.baseUrl ?? null,
    api_key: apiKey,
    source: 'platform',
  }
}

// ----------------------------------------------------------------------------
// بوابة مسار ذكاء المنصة (تجربة الديمو — أمر مالك 2026-11-30 ~02:48):
// في الوضع الحتمي الإنتاجي، مدرّسو قائمة السماح وحدهم قد تُخدم رسائلهم
// بمخطط المزوّد بمفتاح المنصة المركزي، وأي فشل في مسار المزوّد يرجع
// بنفس الطلب إلى المخطط الحتمي — فلا تنكسر محادثة أبداً ولا يتغيّر
// سلوك أي مدرّس آخر. البوابة تُركَّب في index.ts في الوضع الحتمي فقط؛
// أوضاع المزوّد/الاختبار كما هي بلا بوابة.
// ----------------------------------------------------------------------------

/** تحليل قائمة السماح من قيمة البيئة: فواصل ومسافات، والفارغ = لا أحد */
export function parseAiTeacherIds(raw?: string): Set<string> {
  const out = new Set<string>()
  for (const part of (raw ?? '').split(',')) {
    const id = part.trim()
    if (id) out.add(id)
  }
  return out
}

/** هل هذا المدرّس مدرج في قائمة سماح مسار ذكاء المنصة؟ */
export function isAiTeacherAllowed(teacherId: string, env: AssistantEnv): boolean {
  return parseAiTeacherIds(env.ASSISTANT_AI_TEACHER_IDS).has(teacherId)
}

export interface GatedAiPlannerDeps {
  /** مخطط المزوّد الحقيقي (يُحلّ BYOK أولاً ثم مفتاح المنصة) */
  primary: AssistantPlanner
  /** المخطط الحتمي الإنتاجي — المسار الافتراضي والاحتياطي معاً */
  fallback: AssistantPlanner
  /** بوابة القائمة: هل يخدم مسارُ الذكاء هذا المدرّس؟ */
  isAllowed: (teacherId: string) => boolean
  /** هل مفتاح المنصة مضبوط؟ (وجود فقط — القيمة لا تصل هنا أبداً) */
  platformConfigured: () => boolean
  /** تسجيل آمن عند الرجوع (بلا أسرار ولا تفاصيل داخلية) — اختياري */
  log?: (msg: string) => void
}

/**
 * مخطط مُبوَّب: للمدرّس المدرج + مفتاح منصة مضبوط يجرّب مخطط المزوّد
 * أولاً، وأي خطأ منه (مفتاح غائب، خطأ مزوّد/شبكة/مهلة، بروتوكول) يرجع
 * بنفس الطلب إلى المخطط الحتمي فيُجاب المدرّس دائماً. لغير المدرج —
 * أو بلا مفتاح منصة مضبوط — يذهب الطلب للحتمي مباشرة ولا يُستدعى
 * المزوّد إطلاقاً.
 */
export class GatedAiPlanner implements AssistantPlanner {
  private deps: GatedAiPlannerDeps
  constructor(deps: GatedAiPlannerDeps) {
    this.deps = deps
  }

  async plan(input: PlanInput): Promise<PlannedStep> {
    if (!this.deps.isAllowed(input.teacherId) || !this.deps.platformConfigured()) {
      return this.deps.fallback.plan(input)
    }
    try {
      return await this.deps.primary.plan(input)
    } catch (e) {
      // رسائل PlannerError معقّمة بنيوياً (بلا مفاتيح) فيُسجَّل كودها
      // فقط؛ وأي خطأ آخر يُلخَّص باسم فئته — لا تفاصيل داخلية في
      // السجل، والرجوع الحتمي هو السلوك لا الخطأ.
      this.deps.log?.(
        `assistant AI path failed, deterministic fallback: ${
          e instanceof PlannerError ? e.code : 'unexpected_error'
        }`,
      )
      return this.deps.fallback.plan(input)
    }
  }
}

export interface ProviderPlannerDeps {
  /** مفتاح المدرّس مفكوكاً خادمياً، أو null إن لم يُضف مفتاحاً بعد */
  resolveKey: (teacherId: string) => Promise<ProviderKeyConfig | null>
  /** مجموعات السنتر (اسم + معرّف) لسياق النموذج — فشلها لا يقتل النداء */
  loadGroups: (teacherId: string) => Promise<{ id: string; name: string }[]>
  /**
   * ذاكرة المدرّس الدائمة (0131) لحقن سياق النموذج — اختيارية:
   * غيابها أو فشلها = سياق بلا ذاكرة (النموذج يعمل كما قبلها).
   */
  loadTeacherMemory?: (teacherId: string) => Promise<TeacherMemoryRow[]>
  fetchFn?: typeof fetch
  timeoutMs?: number
}

/** نماذج افتراضية موثّقة — المدرّس يستطيع تجاوزها بحقل النموذج الاختياري */
export const PROVIDER_DEFAULT_MODELS: Record<ProviderId, string | null> = {
  openai: 'gpt-4o-mini',
  anthropic: 'claude-haiku-4-5',
  gemini: 'gemini-3.1-flash-lite',
  // للمزوّدات المتوافقة لا افتراضي آمن: اسم النموذج عند المدرّس إلزامي
  openai_compatible: null,
}

interface ToolSchema {
  name: string
  description: string
  parameters: Record<string, unknown>
}

const NO_PARAMS: Record<string, unknown> = {
  type: 'object',
  properties: {},
  additionalProperties: false,
}

export const ASSISTANT_TOOL_SCHEMAS: ToolSchema[] = [
  {
    name: 'unpaid_students',
    description: 'قراءة: الطلاب المتأخرون في الدفع وأرصدتهم المستحقة (للمالك/من له صلاحية المال)',
    parameters: NO_PARAMS,
  },
  {
    name: 'absence_summary',
    description: 'قراءة: ملخص الغياب — الطلاب الذين بلغ غيابهم حداً معيناً',
    parameters: {
      type: 'object',
      properties: {
        min_absences: { type: 'integer', description: 'حد الغياب الأدنى (افتراضي 3)' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'collection_summary',
    description: 'قراءة: ملخص التحصيل (المدفوعات الصافية) في فترة تاريخية',
    parameters: {
      type: 'object',
      properties: {
        from: { type: 'string', description: 'من تاريخ YYYY-MM-DD' },
        to: { type: 'string', description: 'إلى تاريخ YYYY-MM-DD' },
      },
      required: ['from', 'to'],
      additionalProperties: false,
    },
  },
  {
    name: 'homework_summary',
    description: 'قراءة: ملخص تسليم الواجب في آخر حصة لمجموعة (الحاضرون/المسلّمون/المتخلفون)',
    parameters: {
      type: 'object',
      properties: { group_id: { type: 'string', description: 'معرّف المجموعة من قائمة السنتر' } },
      required: ['group_id'],
      additionalProperties: false,
    },
  },
  {
    name: 'sessions_overview',
    description: 'قراءة: حصص مجموعة في شهر معين (YYYY-MM)',
    parameters: {
      type: 'object',
      properties: {
        group_id: { type: 'string', description: 'معرّف المجموعة من قائمة السنتر' },
        month: { type: 'string', description: 'الشهر بصيغة YYYY-MM' },
      },
      required: ['group_id', 'month'],
      additionalProperties: false,
    },
  },
  {
    name: 'add_student',
    description: 'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): إضافة طالب جديد وتسجيله في مجموعة',
    parameters: {
      type: 'object',
      properties: {
        name: { type: 'string', description: 'اسم الطالب' },
        group_id: { type: 'string', description: 'معرّف المجموعة من قائمة السنتر' },
        phone: { type: 'string' },
        guardian_name: { type: 'string' },
        guardian_phone: { type: 'string' },
        grade: { type: 'string', description: 'الصف الدراسي' },
      },
      required: ['name', 'group_id'],
      additionalProperties: false,
    },
  },
  {
    name: 'set_homework',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): تعليم واجب طالب في حصة كمسلّم أو غير مسلّم',
    parameters: {
      type: 'object',
      properties: {
        session_id: { type: 'string', description: 'معرّف الحصة (يظهر في نتائج الأدوات السابقة)' },
        student_id: { type: 'string', description: 'معرّف الطالب (يظهر في نتائج الأدوات السابقة)' },
        done: { type: 'boolean', description: 'true = سلّم الواجب' },
      },
      required: ['session_id', 'student_id', 'done'],
      additionalProperties: false,
    },
  },
  {
    name: 'generate_sessions',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): توليد حصص مجموعة لشهر (YYYY-MM) حسب جدولها الأسبوعي',
    parameters: {
      type: 'object',
      properties: {
        group_id: { type: 'string', description: 'معرّف المجموعة من قائمة السنتر' },
        month: { type: 'string', description: 'الشهر بصيغة YYYY-MM' },
      },
      required: ['group_id', 'month'],
      additionalProperties: false,
    },
  },
  {
    name: 'group_report',
    description:
      'قراءة مركّبة: تقرير مجموعة واحد يجمع حصص الشهر وملخص واجب آخر حصة ومتأخرات المجموعة في رد واحد',
    parameters: {
      type: 'object',
      properties: {
        group_id: { type: 'string', description: 'معرّف المجموعة من قائمة السنتر' },
        month: { type: 'string', description: 'الشهر بصيغة YYYY-MM' },
      },
      required: ['group_id', 'month'],
      additionalProperties: false,
    },
  },
  {
    name: 'compare_groups',
    description:
      'قراءة: مقارنة مجموعتين جنباً لجنب — عدد حصص الشهر ونسبة تسليم الواجب في آخر حصة لكل منهما',
    parameters: {
      type: 'object',
      properties: {
        group_id_a: { type: 'string', description: 'معرّف المجموعة الأولى من قائمة السنتر' },
        group_id_b: { type: 'string', description: 'معرّف المجموعة الثانية من قائمة السنتر' },
        month: { type: 'string', description: 'الشهر بصيغة YYYY-MM' },
      },
      required: ['group_id_a', 'group_id_b', 'month'],
      additionalProperties: false,
    },
  },
  {
    name: 'batch_actions',
    description:
      'إجراء مجمّع (يُقترح ولا يُنفّذ إلا بعد تأكيد واحد): خطوات إجراء متسلسلة (إضافة طالب/توليد حصص/تعليم واجب) تُنفّذ بالترتيب بعد تأكيد المدرّس مرة واحدة',
    parameters: {
      type: 'object',
      properties: {
        steps: {
          type: 'array',
          description: 'خطوات الإجراء بالترتيب — كل خطوة {tool, payload} بأدوات الإجراء المعروفة',
        },
      },
      required: ['steps'],
      additionalProperties: false,
    },
  },
  {
    name: 'entity_search',
    description:
      'قراءة: بحث موحّد بالاسم عن أي كيان في السنتر — طالب أو مجموعة (وحصة قادمة للمجموعات المطابقة) من سؤال واحد. النتائج دقيقة افتراضياً؛ لو رجّع match_quality=near قول للمدرّس صراحةً إن دي «نتائج قريبة» مش مطابقة بالاسم',
    parameters: {
      type: 'object',
      properties: {
        query: { type: 'string', description: 'الاسم أو جزء منه كما كتبه المدرّس' },
        groups: {
          type: 'array',
          description: 'مجموعات السنتر الظاهرة (يبنيها الخادم من سياقه — تجاهلها إن لم تعرفها)',
        },
      },
      required: ['query'],
      additionalProperties: false,
    },
  },
  {
    name: 'alert_status',
    description:
      'قراءة: قواعد التنبيه المحفوظة للسنتر وتقييمها الحالي (مين تجاوز حدّ الغياب في كل قاعدة دلوقتي)',
    parameters: NO_PARAMS,
  },
  {
    name: 'create_alert_rule',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): حفظ قاعدة تنبيه — تنبيه المدرّس حين يبلغ غياب طالب حداً معيناً (تُقيَّم عند السؤال وملخص اليوم، لا تُرسل لوحدها)',
    parameters: {
      type: 'object',
      properties: {
        min_absences: { type: 'integer', description: 'حدّ الغياب (عدد المرات)' },
      },
      required: ['min_absences'],
      additionalProperties: false,
    },
  },
  {
    name: 'delete_alert_rule',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): حذف قواعد تنبيه الغياب بحدّ معيّن — min_absences = 0 يعني كل القواعد',
    parameters: {
      type: 'object',
      properties: {
        min_absences: { type: 'integer', description: 'حدّ القواعد المراد حذفها (0 = الكل)' },
      },
      required: ['min_absences'],
      additionalProperties: false,
    },
  },
  {
    name: 'create_reminder',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): حفظ تذكير متابعة للمدرّس نفسه يظهر في ملخص يوم استحقاقه',
    parameters: {
      type: 'object',
      properties: {
        note: { type: 'string', description: 'نص التذكير كما صاغه المدرّس' },
        due_date: { type: 'string', description: 'تاريخ الاستحقاق YYYY-MM-DD' },
      },
      required: ['note', 'due_date'],
      additionalProperties: false,
    },
  },
  {
    name: 'memory_list',
    description:
      'قراءة: ذاكرة المدرّس الدائمة المحفوظة عبر الجلسات (اللي افتكرته عنه من جلسات سابقة) — لأسئلة «إنت فاكر عني إيه؟»',
    parameters: NO_PARAMS,
  },
  {
    name: 'memory_remember',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): حفظ معلومة دائمة عن المدرّس في ذاكرته عبر الجلسات — mem_key عنوان قصير وmem_value المعلومة كما صاغها',
    parameters: {
      type: 'object',
      properties: {
        mem_key: { type: 'string', description: 'عنوان قصير للمعلومة (حتى 80 حرفاً)' },
        mem_value: { type: 'string', description: 'المعلومة نفسها كما صاغها المدرّس (حتى 500 حرف)' },
      },
      required: ['mem_key', 'mem_value'],
      additionalProperties: false,
    },
  },
  {
    name: 'memory_forget',
    description:
      'إجراء (يُقترح ولا يُنفّذ إلا بعد تأكيد المستخدم): نسيان بند من ذاكرة المدرّس الدائمة بمفتاحه — غياب mem_key يعني نسيان الذاكرة كلها',
    parameters: {
      type: 'object',
      properties: {
        mem_key: { type: 'string', description: 'مفتاح البند المراد نسيانه (اختياري — غيابه = الكل)' },
      },
      additionalProperties: false,
    },
  },
]

/**
 * كتلة ذاكرة المدرّس الدائمة كما تُحقن في سياق العقل: سطر لكل بند
 * (المفتاح: القيمة) — المدخل مرتّب أصلاً من المخزن (الأحدث أولاً)
 * والحدّ مطبّق فيه (20). نص نقي قابل للاختبار.
 */
export function buildTeacherMemoryBlock(items: TeacherMemoryRow[]): string {
  return items
    .slice(0, 20)
    .map((m) => `- ${m.mem_key}: ${m.mem_value}`)
    .join('\n')
}

export function buildSystemPrompt(
  groups: { id: string; name: string }[],
  memory: TeacherMemoryRow[] = [],
): string {
  const groupLines = groups.length
    ? groups.map((g) => `- ${g.name} (المعرّف: ${g.id})`).join('\n')
    : '(لا مجموعات ظاهرة)'
  const lines = [
    'أنت المساعد الذكي داخل تطبيق إدارة سنتر دروس خصوصية في مصر. تتكلم العربية دائماً وباختصار ووضوح.',
    'قواعد صارمة:',
    '1) أي رقم أو معلومة عن السنتر (متأخرات، غياب، تحصيل، واجب، حصص) لا تأتي إلا من استدعاء أداة — لا تخترع أرقاماً أو أسماء أبداً.',
    '2) أدوات الإجراء (إضافة طالب، تعليم واجب، توليد حصص) تُقترح فقط: النظام يعرضها على المستخدم ويطلب تأكيده قبل أي تنفيذ — لا تدّعِ أن إجراءً نُفّذ.',
    '3) خطوة واحدة في كل رد: استدعِ أداة واحدة كحد أقصى، أو أجب نصياً.',
    '4) لو كان الطلب خارج أدواتك، اشرح باختصار ما تستطيع فعله بدلاً من التنفيذ.',
    '5) استخدم معرّفات المجموعات من القائمة التالية حرفياً عند الحاجة:',
    groupLines,
  ]
  // ذاكرة المدرّس الدائمة (0131): كتلة مضغوطة في آخر السياق — تخصيص
  // للردود لا مصدر أرقام (القاعدة 1 فوقها كما هي).
  if (memory.length > 0) {
    lines.push(
      '6) ذاكرة دائمة عن هذا المدرّس من جلسات سابقة — خصّص ردودك بها (أسلوب المناداة والتفضيلات)، ولا تعاملها كمصدر أرقام أو وقائع عن السنتر:',
      buildTeacherMemoryBlock(memory),
    )
  }
  return lines.join('\n')
}

export interface ProviderRequest {
  url: string
  headers: Record<string, string>
  body: Record<string, unknown>
}

function modelFor(cfg: ProviderKeyConfig): string {
  if (cfg.model) return cfg.model
  const fallback = PROVIDER_DEFAULT_MODELS[cfg.provider]
  if (!fallback) {
    throw new PlannerError(
      'a model name is required for this provider (set it in the key settings)',
      'model_required',
      422,
    )
  }
  return fallback
}

/** بناء طلب المزوّد — دالة نقية (تُختبر بمحاكاة HTTP) */
export function buildProviderRequest(
  cfg: ProviderKeyConfig,
  input: PlanInput,
  groups: { id: string; name: string }[],
  memory: TeacherMemoryRow[] = [],
): ProviderRequest {
  const system = buildSystemPrompt(groups, memory)
  const model = modelFor(cfg)
  const turns = [...input.history, { role: 'user' as const, text: input.message }]
  if (cfg.provider === 'openai' || cfg.provider === 'openai_compatible') {
    const base =
      cfg.provider === 'openai'
        ? 'https://api.openai.com/v1'
        : (cfg.base_url ?? '').replace(/\/+$/, '')
    if (!base) {
      throw new PlannerError('openai_compatible needs a base_url', 'model_required', 422)
    }
    return {
      url: `${base}/chat/completions`,
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${cfg.api_key}`,
      },
      body: {
        model,
        messages: [
          { role: 'system', content: system },
          ...turns.map((t) => ({
            role: t.role === 'user' ? 'user' : 'assistant',
            content: t.text,
          })),
        ],
        tools: ASSISTANT_TOOL_SCHEMAS.map((s) => ({
          type: 'function',
          function: { name: s.name, description: s.description, parameters: s.parameters },
        })),
        tool_choice: 'auto',
      },
    }
  }
  if (cfg.provider === 'anthropic') {
    return {
      url: 'https://api.anthropic.com/v1/messages',
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': cfg.api_key,
        'anthropic-version': '2023-06-01',
      },
      body: {
        model,
        max_tokens: 1024,
        system,
        messages: turns.map((t) => ({
          role: t.role === 'user' ? 'user' : 'assistant',
          content: t.text,
        })),
        tools: ASSISTANT_TOOL_SCHEMAS.map((s) => ({
          name: s.name,
          description: s.description,
          input_schema: s.parameters,
        })),
      },
    }
  }
  // gemini
  return {
    url: `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
    headers: {
      'Content-Type': 'application/json',
      'x-goog-api-key': cfg.api_key,
    },
    body: {
      systemInstruction: { parts: [{ text: system }] },
      contents: turns.map((t) => ({
        role: t.role === 'user' ? 'user' : 'model',
        parts: [{ text: t.text }],
      })),
      tools: [{ functionDeclarations: ASSISTANT_TOOL_SCHEMAS }],
    },
  }
}

function stepFromToolCall(name: string, args: Record<string, unknown>): PlannedStep {
  const spec = ASSISTANT_TOOLS[name]
  if (!spec) {
    throw new PlannerError(`provider picked an unknown tool: ${name}`, 'provider_protocol', 502)
  }
  return spec.kind === 'read'
    ? { type: 'read', tool: name, args }
    : { type: 'action', tool: name, payload: args }
}

function answerStep(text: string): PlannedStep {
  const clean = text.trim()
  if (!clean) {
    throw new PlannerError('provider returned an empty answer', 'provider_protocol', 502)
  }
  return { type: 'answer', text: clean }
}

/** تحليل رد المزوّد إلى خطوة — دالة نقية */
export function parseProviderResponse(provider: ProviderId, json: unknown): PlannedStep {
  if (!isRecord(json)) {
    throw new PlannerError('provider returned a non-object response', 'provider_protocol', 502)
  }
  if (provider === 'openai' || provider === 'openai_compatible') {
    const choices = Array.isArray(json.choices) ? json.choices : []
    const message = isRecord(choices[0]) && isRecord(choices[0].message) ? choices[0].message : null
    if (!message) {
      throw new PlannerError('provider response has no message', 'provider_protocol', 502)
    }
    const calls = Array.isArray(message.tool_calls) ? message.tool_calls : []
    const first = isRecord(calls[0]) ? calls[0] : null
    if (first && isRecord(first.function) && typeof first.function.name === 'string') {
      let args: Record<string, unknown> = {}
      if (typeof first.function.arguments === 'string' && first.function.arguments.trim()) {
        try {
          const parsed: unknown = JSON.parse(first.function.arguments)
          if (isRecord(parsed)) args = parsed
        } catch {
          throw new PlannerError('provider tool arguments are not valid JSON', 'provider_protocol', 502)
        }
      }
      return stepFromToolCall(first.function.name, args)
    }
    return answerStep(typeof message.content === 'string' ? message.content : '')
  }
  if (provider === 'anthropic') {
    const blocks = Array.isArray(json.content) ? json.content : []
    let text = ''
    for (const block of blocks) {
      if (!isRecord(block)) continue
      if (block.type === 'tool_use' && typeof block.name === 'string') {
        return stepFromToolCall(block.name, isRecord(block.input) ? block.input : {})
      }
      if (block.type === 'text' && typeof block.text === 'string') text += block.text
    }
    return answerStep(text)
  }
  // gemini
  const candidates = Array.isArray(json.candidates) ? json.candidates : []
  const content =
    isRecord(candidates[0]) && isRecord(candidates[0].content) ? candidates[0].content : null
  const parts = content && Array.isArray(content.parts) ? content.parts : []
  let text = ''
  for (const part of parts) {
    if (!isRecord(part)) continue
    if (isRecord(part.functionCall) && typeof part.functionCall.name === 'string') {
      return stepFromToolCall(
        part.functionCall.name,
        isRecord(part.functionCall.args) ? part.functionCall.args : {},
      )
    }
    if (typeof part.text === 'string') text += part.text
  }
  return answerStep(text)
}

/**
 * تعقيم رسالة خطأ المزوّد قبل وصولها للعميل/السجل: استخراج رسالة الخطأ،
 * قصّها، و — دفاعاً في العمق — حذف أي ظهور لمفتاح المزوّد نفسه منها
 * (المفتاح لا يدخل الرسائل من عندنا أصلاً، لكن مزوّداً قد يردّده).
 */
export function sanitizeProviderError(status: number, bodyText: string, apiKey: string): string {
  let message = ''
  try {
    const parsed: unknown = JSON.parse(bodyText)
    if (isRecord(parsed) && isRecord(parsed.error) && typeof parsed.error.message === 'string') {
      message = parsed.error.message
    }
  } catch {
    message = ''
  }
  if (!message) message = bodyText.slice(0, 200)
  if (apiKey) message = message.split(apiKey).join('***')
  return `provider error (HTTP ${status}): ${message.slice(0, 250)}`
}

export class ProviderPlanner implements AssistantPlanner {
  private deps: ProviderPlannerDeps
  constructor(deps: ProviderPlannerDeps) {
    this.deps = deps
  }

  async plan(input: PlanInput): Promise<PlannedStep> {
    const cfg = await this.deps.resolveKey(input.teacherId)
    if (!cfg) {
      throw new PlannerError(
        'no provider key configured for this centre — add your key in Settings',
        'no_api_key',
        422,
      )
    }
    const groups = await this.deps.loadGroups(input.teacherId).catch(() => [])
    const memory = this.deps.loadTeacherMemory
      ? await this.deps.loadTeacherMemory(input.teacherId).catch(() => [])
      : []
    const request = buildProviderRequest(cfg, input, groups, memory)
    const fetchFn = this.deps.fetchFn ?? fetch
    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), this.deps.timeoutMs ?? 30_000)
    let response: Response
    try {
      response = await fetchFn(request.url, {
        method: 'POST',
        headers: request.headers,
        body: JSON.stringify(request.body),
        signal: controller.signal,
      })
    } catch {
      // فشل شبكة/مهلة: رسالة آمنة بلا أي تفاصيل داخلية
      throw new PlannerError('provider request failed (network or timeout)', 'provider_error', 502)
    } finally {
      clearTimeout(timer)
    }
    if (!response.ok) {
      const bodyText = await response.text().catch(() => '')
      throw new PlannerError(
        sanitizeProviderError(response.status, bodyText, cfg.api_key),
        'provider_error',
        502,
      )
    }
    let json: unknown
    try {
      json = await response.json()
    } catch {
      throw new PlannerError('provider returned invalid JSON', 'provider_protocol', 502)
    }
    return parseProviderResponse(cfg.provider, json)
  }
}

// ----------------------------------------------------------------------------
// سجل الأدوات: النوع + صلاحية العضو المقابلة (المالك له الكل)
// ----------------------------------------------------------------------------

export interface AddStudentPayload {
  name: string
  group_id: string
  phone?: string
  guardian_name?: string
  guardian_phone?: string
  grade?: string
  /**
   * موافقة صريحة على إضافة طالب مكرر (طلب المالك 2026-12-11): لا تُضبط
   * إلا حين يجيب المدرّس على سؤال التكرار بـ«ضيفه برضه» — وبلاها يرفض
   * التنفيذ أي إضافة تطابق طالباً موجوداً.
   */
  allow_duplicate?: boolean
}

interface ToolSpec {
  kind: 'read' | 'action'
  permission: string
  /**
   * صلاحيات إضافية لازمة كلها معاً (تقاطع مجالات): الأدوات المركّبة
   * التي تجمع بيانات من أكثر من مجال (مال + حضور + مجموعات) تتطلب
   * صلاحيات مجالاتها كلها — فلا يرى عضوٌ عبر أداة مركّبة ما لا يراه
   * عبر أدوات المجال الأصلية (صفر توسيع صلاحيات).
   */
  alsoPermissions?: string[]
}

export const ASSISTANT_TOOLS: Record<string, ToolSpec> = {
  unpaid_students: { kind: 'read', permission: 'can_view_money' },
  absence_summary: { kind: 'read', permission: 'can_take_attendance' },
  collection_summary: { kind: 'read', permission: 'can_view_money' },
  homework_summary: { kind: 'read', permission: 'can_take_attendance' },
  sessions_overview: { kind: 'read', permission: 'can_manage_groups' },
  add_student: { kind: 'action', permission: 'can_manage_students' },
  set_homework: { kind: 'action', permission: 'can_take_attendance' },
  generate_sessions: { kind: 'action', permission: 'can_manage_groups' },
  // الجيل التالي (أمر المالك 2026-12-04): قراءات مركّبة وإجراء مجمّع —
  // نفس نموذج الصلاحيات والتأكيد بالهاش، بلا أي توسيع.
  daily_brief: {
    kind: 'read',
    permission: 'can_view_money',
    alsoPermissions: ['can_manage_groups'],
  },
  group_report: {
    kind: 'read',
    permission: 'can_view_money',
    alsoPermissions: ['can_take_attendance', 'can_manage_groups'],
  },
  compare_groups: {
    kind: 'read',
    permission: 'can_manage_groups',
    alsoPermissions: ['can_take_attendance'],
  },
  // بوابته الفعلية لكل خطوة فرعية على حدة في handleMessage (صلاحية
  // كل إجراء داخل الحزمة تُفحص منفردة) — القيمة هنا للتصنيف فقط.
  batch_actions: { kind: 'action', permission: 'can_manage_groups' },
  // جولة التطوير الثانية (أمر المالك 2026-12-04 «كمّل تطوير في الشات»):
  // بحث موحّد + تنبيهات شرطية + تذكيرات — نفس نموذج الصلاحيات
  // والتأكيد بالهاش، وبوابات القراءات المركّبة تقاطع كالمعتاد.
  entity_search: {
    kind: 'read',
    permission: 'can_manage_students',
    alsoPermissions: ['can_manage_groups'],
  },
  alert_status: { kind: 'read', permission: 'can_take_attendance' },
  create_alert_rule: { kind: 'action', permission: 'can_take_attendance' },
  delete_alert_rule: { kind: 'action', permission: 'can_take_attendance' },
  create_reminder: { kind: 'action', permission: 'can_manage_groups' },
  // ذاكرة المدرّس الدائمة (بند تحسينات المالك ٢ — 0131): قراءة مباشرة
  // وحفظ/نسيان بإجراء مؤكَّد كبقية الكتابات — بيانات شخصية للمدرّس
  // نفسه فبوابتها كبوابة التذكيرات (إدارة السنتر).
  memory_list: { kind: 'read', permission: 'can_manage_groups' },
  memory_remember: { kind: 'action', permission: 'can_manage_groups' },
  memory_forget: { kind: 'action', permission: 'can_manage_groups' },
}

// ----------------------------------------------------------------------------
// مصفوفة الصلاحيات المعلنة (مهمة 22): تُشتق من سجل الأدوات نفسه فلا
// تنحرف عنه أبداً — القراءات تُنفَّذ مباشرة، والإجراءات تُقترح أولاً
// وتحتاج تأكيد المدرس. تُنشر للمدرس عبر فعل 'permissions' (بلا علم
// القتل — معلومة لا تشغيل).
// ----------------------------------------------------------------------------
export type MatrixExecution = 'direct' | 'confirm'

export interface PermissionMatrixEntry {
  tool: string
  description: string
  kind: 'read' | 'action'
  execution: MatrixExecution
}

export interface AssistantPermissionMatrix {
  /** ماذا يقرأ المساعد من بيانات السنتر */
  reads: PermissionMatrixEntry[]
  /** ماذا ينفّذ لوحده فوراً (القراءات — بلا تأكيد) */
  direct: PermissionMatrixEntry[]
  /** ماذا يحتاج تأكيدك قبل تنفيذه */
  confirm: PermissionMatrixEntry[]
}

/**
 * أوصاف احتياطية لأدوات حتمية فقط لا تظهر في مخططات المزوّد:
 * ملخص اليوم يحتاج تاريخ اليوم وقائمة مجموعات السنتر وسيطين يبنيهما
 * المخطط الحتمي من ساعته وسياقه — نموذج المزوّد لا يملكهما، فالأداة
 * غير معروضة له أصلاً ووصفها هنا حتى لا تنحرف المصفوفة المنشورة.
 */
const TOOL_DESCRIPTION_FALLBACKS: Record<string, string> = {
  daily_brief:
    'قراءة: ملخص اليوم — حصص النهاردة وتحصيل النهاردة وإجمالي المتأخرات في رد واحد',
}

export function buildPermissionMatrix(): AssistantPermissionMatrix {
  const byName = new Map(ASSISTANT_TOOL_SCHEMAS.map((s) => [s.name, s.description]))
  const entries: PermissionMatrixEntry[] = Object.entries(ASSISTANT_TOOLS).map(
    ([tool, spec]) => ({
      tool,
      description: byName.get(tool) ?? TOOL_DESCRIPTION_FALLBACKS[tool] ?? tool,
      kind: spec.kind,
      execution: spec.kind === 'read' ? 'direct' : 'confirm',
    }),
  )
  const reads = entries.filter((e) => e.kind === 'read')
  return {
    reads,
    direct: reads,
    confirm: entries.filter((e) => e.kind === 'action'),
  }
}

// ----------------------------------------------------------------------------
// المخطط الحتمي الإنتاجي (3A-924 — أساس المساعد من غير API): قواعد ثابتة
// فوق سطح التنفيذ الحالي نفسه (5 قراءات + 3 إجراءات من سجل الأدوات) —
// لا نداء نموذج ولا مفتاح مزوّد. طبقات الفهم بالترتيب:
// ١) الصيغ الحرفية المنمّطة (نحو المخطط الاختباري نفسه عبر
//    planStrictAssistantCommand) — وأخطاؤها الصريحة تصل كما هي.
// ٢) محرك تصنيف النوايا الاحتمالي (إعادة هيكلة 2026-12-03 — سجل
//    INTENT_REGISTRY أسفل): كل صياغة عربية حرة تُسجَّل بدرجات ثقة
//    مرجّحة لكل النوايا دفعة واحدة (لا أولوية لترتيب كود) — تجذيع
//    صرفي وتشابه كلمات غنيّ (تحرير/ثنائيات/احتواء محدود النسبة)
//    ومرادفات عامية مصرية كبيانات، وتحليل عبارات مركّبة عند «و»
//    العطف. فائز فوق عتبة التوجيه وبهامش واضح يُوجَّه لمعالج نيته،
//    وتعادل القمة = توضيح ببدائل مرتّبة بالثقة، ودون العتبة = لا
//    توجيه. الكيانات تُحلّ داخل المعالجات: المجموعة بالاسم (حرفياً
//    ثم ضبابياً)، والشهر بعبارات ثابتة أو اسم شهر أو YYYY-MM،
//    والفترة الصريحة بصيغة «من <تاريخ> إلى <تاريخ>»، وأعداد الغياب
//    أرقاماً أو حروفاً. متابعة مجتزأة قصيرة تُستكمل من سياق آخر
//    طلب في المحادثة. تعليم الواجب الحر يبقى إرشاداً للصيغة
//    المنمّطة فقط (حارس تنفيذي لا يعترض أسئلة القراءة).
// ٣) الغموض أو غياب كيان لازم = إجابة توضيحية بخيارات سريعة (أزرار
//    بأسماء الكيانات — لا تخمين)، وأي إدخال آخر = إجابة مصممة بشبكة
//    القدرات أزراراً — لا خطأ خام ولا فهم مزيّف ولا جُمل عجز (تصحيح
//    المالك 2026-12-03: المساعد تفاعلي بأزرار وخيارات سريعة).
//    الإجراءات تمرّ بآلة التأكيد نفسها (اقتراح ← هاش ← تأكيد).
// ٤) الجيل التالي (أمر المالك 2026-12-04 — فوق إعادة هيكلة #309):
//    • قدرات مركّبة: ملخص اليوم (daily_brief)، تقرير مجموعة يجمع
//      الحصص والواجب والمتأخرات (group_report)، ومقارنة مجموعتين
//      (compare_groups) — تركيب فوق نفس الجالبيات ودوال compute،
//      وبواباتها تقاطع صلاحيات مجالاتها (لا توسيع أبداً).
//    • مهام متسلسلة بتأكيد واحد مجمّع (batch_actions): تعادل نيّات
//      إجراء فقط يُبنى حزمة خطوات تُقترح وتُؤكَّد مرة واحدة بنفس
//      آلة الهاش، وبوابتها صلاحية كل خطوة على حدة.
//    • فهم أعمق: إحالة مجموعة («والمجموعة التانية؟» = الطلب السابق
//      بمجموعة جديدة)، وتصحيح ذاتي («لا قصدي…»)، ومتابعة شهر تعود
//      لأحدث طلب شهري النطاق ولو تباعدت الأسئلة.
//    • اقتراحات متابعة بعد كل قراءة: خيارات «التالي المحتمل» من
//      سجل النوايا نفسه في حقل options الإضافي على رد القراءة.
// ٥) جولة التطوير الثانية (أمر المالك 2026-12-04 «كمّل تطوير في
//    الشات» — فوق الجيل التالي):
//    • حزمة جزئية آمنة: خطوة ناقصة الكيان (تخطيطاً أو تأكيداً)
//      تُعلَن مُتخطّاة بسببها في المعاينة والنتيجة ويُنفَّذ الباقي —
//      لا إسقاط للكل ولا نجاح صامت (سدّ فجوة #315 المعلنة).
//    • جدولة متكررة بطلب واحد: توليد شهور متتالية (حتى 3) أو
//      لمجموعتين في حزمة توليد واحدة بتأكيد واحد.
//    • بحث موحّد (entity_search): طالب/مجموعة/حصة قادمة من سؤال
//      واحد بمطابقة ضبابية — قراءة مركّبة ببوابة تقاطع كالمعتاد.
//    • قواعد تنبيه شرطية محفوظة (0123): «لو غاب… بلّغني» تُحفظ
//      بتأكيد صريح وتُقيَّم قراءةً عند الطلب (alert_status وملخص
//      اليوم) — لا إرسال تلقائي. وتذكيرات متابعة (create_reminder)
//      تظهر في ملخص يوم استحقاقها. وتلخيص محادثة («لخّص اللي
//      عملناه») من طلبات الحوار مصنّفة بنواياها.
//    • اقتراحات متابعة واعية بالبيانات: تذكير/تنبيه لا يُقترحان
//      إلا حين توجد نتيجة تستحق المتابعة فعلاً.
// ٦) الجولة الثالثة (أمر المالك 2026-12-04 «خوارزمية أقوى» +
//    توسعة «خلي الجولة أعمق») — فوق التسجيل الاحتمالي نفسه:
//    • صرف أعمق: تجذيع جذري (rootArabicToken) بجانب الخفيف +
//      أناغرام الحروف + ثلاثيات الحروف في التشابه الغني — صيغ
//      الاشتقاق وقلب الحروف والأخطاء القاسية تُقرأ كأصولها.
//    • تسجيل واعٍ بالكيانات: نية كياناتها (مجموعة/شهر/نطاق) حاضرة
//      فعلاً في بيانات المدرّس تُرجَّح، ونية بلا كيانها الإلزامي
//      تُخفَّض (entityBoosts/entityRequired في السجل).
//    • نطاق نفي وشرط: «مش عايز الغايبين، عايز…» يُخمّد المنفيّ،
//      واستثناء «إلا مجموعة X» يُصفّي ملخص اليوم ويفنّد الطلبات
//      الكمّية على الباقيات بدل تنفيذها على المستثناة نفسها.
//    • تواريخ نسبية كاملة: امبارح/من N يوم/الاسبوع ده/أول الشهر
//      تُحلّ لنطاقات فعلية في استعلام التحصيل.
//    • حلقة تعلّم من التصحيحات (0124): تصحيح المدرّس الناجح يُحفظ
//      إشارة (من نية ← إلى نية، بلا أي نص أو بيانات شخصية) ويحسم
//      تعادلاته المتكررة في جلساته التالية بلا إعادة سؤال.
//    القياس ثلاثي: أساسية (136) + خصومية مولّدة بموجتين تصاعديتين
//    (scripts/assistant-adversarial-battery.mjs) + قياس تعلّم فعلي
//    بسيناريوهات «صحّح مرة → اسأل تاني» داخل البطارية الخصومية.
// ----------------------------------------------------------------------------

export interface DeterministicPlannerDeps {
  /** مجموعات السنتر (اسم + معرّف) لحلّ المجموعة بالاسم — فشلها = قائمة فارغة */
  loadGroups: (teacherId: string) => Promise<{ id: string; name: string }[]>
  /**
   * طلاب السنتر (اسم + موبايل) لكشف التكرار قبل اقتراح إضافة — غيابها
   * أو فشلها = بلا كشف تكرار في التخطيط، ويبقى حارس التنفيذ في
   * executeAction (لا إضافة مكررة صامتة في أي حال).
   */
  loadStudents?: (teacherId: string) => Promise<StudentRow[]>
  /** ساعة قابلة للحقن (افتراضياً Date.now) لعبارات «الشهر ده/اللي فات/الجاي» */
  now?: () => number
  /**
   * إشارات تعلّم التصحيحات المحفوظة للمدرّس (مهاجرة 0124) — غياب
   * الاعتمادية أو فشلها = لا انحياز متعلَّماً في هذا الطلب
   */
  loadIntentCorrections?: (teacherId: string) => Promise<IntentCorrectionSignal[]>
  /**
   * حفظ إشارة تصحيح واحدة (من نية إلى أخرى) — تُستدعى عند نجاح
   * خطوة تصحيح ذاتي بنية مختلفة عن فائز الطلب الأصلي
   */
  recordIntentCorrection?: (
    teacherId: string,
    fromIntent: SimilarityIntent,
    toIntent: SimilarityIntent,
  ) => Promise<void>
  /**
   * ذاكرة المدرّس الدائمة (0131) لحلّ «انسَ…» على البنود المحفوظة
   * فعلياً (مطابقة بالمفتاح/القيمة) — غيابها أو فشلها = قائمة فارغة
   * فيسقط النسيان الحرّ لرد مصمم بدل حذف أعمى.
   */
  loadTeacherMemory?: (teacherId: string) => Promise<TeacherMemoryRow[]>
}

const ARABIC_INDIC_DIGITS = '٠١٢٣٤٥٦٧٨٩'
const EASTERN_ARABIC_DIGITS = '۰۱۲۳۴۵۶۷۸۹'

/**
 * تطبيع نص عربي للمطابقة الحتمية: الأرقام العربية/المشرقية → لاتينية،
 * حذف التشكيل والتطويل، توحيد الهمزات (إ/أ/آ→ا) والتاء المربوطة (ة→ه)
 * والألف المقصورة (ى→ي) والهمزة على نبرة/واو (ئ→ي، ؤ→و). الكلمات
 * المفتاحية في هذا المخطط مكتوبة بصورتها المُطبَّعة.
 */
export function normalizeArabicText(input: string): string {
  return input
    .replace(/[٠-٩]/g, (d) => String(ARABIC_INDIC_DIGITS.indexOf(d)))
    .replace(/[۰-۹]/g, (d) => String(EASTERN_ARABIC_DIGITS.indexOf(d)))
    .replace(/[ً-ٰٟ]/g, '')
    .replace(/ـ/g, '')
    .replace(/[إأآ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/ى/g, 'ي')
    .replace(/ئ/g, 'ي')
    .replace(/ؤ/g, 'و')
    .replace(/\s+/g, ' ')
    .trim()
}

function includesAnyArabic(norm: string, keywords: string[]): boolean {
  return keywords.some((k) => norm.includes(k))
}

// ============================================================================
// طبقة النقحرة (فرانكو/Arabizi → عربي) — جولة بوس الداخلية 2026-12-04
// ----------------------------------------------------------------------------
// فجوة موثقة من الجولة التالتة: الأسئلة المكتوبة بحروف لاتينية («meen
// gheeb kteer?») كانت تسقط كلها للرد المصمم لأن محرك التصنيف عربي
// الحروف. الطبقة دي طبقة تطبيع قبل التصنيف فقط: كلمات فرانكو الشائعة
// من قاموس صريح أولًا، وباقي الرموز اللاتينية بقواعد نقحرة مصرية
// (أزواج حرفية ثم أرقام-حروف ثم حروف مفردة)، والمطابقة الضبابية
// القائمة تمتص بقايا التقريب. الرموز العربية والأرقام الصرفة تمر
// كما هي — فلا أثر على أي صياغة عربية قائمة.
// ============================================================================
const FRANCO_WORDS: Record<string, string> = {
  meen: 'مين', min: 'مين', elly: 'اللي', eli: 'اللي', ele: 'اللي',
  lessa: 'لسه', lesa: 'لسه', enaharda: 'النهارده', elnaharda: 'النهارده',
  ennaharda: 'النهارده', hesa: 'حصه', hessa: 'حصه', hesas: 'حصص',
  hessas: 'حصص', hasalt: 'حصلت', hasalna: 'حصلنا', hasaltu: 'حصلت',
  // مفردات حدّ ملخص اليوم × الحصص (بند تحسينات ٣): «ملخص» بصيغها
  // الفرانكو الشائعة لا تبلغه النقحرة الحرفية (ص لا تأتي من s)،
  // وملكيّات الحصص/الجدول (حصصي/جدولي) بصيغها اللاتينية
  molakhas: 'ملخص', mola5as: 'ملخص', mola9as: 'ملخص',
  hesasi: 'حصصي', hesasy: 'حصصي', gadwal: 'جدول', gadwali: 'جدولي',
  gadwaly: 'جدولي',
  gamalt: 'جمعت', gama3t: 'جمعت', gama3na: 'جمعنا', lamet: 'لميت',
  feloos: 'فلوس', floos: 'فلوس', felos: 'فلوس', erad: 'ايراد',
  wageb: 'واجب', elwageb: 'الواجب', wageeb: 'واجب',
  sallem: 'سلم', salem: 'سلم', yisallem: 'يسلم',
  mota2akher: 'متاخر', mot2akher: 'متاخر', motaakher: 'متاخر',
  '3andi': 'عندي', '3andy': 'عندي', '3andena': 'عندنا',
  ghaibeen: 'غايبين', ghaybeen: 'غايبين', ghaib: 'غايب', ghaieb: 'غايب',
  eftker: 'افتكر', eftkr: 'افتكر', eftakar: 'افتكر', ensa: 'انسي',
  faker: 'فاكر', fakr: 'فاكر', nadiny: 'ناديني', nadeeny: 'ناديني',
  khaleek: 'خليك', zakerty: 'ذاكرتي', zakertak: 'ذاكرتك',
  '3any': 'عني', '3anny': 'عني',
  dafa3: 'دفع', dafa3t: 'دفعت', daf3: 'دفع', madfa3sh: 'مدفعش',
  dafa3etsh: 'دفعتش', dafa3et: 'دفعت', madfa3etsh: 'مدفعتش',
  dafa3o: 'دفعو', madfa3osh: 'مدفعوش', gheebt: 'غيبت',
  ma: 'ما', da: 'دا', de: 'دي', eh: 'ايه', kam: 'كام', kteer: 'كتير',
  kter: 'كتير', aktar: 'اكتر', aktr: 'اكتر', marat: 'مرات', marra: 'مره',
  elshahr: 'الشهر', elshaher: 'الشهر', shahr: 'شهر', bokra: 'بكره',
  embare7: 'امبارح', emabare7: 'امبارح', imbarah: 'امبارح',
  sallemo: 'سلمو', salemo: 'سلمو', masallemsh: 'مسلمش',
  ma7adesh: 'محدش', ay: 'اي', hwa: 'هو', heya: 'هي', men: 'من',
  taqs: 'طقس', eltaqs: 'الطقس',
  '7asalt': 'حصلت', '7asalna': 'حصلنا', '7asaltu': 'حصلت',
  // الجولة الخامسة — تعميق الفرانكو: 8=غ صريحة، وصيغ أفعال/أسماء
  // النوايا الكبرى التي كانت حروفها الصوتية (a/e/o) تُشوّهها النقحرة
  // الحرفية («موتاءاخراين» بدل «متاخرين»)، وكلمات إحالة/سياق للمتابعات
  '8ayeb': 'غايب', '8aybeen': 'غايبين', '8aib': 'غايب',
  byet8ayab: 'بيتغيب', yet8ayab: 'يتغيب', bet8ayab: 'بتغيب',
  mota2akhereen: 'متاخرين', mota2akhreen: 'متاخرين',
  mota2akheren: 'متاخرين',
  ma7adarsh: 'محضرش', mahadarsh: 'محضرش', ma7adrsh: 'محضرش',
  '7adar': 'حضر',
  dawwar: 'دور', dawar: 'دور', '3ala': 'علي', '3la': 'علي',
  '7esas': 'حصص', '7esa': 'حصه',
  beta3t: 'بتاعت', beta3: 'بتاع', beta3ty: 'بتاعتي',
  ba2y: 'باقي', ba2i: 'باقي', elba2y: 'الباقي',
  walled: 'ولد', walad: 'ولد', deef: 'ضيف',
  asdi: 'قصدي', la2: 'لا', laa: 'لا',
}

const FRANCO_DIGRAPHS: [string, string][] = [
  ['sh', 'ش'], ['kh', 'خ'], ['gh', 'غ'], ['th', 'ث'], ['dh', 'ذ'],
  ['ch', 'تش'], ['ph', 'ف'], ['aa', 'ا'], ['ee', 'ي'], ['oo', 'و'],
  ['ou', 'و'], ['ie', 'ي'], ['ei', 'ي'],
]

const FRANCO_DIGITS: Record<string, string> = {
  '2': 'ء', '3': 'ع', '5': 'خ', '6': 'ط', '7': 'ح', '8': 'غ', '9': 'ص',
}

const FRANCO_LETTERS: Record<string, string> = {
  a: 'ا', b: 'ب', c: 'ك', d: 'د', e: 'ا', f: 'ف', g: 'ج', h: 'ه',
  i: 'ي', j: 'ج', k: 'ك', l: 'ل', m: 'م', n: 'ن', o: 'و', p: 'ب',
  q: 'ق', r: 'ر', s: 'س', t: 'ت', u: 'و', v: 'ف', w: 'و', x: 'كس',
  y: 'ي', z: 'ز',
}

function transliterateFrancoToken(token: string): string {
  const lower = token.toLowerCase()
  const known = FRANCO_WORDS[lower]
  if (known) return known
  // رقم صرف (عدد فعلي في السؤال) يبقى كما هو — طبقة الأعداد تقرأه.
  if (/^\d+$/.test(lower)) return lower
  let s = lower.replace(/['’]/g, '')
  for (const [from, to] of FRANCO_DIGRAPHS) s = s.split(from).join(to)
  let out = ''
  for (const ch of s) {
    if (ch >= '؀' && ch <= 'ۿ') {
      out += ch // حرف عربي ناتج من زوج حرفي
    } else if (FRANCO_DIGITS[ch]) {
      out += FRANCO_DIGITS[ch]
    } else if (FRANCO_LETTERS[ch]) {
      out += FRANCO_LETTERS[ch]
    } else if (/\d/.test(ch)) {
      out += ch
    }
  }
  return out
}

/**
 * نقحرة نص كامل: كل رمز لاتيني/مختلط يتحوّل لعربي، وباقي النص
 * (عربي/مسافات/ترقيم) يمر كما هو. تُستدعى قبل normalizeArabicText.
 */
export function transliterateFrancoText(input: string): string {
  if (!/[A-Za-z]/.test(input)) return input
  // بوابة إشارة: الطبقة لا تعمل على أي نص لاتيني عشوائي (إنجليزية
  // حقيقية/هراء) — لازم إشارة فرانكو واحدة على الأقل: كلمة من
  // القاموس، أو رمز مختلط رقم-حرف (dafa3/7asalt)، أو زوج حرفي
  // فرانكو (sh/kh/gh/th). بلا إشارة يمر النص كما هو.
  const tokens = input.match(/[A-Za-z0-9][A-Za-z0-9'’]*/g) ?? []
  const hasSignal = tokens.some((tok) => {
    const lower = tok.toLowerCase()
    return (
      lower in FRANCO_WORDS ||
      (/\d/.test(lower) && /[a-z]/.test(lower)) ||
      /(sh|kh|gh|th)/.test(lower)
    )
  })
  if (!hasSignal) return input
  return input.replace(
    /[A-Za-z0-9][A-Za-z0-9'’]*/g,
    (tok) => transliterateFrancoToken(tok),
  )
}

/**
 * نص القدرات المصمم (تصحيح المالك 2026-12-03): سطر عنوان واحد قصير —
 * القدرات نفسها أزرار في شبكة الخيارات (deterministicCapabilityOptions)
 * لا فقرات نصية، ولا صياغة عجز/عدم فهم في أي رد.
 */
export function deterministicCapabilitiesText(): string {
  return 'اختار إجراء من الأزرار دي أو اكتب طلبك زي أمثلتها — القراءات بتظهر فورًا، وأي تعديل بيظهر لك بطاقة تأكيد قبل التنفيذ.'
}

/**
 * ترتيب أولوية الاقتراحات (جولة التطوير السادسة — تنظيم الاقتراحات):
 * مصدر واحد لترتيب أي قائمة خيارات يعرضها المساعد — الأكثر احتمالاً
 * واحتياجاً يومياً أولاً (ملخص اليوم والقراءات المالية/الحضور، ثم
 * الواجب والحصص والتقارير، ثم البحث والتنبيهات، وأخيراً الكتابات).
 * تستخدمه شبكة القدرات وخيارات توضيح التعادل معاً فلا يختلف ترتيب
 * النية الواحدة بين سطحين.
 */
export const SUGGESTION_PRIORITY: Record<string, number> = {
  daily_brief: 0,
  unpaid_students: 1,
  absence_summary: 2,
  collection_summary: 3,
  homework_summary: 4,
  sessions_overview: 5,
  group_report: 6,
  compare_groups: 7,
  entity_search: 8,
  alert_status: 9,
  add_student: 10,
  generate_sessions: 11,
  set_homework: 12,
  create_alert_rule: 13,
  create_reminder: 14,
  help: 15,
}

/** رتبة خيار في ترتيب الأولوية — المجهول آخر النشط دائماً */
export function suggestionRank(id: string): number {
  return SUGGESTION_PRIORITY[id] ?? 90
}

/**
 * شبكة قدرات المساعد: كل نية حقيقية في المخطط زر نشط بصياغتها المثال
 * (من سجل نيّات التشابه نفسه فلا تنحرف عنه) مرتّبة بترتيب الأولوية
 * (SUGGESTION_PRIORITY) لا بترتيب إعلان السجل، والقدرات المخططة غير
 * المبنية بعد أزرار معطّلة بشارة «قريبًا» في الآخر دائماً — عرض مصمم
 * صادق بدل أي جملة «مقدرش» (قاعدة المالك: الفيتشر النايم حالة
 * مصممة لا خطأ).
 */
export function deterministicCapabilityOptions(): AssistantReplyOption[] {
  const active: AssistantReplyOption[] = INTENT_REGISTRY.filter(
    (s) => s.intent !== 'help',
  ).map((s) => ({ id: s.intent, label: s.label, message: s.example }))
  const all: AssistantReplyOption[] = [
    ...active,
    { id: 'set_homework', label: 'تعليم الواجب', message: 'علّم الواجب' },
    // قدرات نمطية (تُبنى من بنية الجملة لا من سجل النوايا): قاعدة
    // تنبيه غياب متكرر وتذكير متابعة — أزرار نشطة بصياغتيهما المثال.
    { id: 'create_alert_rule', label: 'تنبيه غياب متكرر', message: 'لو غاب طالب أكتر من 3 مرات بلّغني' },
    { id: 'create_reminder', label: 'تذكير متابعة', message: 'ذكّرني أتابع المتأخرين بكرة' },
    // ذاكرة دائمة (0131): الحفظ صيغة نمطية كالتنبيه الشرطي، فزرها
    // هنا — والعرض نية مسجّلة فوق (memory_list) فزره من السجل.
    { id: 'memory_remember', label: 'افتكر معلومة عني', message: 'افتكر إن' },
    // قدرات مخططة غير مبنية (تعليم الواجب بصياغة حرة — وثيقة
    // DETERMINISTIC-ASSISTANT §9: تحتاج حلّ كيانات من سياق المحادثة)
    { id: 'soon_set_homework_free', label: 'تعليم الواجب بصياغة حرة', disabled: true, badge: 'soon' },
    { id: 'soon_attendance_mark', label: 'تسجيل الحضور', disabled: true, badge: 'soon' },
    { id: 'soon_reminders', label: 'إرسال التذكيرات', disabled: true, badge: 'soon' },
    // تصدير/مشاركة نتائج الاستعلامات: اتبنت في العميل (أزرار نسخ/
    // مشاركة على بطاقة كل نتيجة — جولة التطوير الثانية) فلا زر شبكة
    // لها هنا: هي سلوك على النتيجة نفسها لا رسالة تُرسل.
  ]
  return all
    .map((o, i) => ({ o, i }))
    .sort((a, b) => {
      const da = a.o.disabled ? 1 : 0
      const db = b.o.disabled ? 1 : 0
      if (da !== db) return da - db
      const ra = suggestionRank(a.o.id)
      const rb = suggestionRank(b.o.id)
      return ra !== rb ? ra - rb : a.i - b.i
    })
    .map(({ o }) => o)
}

/** رد الإدخال غير المفهوم: سطر قصير يعرض الإجراء + شبكة القدرات أزراراً */
export function deterministicFallbackText(): string {
  return 'اختار إجراء من الأزرار دي، أو اكتب طلبك بصياغة زي أمثلتها:'
}

const AR_MONTH_NAMES: Record<string, number> = {
  يناير: 1,
  فبراير: 2,
  مارس: 3,
  ابريل: 4,
  مايو: 5,
  يونيو: 6,
  يوليو: 7,
  اغسطس: 8,
  سبتمبر: 9,
  اكتوبر: 10,
  نوفمبر: 11,
  ديسمبر: 12,
}

function monthKeyOf(year: number, month: number): string {
  return `${year}-${String(month).padStart(2, '0')}`
}

function currentMonthKey(nowMs: number): string {
  const d = new Date(nowMs)
  return monthKeyOf(d.getUTCFullYear(), d.getUTCMonth() + 1)
}

function shiftedMonthKey(year: number, month: number, delta: number): string {
  const d = new Date(Date.UTC(year, month - 1 + delta, 1))
  return monthKeyOf(d.getUTCFullYear(), d.getUTCMonth() + 1)
}

/**
 * عبارة الشهر في النص المُطبَّع → 'YYYY-MM' أو null (لا عبارة شهر).
 * الترتيب: صيغة YYYY-MM حرفية، عبارات نسبية (الجاي/اللي فات/ده)،
 * «شهر <رقم>»، ثم اسم شهر عربي (بالسنة الحالية ما لم تُذكر سنة صريحة).
 *
 * `preferFuture` (طلب المالك 2026-12-11): في المسارات المستقبلية
 * (توليد الحصص) الشهر اللي عدّى في السنة الحالية يُفهم على السنة
 * الجاية — «شهر فبراير» في ديسمبر = فبراير ٢٠٢٧. المسارات القرائية
 * (تحصيل/حصص) تبقى على السنة الحالية لأن السؤال فيها عن الماضي
 * الطبيعي، والفرق مقصود لا سهو.
 */
export function resolveMonthPhrase(
  norm: string,
  nowMs: number,
  opts?: { preferFuture?: boolean },
): string | null {
  const literal = norm.match(/(\d{4})-(\d{1,2})/)
  if (literal) {
    const m = Number(literal[2])
    if (m >= 1 && m <= 12) return monthKeyOf(Number(literal[1]), m)
  }
  const now = new Date(nowMs)
  const year = now.getUTCFullYear()
  const month = now.getUTCMonth() + 1
  if (/الشهر (الجاي|القادم|اللي جاي)/.test(norm)) return shiftedMonthKey(year, month, 1)
  if (/الشهر (اللي فات|الماضي|السابق)/.test(norm)) return shiftedMonthKey(year, month, -1)
  if (/الشهر (ده|الحالي)|هذا الشهر/.test(norm)) return monthKeyOf(year, month)
  // الجولة الثالثة: العبارة النسبية مشوّشة إملائياً («الشهر الجيا»،
  // «اللشهر الجاي»، «الشر الجاي») — الحرفي فوق يفشل عليها كلها.
  // مطابقة ضبابية على مستوى الكلمات: كلمة تشبه «الشهر» ثم كلمة
  // اتجاه (جاي/فات) في الكلمتين التاليتين بتشابه غني.
  {
    const tokens = similarityTokens(norm)
    const anchor = tokens.findIndex(
      (t) => richTokenSimilarity(t, 'الشهر') >= 0.7 || richTokenSimilarity(t, 'شهر') >= 0.75,
    )
    if (anchor >= 0) {
      const after = tokens.slice(anchor + 1, anchor + 3)
      if (after.some((t) => richTokenSimilarity(t, 'الجاي') >= 0.8 || t === 'القادم')) {
        return shiftedMonthKey(year, month, 1)
      }
      if (
        after.some(
          (t) =>
            richTokenSimilarity(t, 'فات') >= 0.8 ||
            richTokenSimilarity(t, 'الماضي') >= 0.8 ||
            richTokenSimilarity(t, 'السابق') >= 0.8,
        )
      ) {
        return shiftedMonthKey(year, month, -1)
      }
    }
  }
  const yearMatch = norm.match(/\b(20\d{2})\b/)
  const explicitYear = yearMatch ? Number(yearMatch[1]) : null
  // سنة الشهر المسمّى: الصريحة إن ذُكرت، وإلا الحالية — وفي المسار
  // المستقبلي وحده تتقدّم سنة إن كان الشهر قد فات في السنة الحالية.
  const monthYear = (m: number): number => {
    if (explicitYear !== null) return explicitYear
    if (opts?.preferFuture && m < month) return year + 1
    return year
  }
  const numeric = norm.match(/شهر\s+(\d{1,2})\b/)
  if (numeric) {
    const m = Number(numeric[1])
    if (m >= 1 && m <= 12) return monthKeyOf(monthYear(m), m)
  }
  for (const [name, m] of Object.entries(AR_MONTH_NAMES)) {
    if (norm.includes(name)) return monthKeyOf(monthYear(m), m)
  }
  return null
}

const DAY_MS = 86_400_000

function isoDateOf(ms: number): string {
  return new Date(ms).toISOString().slice(0, 10)
}

/** أيام منذ السبت (بداية الأسبوع المصري) لتاريخ لحظة معطاة */
function daysSinceSaturday(nowMs: number): number {
  return (new Date(nowMs).getUTCDay() + 1) % 7
}

/**
 * عبارة تاريخ نسبية في النص المُطبَّع → نطاق {from,to} فعلي أو null
 * (الجولة الثالثة): «امبارح» و«النهارده» و«بكرة» و«من N يوم» و«آخر
 * N يوم» و«الاسبوع ده/اللي فات/الجاي» (أسبوع يبدأ السبت) و«من أول
 * الشهر». تُستهلك في خطوة التحصيل (نطاق حقيقي في الاستعلام) وفي
 * سياق الكيانات للمصنّف. «من N يوم» = من N يوم فات لحد النهاردة،
 * و«آخر N يوم» = نافذة N يوم كاملة تنتهي النهاردة.
 */
export function resolveRelativeDateRange(
  norm: string,
  nowMs: number,
): { from: string; to: string } | null {
  const shift = (d: number) => isoDateOf(nowMs + d * DAY_MS)
  const today = shift(0)
  // حدود الكلمة بنظرة خلفية/أمامية لا بفراغات: علامة الاستفهام
  // الملتصقة («امبارح؟») كانت تكسر المطابقة فتسقط العبارة كلها
  if (/(?<![\p{L}\p{N}])(امبارح|امس)(?![\p{L}\p{N}])/u.test(norm)) {
    return { from: shift(-1), to: shift(-1) }
  }
  if (/(?<![\p{L}\p{N}])(بكره|غدا)(?![\p{L}\p{N}])/u.test(norm)) {
    return { from: shift(1), to: shift(1) }
  }
  if (/الاسبوع (اللي فات|الماضي)/.test(norm)) {
    const back = daysSinceSaturday(nowMs)
    return { from: shift(-(back + 7)), to: shift(-(back + 1)) }
  }
  if (/الاسبوع الجاي/.test(norm)) {
    const fwd = 7 - daysSinceSaturday(nowMs)
    return { from: shift(fwd), to: shift(fwd + 6) }
  }
  if (/الاسبوع (ده|الحالي)/.test(norm)) {
    return { from: shift(-daysSinceSaturday(nowMs)), to: today }
  }
  if (/من اول الشهر|اول الشهر/.test(norm)) {
    const d = new Date(nowMs)
    return { from: monthKeyOf(d.getUTCFullYear(), d.getUTCMonth() + 1) + '-01', to: today }
  }
  const lastN = norm.match(/(?:في\s+)?اخر\s+(\S+)\s+(يوم|ايام)/)
  if (lastN) {
    const n = /^\d+$/.test(lastN[1])
      ? Number(lastN[1])
      : (ARABIC_NUMBER_WORDS[lastN[1]] ?? null)
    if (n !== null && n >= 1 && n <= 90) return { from: shift(-(n - 1)), to: today }
  }
  const agoN = norm.match(/من\s+(\S+)\s+(يوم|ايام)/)
  if (agoN) {
    const n = /^\d+$/.test(agoN[1])
      ? Number(agoN[1])
      : (ARABIC_NUMBER_WORDS[agoN[1]] ?? null)
    if (n !== null && n >= 1 && n <= 90) return { from: shift(-n), to: today }
  }
  if (/من\s+يومين/.test(norm)) return { from: shift(-2), to: today }
  if (/من\s+اسبوع/.test(norm)) return { from: shift(-7), to: today }
  if (
    /(?<![\p{L}\p{N}])(النهارده|اليوم)(?![\p{L}\p{N}])/u.test(norm)
  ) {
    return { from: today, to: today }
  }
  return null
}

/** حدود شهر كاملة (أول يوم ← آخر يوم) لفترة التحصيل */
function monthDateRange(month: string): { from: string; to: string } {
  const [y, m] = month.split('-').map(Number)
  const lastDay = new Date(Date.UTC(y, m, 0)).getUTCDate()
  return { from: `${month}-01`, to: `${month}-${String(lastDay).padStart(2, '0')}` }
}

function parseDateToken(token: string): string | null {
  if (/^\d{4}-\d{2}-\d{2}$/.test(token)) return isIsoDate(token) ? token : null
  const m = token.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/)
  if (!m) return null
  const iso = `${m[3]}-${m[2].padStart(2, '0')}-${m[1].padStart(2, '0')}`
  return isIsoDate(iso) ? iso : null
}

/** فترة صريحة «من <تاريخ> إلى <تاريخ>» (ISO أو DD/MM/YYYY) أو null */
function parseExplicitDateRange(norm: string): { from: string; to: string } | null {
  const m = norm.match(/من\s+(\S+)\s+(?:الي|الى|لحد|حتي)\s+(\S+)/)
  if (!m) return null
  const from = parseDateToken(m[1])
  const to = parseDateToken(m[2])
  if (!from || !to || from > to) return null
  return { from, to }
}

function firstIntegerIn(norm: string): number | null {
  const m = norm.match(/\d+/)
  if (!m) return null
  const n = Number(m[0])
  return Number.isInteger(n) ? n : null
}

type GroupResolution =
  | {
      status: 'one'
      group: { id: string; name: string }
      /** الكلمة كما كتبها المدرّس حين جاء الحلّ من استرداد كيان مشوّش (الجولة السابعة) */
      recoveredFrom?: string
    }
  | { status: 'none' }
  | { status: 'many'; matches: { id: string; name: string }[] }

/**
 * حلّ المجموعة بالاسم داخل النص المُطبَّع: مطابقة الاسم الكامل (مُطبَّعاً)
 * داخل الأمر. مجموعة واحدة في السنتر كله = هي المقصودة حتماً (لا بديل).
 */
function resolveGroupByName(
  norm: string,
  groups: { id: string; name: string }[],
): GroupResolution {
  const matches = groups.filter((g) => {
    const name = normalizeArabicText(g.name)
    return name.length > 0 && norm.includes(name)
  })
  if (matches.length === 1) return { status: 'one', group: matches[0] }
  if (matches.length > 1) return { status: 'many', matches }
  if (groups.length === 1) {
    // مجموعة السنتر الوحيدة هي المقصودة ما لم يُسمِّ الأمر مجموعةً
    // أخرى صراحة: تسمية صريحة لا تطابقها = لا حلّ (سؤال توضيحي من
    // المعالج) — ممنوع التخمين الصامت على مجموعة لم تُذكر (عيب حي
    // من اختبار المالك 2026-12-04: «مجموعة السبت» نُفّذت على
    // مجموعة السنتر الوحيدة باسم مختلف تماماً).
    if (mentionsUnmatchedGroupName(norm, groups[0])) {
      // الجولة الثالثة: الاسم قد يكون حاضراً بترتيب معكوس («السبت
      // مجموعة») فلا تراه «ما بعد مجموعة» — الحلّ الضبابي العام
      // يلتقطه من أي موضع قبل إعلان عدم التطابق، وحارس العيب الحي
      // يبقى: اسم مختلف فعلاً لا يطابقه الضبابي فيبقى «لا حلّ»
      const fuzzy = fuzzyGroupResolution(norm, groups)
      if (fuzzy.status === 'one') return fuzzy
      // الجولة السابعة: استرداد كيان مشوّش في خانة التسمية الصريحة
      // («مجموعة ابست») قبل إعلان «لا حلّ» — بحراسه الصارمة داخله
      const recovered = distortedGroupRecovery(norm, groups)
      if (recovered) {
        return {
          status: 'one',
          group: recovered.group,
          recoveredFrom: recovered.written,
        }
      }
      return { status: 'none' }
    }
    return { status: 'one', group: groups[0] }
  }
  const fuzzy = fuzzyGroupResolution(norm, groups)
  if (fuzzy.status !== 'none') return fuzzy
  const recovered = distortedGroupRecovery(norm, groups)
  if (recovered) {
    return {
      status: 'one',
      group: recovered.group,
      recoveredFrom: recovered.written,
    }
  }
  return fuzzy
}

/**
 * هل يسمّي النص مجموعةً («مجموعة <اسم>») لا تطابق مجموعة معطاة؟
 * الاسم المذكور = حتى ٣ كلمات بعد «مجموعة»؛ المطابقة = أي كلمة منه
 * بتشابه غني ≥ 0.8 مع أي كلمة مميِّزة من اسم المجموعة المسجّلة.
 * لا تسمية أصلاً أو «مجموعة» بلا اسم بعدها = ليست تسمية مخالفة.
 */
/** إشارات إحالة عامة بعد «مجموعة» — ليست اسماً: تُتخطّى قبل حكم التسمية */
const GENERIC_GROUP_POINTERS: ReadonlySet<string> = new Set([
  'دي', 'ده', 'ديه', 'بتاعتي', 'بتاعتنا', 'بتاعته', 'بتاعتها',
])

function mentionsUnmatchedGroupName(
  norm: string,
  group: { id: string; name: string },
): boolean {
  const at = norm.indexOf('مجموعه')
  if (at < 0) return false
  const after = similarityTokens(norm.slice(at + 'مجموعه'.length)).slice(0, 3)
  if (after.length === 0) return false
  // «المجموعه دي حصصها امتى؟» إحالة عامة للمجموعة الوحيدة لا تسمية
  // مخالفة: من يسمّي مجموعة أخرى يقول «مجموعة السبت» مباشرة، أما
  // اسم إشارة/ملكية في أول ما بعد «مجموعة» فالعبارة كلها إحالة
  // عامة (الجولة الخامسة)
  if (GENERIC_GROUP_POINTERS.has(after[0])) return false
  const nameTokens = similarityTokens(normalizeArabicText(group.name)).filter(
    (t) => t !== 'مجموعه',
  )
  if (nameTokens.length === 0) return false
  return !after.some((t) =>
    nameTokens.some((nt) => richTokenSimilarity(t, nt) >= 0.8),
  )
}

/**
 * حلّ مجموعة ضبابي عند فشل المطابقة الحرفية: اسم المجموعة (منزوعاً
 * كلمة «مجموعة» العامة) يُقارن كلمةً كلمة بتشابه غني؛ اسم وحيد بدرجة
 * ≥ 0.8 ومتقدّم على أقرب منافس = هو المقصود (خطأ إملائي واحد في
 * اسم المجموعة لا يعود بصاحبه إلى حلقة توضيح). الغموض الحقيقي يبقى
 * «none» فيسأل المخطط كما كان.
 */
function fuzzyGroupResolution(
  norm: string,
  groups: { id: string; name: string }[],
): GroupResolution {
  const tokens = similarityTokens(norm)
  if (tokens.length === 0) return { status: 'none' }
  let best: { id: string; name: string } | null = null
  let bestScore = 0
  let secondScore = 0
  for (const g of groups) {
    const nameTokens = similarityTokens(normalizeArabicText(g.name)).filter(
      (t) => t !== 'مجموعه',
    )
    if (nameTokens.length === 0) continue
    let sum = 0
    for (const nt of nameTokens) {
      let b = 0
      for (const t of tokens) b = Math.max(b, richTokenSimilarity(t, nt))
      sum += b
    }
    const score = sum / nameTokens.length
    if (score > bestScore) {
      secondScore = bestScore
      bestScore = score
      best = g
    } else if (score > secondScore) {
      secondScore = score
    }
  }
  if (best && bestScore >= 0.8 && bestScore > secondScore) {
    return { status: 'one', group: best }
  }
  return { status: 'none' }
}

/**
 * مسافة تشويش بين كلمة مكتوبة وكلمة اسم مجموعة: داميرو-ليفنشتاين
 * على الصيغة الخام وعلى منزوعة «ال» التعريف معاً (الأصغر يحكم) —
 * بشرط أن يكون أطول الطرفين في الصيغة المحكوم بها ≥ ٤ أحرف، فلا
 * تُقارن كلمات قصيرة عارية تكون فيها الخطوة الواحدة كلمة أخرى.
 */
function groupNameDistortionDistance(a: string, b: string): number {
  const strip = (t: string) =>
    t.startsWith('ال') && t.length - 2 >= 3 ? t.slice(2) : t
  let best = Number.POSITIVE_INFINITY
  for (const [x, y] of [
    [a, b],
    [strip(a), strip(b)],
  ] as const) {
    if (Math.max(x.length, y.length) < 4) continue
    best = Math.min(best, damerauLevenshtein(x, y))
  }
  return best
}

/**
 * استرداد كيان مشوّش (الجولة السابعة): حين يفشل الحلّ الحرفي
 * والضبابي معاً، والاسم مكتوب في خانة التسمية الصريحة («مجموعة
 * <كلمة>»)، تُقارن الكلمة المكتوبة بأسماء المجموعات بمسافة تشويش
 * (قلب/حذف/إبدال — «ابست»/«استب» لـ«السبت» مسافة ٢). القبول
 * بشروط صارمة مجتمعة: مسافة ≤ ٢، ومرشّح وحيد يتقدّم أقرب منافس
 * بخطوة كاملة على الأقل (تعادل المسافة = غموض يبقى توضيحاً)،
 * وكلمة مكتوبة ≥ ٤ أحرف. وحرّاس فوقها:
 *   - خانة داخل ذيل استثناء («إلا مجموعة…») لا تُسترد أبداً:
 *     قراءة المستثناة هدفاً تقلب الطلب، فتبقى توضيحاً كما كانت.
 *   - إشارات الإحالة العامة («مجموعة دي») ليست اسماً فلا تُسترد.
 *   - اسم مختلف فعلاً (مسافة > ٢: «الشمس» لـ«السبت» = ٣) يبقى
 *     «لا حلّ» — حارس العيب الحي من الجولة الثالثة لا يُمسّ.
 * المستردّ يُعلَّم بـrecoveredFrom: القراءات تُنفَّذ مع سطر إظهار
 * فهم، والإجراءات تمرّ أصلاً ببطاقة اقتراح تعرض اسم المجموعة
 * المحلول قبل أي تنفيذ — فلا تخمين صامت في أي مسار.
 */
function distortedGroupRecovery(
  norm: string,
  groups: { id: string; name: string }[],
): { group: { id: string; name: string }; written: string } | null {
  const at = norm.indexOf('مجموعه')
  if (at < 0) return null
  const excl = norm.match(/(الا|ما عدا|ماعدا|غير)\s+/)
  if (excl && excl.index !== undefined && excl.index < at) return null
  const after = similarityTokens(norm.slice(at + 'مجموعه'.length)).slice(0, 3)
  if (after.length === 0) return null
  const slot = after[0]
  if (GENERIC_GROUP_POINTERS.has(slot) || slot.length < 4) return null
  let best: { id: string; name: string } | null = null
  let bestDist = Number.POSITIVE_INFINITY
  let secondDist = Number.POSITIVE_INFINITY
  for (const g of groups) {
    const nameTokens = similarityTokens(normalizeArabicText(g.name)).filter(
      (t) => t !== 'مجموعه',
    )
    if (nameTokens.length === 0) continue
    let d = Number.POSITIVE_INFINITY
    for (const nt of nameTokens) {
      d = Math.min(d, groupNameDistortionDistance(slot, nt))
    }
    if (d < bestDist) {
      secondDist = bestDist
      bestDist = d
      best = g
    } else if (d < secondDist) {
      secondDist = d
    }
  }
  if (best && bestDist <= 2 && secondDist >= bestDist + 1) {
    return { group: best, written: slot }
  }
  return null
}

/**
 * مجموعة مستثناة بصيغة «إلا/ما عدا/غير مجموعة X» أو null (الجولة
 * الثالثة): الاسم يُحلّ من ذيل النص بعد علامة الاستثناء فقط، وبشرط
 * ذكر «مجموعة» أو اسمها صراحة في الذيل — فلا تُقرأ المستثناة هدفاً
 * للطلب، ولا يبتلع «غير» الوصفي («فواتير غير مدفوعة») استثناءً وهمياً.
 */
export function parseExcludedGroup(
  norm: string,
  groups: { id: string; name: string }[],
): { id: string; name: string } | null {
  const m = norm.match(/(الا|ما عدا|ماعدا|غير)\s+/)
  if (!m || m.index === undefined) return null
  const tail = norm.slice(m.index)
  const named =
    tail.includes('مجموعه') ||
    groups.some((g) => {
      const name = normalizeArabicText(g.name)
      return name.length > 0 && tail.includes(name)
    })
  if (!named) return null
  const res = resolveGroupByName(tail, groups)
  return res.status === 'one' ? res.group : null
}

/**
 * استثناء كمّي في طلب مربوط بمجموعة واحدة («حصص كل المجموعات إلا
 * مجموعة السبت»): بقية واحدة = هي الهدف؛ بقية متعددة = خطوة اختيار
 * بينها بأزرار (المستثناة ليست بينها)؛ لا استثناء/لا كمّ = null
 * فيكمل الحلّ المعتاد.
 */
function groupExceptionStep(
  norm: string,
  groups: { id: string; name: string }[],
  messageFor: (groupName: string) => string,
): { step: PlannedStep } | { group: { id: string; name: string } } | null {
  const excluded = parseExcludedGroup(norm, groups)
  if (!excluded) return null
  if (!/(كل|جميع|كلها|كلهم)/.test(norm)) return null
  const remaining = groups.filter((g) => g.id !== excluded.id)
  if (remaining.length === 0) {
    return {
      step: {
        type: 'answer',
        text: `«${excluded.name}» هي المجموعة الوحيدة المسجلة — استثناؤها يلغي الطلب نفسه. اطلبه من غير استثناء وهنفّذه عليها.`,
      },
    }
  }
  if (remaining.length === 1) return { group: remaining[0] }
  return {
    step: {
      type: 'answer',
      text: `استثنيت «${excluded.name}» — اختار مجموعة من الباقي:`,
      options: remaining.map((g) => ({
        id: `group:${g.id}`,
        label: g.name,
        message: messageFor(g.name),
      })),
    },
  }
}

/**
 * سطر إظهار الفهم عند استرداد كيان مشوّش (الجولة السابعة): القراءة
 * تُنفَّذ على المرشّح المسترد، والسطر يعلن القراءة باسمها الصحيح
 * حتى يصحّح المدرّس إن أخطأت — فهم مُظهَر لا تخمين صامت.
 */
function recoveredGroupNote(res: GroupResolution): { note?: string } {
  return res.status === 'one' && res.recoveredFrom
    ? { note: `فهمت «${res.recoveredFrom}» على إنها «${res.group.name}».` }
    : {}
}

/** سؤال التوضيح عند غياب/غموض المجموعة — سطر قصير، والأسماء أزرار */
function groupClarificationText(
  groups: { id: string; name: string }[],
  res: GroupResolution,
): string {
  if (res.status === 'many') {
    return 'الاسم ده بيطابق أكتر من مجموعة — اختار واحدة من الأزرار دي:'
  }
  if (groups.length === 0) {
    return 'مفيش مجموعات مسجلة للسنتر ده لسه — سجّل مجموعة من صفحة المجموعات الأول.'
  }
  return 'محتاج اسم المجموعة في الأمر — اختار واحدة من الأزرار دي:'
}

/**
 * أزرار توضيح المجموعة: زر لكل مجموعة مرشّحة (المطابقات عند الغموض،
 * وكل المجموعات عند الغياب)، ورسالة كل زر أمر كامل باسم مجموعته —
 * ضغطه يعيد التخطيط فيصل للمقصودة مباشرة (نفس حلّ الكيانات).
 */
function groupClarificationOptions(
  groups: { id: string; name: string }[],
  res: GroupResolution,
  messageFor: (groupName: string) => string,
): AssistantReplyOption[] {
  const candidates =
    res.status === 'many' ? res.matches : res.status === 'none' ? groups : []
  return candidates.map((g) => ({
    id: `group:${g.id}`,
    label: g.name,
    message: messageFor(g.name),
  }))
}

/** خطوة توضيح المجموعة كاملة: سطر السؤال + أزرار المرشّحات */
function groupClarificationStep(
  groups: { id: string; name: string }[],
  res: GroupResolution,
  messageFor: (groupName: string) => string,
  textOverride?: string,
): PlannedStep {
  const options = groupClarificationOptions(groups, res, messageFor)
  return {
    type: 'answer',
    text: textOverride ?? groupClarificationText(groups, res),
    ...(options.length > 0 ? { options } : {}),
  }
}

/**
 * (D140) حلّ مجموعة حرفي لمسار إضافة الطالب: أي اسم مجموعة صريح لازم
 * يطابق حرفياً وإلا «مفيش» — ممنوع أي مطابقة ضبابية أو استرداد مشوّه
 * أو افتراضي «أول مجموعة»، لأن اختيار مجموعة لم يسمّها المدرّس = كتابة
 * بيانات في المكان الغلط (قرار سند 2026-12-07). المطابقة على النص
 * الأصلي (اللاتيني يفضل لاتيني: TEST-QA-G3).
 */
function resolveGroupStrict(
  text: string,
  groups: { id: string; name: string }[],
):
  | { status: 'one'; group: { id: string; name: string }; recoveredFrom?: string }
  | { status: 'many'; matches: { id: string; name: string }[] }
  | { status: 'none'; named: boolean } {
  const norm = normalizeArabicText(text)
  const matches = groups.filter((g) => {
    const name = normalizeArabicText(g.name)
    return name.length > 0 && norm.includes(name)
  })
  if (matches.length === 1) return { status: 'one', group: matches[0] }
  if (matches.length > 1) return { status: 'many', matches }
  // (D140) «مجموعة» نفسها قد تُكتب بغلطة («مجوعة») — الحضور يُقاس
  // بالتشابه لا بالحرف
  const named =
    norm.includes('مجموع') ||
    similarityTokens(norm).some((t) => richTokenSimilarity(t, 'مجموعه') >= 0.8)
  // (D140 — قرار سند 2026-12-07): استرداد الغلطة الإملائية **العربية فقط**،
  // وبمرشّح عربي واحد قريب جداً ووحيد. الأسماء اللاتينية حرفية بلا أي
  // استرداد (TEST-QA-G99 مش قريبة من TEST-QA-G3 بأي حال). أي استرداد
  // بيترجع مع recoveredFrom فيتعرض صريح كاستبدال في البروبوزال — استبدال
  // صامت ممنوع.
  if (named) {
    const arabicOnly = groups.filter((g) => !/[A-Za-z]/.test(g.name))
    if (arabicOnly.length > 0) {
      const tokens = similarityTokens(norm)
      const scored = arabicOnly
        .map((g) => {
          const nameTokens = similarityTokens(normalizeArabicText(g.name)).filter(
            (t) => t !== 'مجموعه' && t.length >= 3,
          )
          let best = 0
          for (const nt of nameTokens) {
            for (const t of tokens) best = Math.max(best, richTokenSimilarity(t, nt))
          }
          return { group: g, score: best }
        })
        .sort((a, b) => b.score - a.score)
      const top = scored[0]
      const second = scored[1]
      // مرشّح واحد قريب جداً ووحيد — أي منافس قريب = رفض وسؤال
      if (top && top.score >= 0.85 && (!second || second.score < 0.75)) {
        return {
          status: 'one',
          group: top.group,
          recoveredFrom: groupNameSegment(norm),
        }
      }
    }
  }
  return { status: 'none', named }
}

/** ما كتبه المدرّس بعد «مجموعة» (حتى ٣ كلمات) — لعرض الاستبدال صريحاً */
function groupNameSegment(norm: string): string {
  const words = norm.split(' ').filter(Boolean)
  const idx = words.findIndex((w) => richTokenSimilarity(w, 'مجموعه') >= 0.8)
  if (idx < 0) return ''
  return words
    .slice(idx + 1)
    .filter((w) => !['اسمها', 'اسمه', 'ال'].includes(w))
    .slice(0, 3)
    .join(' ')
}

const EGYPTIAN_PHONE_PATTERN = /01[0125][0-9٠-٩]{8}/

/** رقم موبايل مصري داخل النص الخام (أرقامه قد تكون عربية) أو null */
function extractEgyptianPhone(raw: string): string | null {
  const m = raw.match(EGYPTIAN_PHONE_PATTERN)
  if (!m) return null
  return normalizeArabicText(m[0])
}

/**
 * اسم الطالب من النص الخام (لا المُطبَّع — الاسم يُخزَّن كما كتبه المدرّس):
 * ما بعد «طالب/طالبة/طالباً» حتى علامة المجموعة («في/لـ/بـ مجموعة» أو
 * «مجموعة»)، بلا رقم الموبايل إن وُجد.
 */
export function extractAddedStudentName(raw: string): string {
  let rest: string
  const idx = raw.indexOf('طالب')
  if (idx >= 0) {
    rest = raw.slice(idx + 'طالب'.length)
    // ما يلتصق بـ«طالب» مباشرة (تاء طالبة/ألف تنوين طالباً) ليس من الاسم
    if (rest.startsWith('ة')) rest = rest.slice(1)
    else if (rest.startsWith('اً')) rest = rest.slice(2)
    else if (/^ا\s/.test(rest)) rest = rest.slice(1)
  } else {
    // الجولة الثالثة: «طالب» مشوّشة («طألب» بهمزة، «طابل» بقلب
    // حرفين) — البحث الحرفي يفشل فتضيع الصياغة كلها. مرساة ضبابية:
    // أول كلمة يطابق مُطبَّعها «طالب» بتشابه غني ≥ 0.85، والاسم ما
    // بعدها. (المسار الحرفي فوق يبقى هو الأصل لأي نص سليم.)
    let anchorEnd = -1
    for (const m of raw.matchAll(/\S+/g)) {
      const tok = normalizeArabicText(m[0].replace(/[؟?،,.]/g, ''))
      if (richTokenSimilarity(tok, 'طالب') >= 0.85) {
        anchorEnd = (m.index ?? 0) + m[0].length
        break
      }
    }
    if (anchorEnd < 0) {
      // (D140) صيغة قصيرة بلا كلمة «طالب»: «TEST-QA-A4 موبايل 0109…
      // في TEST-QA-G3» — الاسم هو ما قبل أول محدّد (موبايل/مجموعة)،
      // بعد نزع أفعال الأمر. بلا هذا كانت الصيغة تردّ «اكتب اسم
      // الطالب» رغم إن الاسم مكتوب صريح.
      rest = raw
    } else {
      rest = raw.slice(anchorEnd)
    }
  }
  // محدّدات المجموعة تُبحث في نسخة مطويّة الحروف (ة→ه، ى→ي، همزات→ا)
  // بنفس أطوال النص حرفاً بحرف — فإملاء «مجموعه» بالهاء (شائع جداً)
  // كان يفلت من محدّدات التاء المربوطة فيبتلع الاسمُ عبارةَ المجموعة
  // كلها (عيب حي من اختبار المالك 2026-12-04). القطع عند أبكر محدّد.
  const folded = rest.replace(/ة/g, 'ه').replace(/ى/g, 'ي').replace(/[إأآ]/g, 'ا')
  // لا اسم أصلاً: النص بعد «طالب» يبدأ بمحدّد المجموعة نفسه («ضيف
  // طالب في مجموعة السبت») — كان القطع يشترط موضعاً > 0 فتسرّبت
  // عبارة المجموعة كلها اسماً وهمياً يُقترح على المدرّس (وجدته جولة
  // التطوير الثانية أثناء بناء الحزمة الجزئية).
  const foldedTrimmed = folded.replace(/^\s+/, '')
  if (
    foldedTrimmed.startsWith('في مجموعه') ||
    foldedTrimmed.startsWith('لمجموعه') ||
    foldedTrimmed.startsWith('بمجموعه') ||
    foldedTrimmed.startsWith('مجموعه')
  ) {
    return ''
  }
  let cut = -1
  // (D140) حدود الموبايل: «وموبايله/موبايله/موبايل/ورقمه/رقمه/تليفونه»
  // كانت بتلزق في الاسم («TEST-QA-A1 وموبايله»). القطع عند أبكرها قبل
  // فحص محدّدات المجموعة.
  for (const marker of [
    ' وموبايله',
    ' موبايله',
    ' وموبايل',
    ' موبايل',
    ' ورقمه',
    ' رقمه',
    ' وتليفونه',
    ' تليفونه',
  ]) {
    const at = folded.indexOf(marker)
    if (at > 0 && (cut < 0 || at < cut)) cut = at
  }
  // (D140) «في <اسم المجموعة>» بلا كلمة «مجموعة» (صيغة أزرار الاختيار)
  // كانت بتتسرّب في الاسم: «TEST-QA-A6 في TEST-QA-G3».
  for (const marker of [' في ', ' لمجموعه', ' بمجموعه', ' مجموعه']) {
    const at = folded.indexOf(marker)
    if (at > 0 && (cut < 0 || at < cut)) cut = at
  }
  // الجولة الثالثة: محدّد مجموعة مشوّش («مجموعت» بتاء مفتوحة،
  // «مجموة» بحرف ساقط) يفلت من المحدّدات الحرفية فيبتلع الاسمُ
  // العبارةَ — قطع ضبابي عند أول كلمة تشبه «مجموعه» ≥ 0.8 (مع حرف
  // الجر المنفصل قبلها إن وُجد)، والأبكر من القطعين هو الحاكم.
  {
    let offset = 0
    for (const tok of folded.split(' ')) {
      if (tok && richTokenSimilarity(tok, 'مجموعه') >= 0.8) {
        let at = offset
        const before = folded.slice(0, offset).trimEnd()
        if (/(^|\s)(في|ل|ب)$/.test(before)) {
          at = before.length - (before.split(' ').pop()?.length ?? 0)
        }
        // المحدّد في أول النص (بعد حرف الجر مباشرة) = لا اسم أصلاً —
        // نفس قاعدة المسار الحرفي فوق بنسختها الضبابية
        if (at <= 0) return ''
        if (cut < 0 || at < cut) cut = at
        break
      }
      offset += tok.length + 1
    }
  }
  if (cut > 0) rest = rest.slice(0, cut)
  const cleaned = rest
    .replace(EGYPTIAN_PHONE_PATTERN, ' ')
    .replace(/\s+/g, ' ')
    .replace(/^[،,.\s]+|[،,.\s؟?]+$/g, '')
    .trim()
  // كلمات حشو تسبق الاسم في الصياغات الحرة («طالب جديد اسمه كريم»)
  // ليست من الاسم نفسه — تُنزع من أوله فقط وبقاء كلمة واحدة على الأقل
  const parts = cleaned.split(' ')
  while (
    parts.length > 1 &&
    ['جديد', 'جديده', 'اسمه', 'اسمها', 'باسم'].includes(normalizeArabicText(parts[0]))
  ) {
    parts.shift()
  }
  // (D140) أفعال الأمر في صيغة بلا «طالب» ليست اسماً
  while (
    parts.length > 1 &&
    ['ضيف', 'اضف', 'زود', 'سجل', 'حط', 'انشا', 'دخل', 'اضافه', 'جديد'].includes(
      normalizeArabicText(parts[0]),
    )
  ) {
    parts.shift()
  }
  return parts.join(' ')
}

/** إرشاد تعليم الواجب الحر — نص واحد ثابت للطبقة المنمّطة */
export function setHomeworkGuidanceText(): string {
  return 'تعليم الواجب بيتم من نتيجة ملخص الواجب نفسه: اطلب ملخص واجب المجموعة الأول وعلّم من نتيجته — أو بالصيغة المنمّطة set-homework:<sessionId>:<studentId>:<1|0>، وبيظهر لك بطاقة تأكيد قبل أي تنفيذ.'
}


/**
 * استخراج اسم شخص محتمل من سؤال قراءة (عيب 2026-12-11): «متأخرات محمد
 * احمد» كان يسقط على استعلام المركز كله. الكلمات الوظيفية وأسماء
 * النوايا تُطرح، والباقي يُعتبر مرشّح اسم — الحارس بعدها يقرر: تطابق
 * مؤكد → نتيجة الطالب، لا تطابق → سؤال «تقصد مين؟» بلا أي استعلام.
 */
const NAME_STOPWORDS = new Set([
  'متأخرات', 'متاخرات', 'متاخر', 'متأخر', 'عليه', 'عليها', 'عليهم', 'على',
  'غياب', 'غاب', 'غيابات', 'كتير', 'كتيرر', 'تحصيل', 'حصّلت', 'حصت', 'حصلت',
  'الشهر', 'شهر', 'النهارده', 'النهاردة', 'اليوم', 'امبارح', 'الاسبوع',
  'كام', 'قد', 'ايه', 'مين', 'اللي', 'الذي', 'من', 'في', 'عن', 'على',
  'الطالب', 'الطالبة', 'طالب', 'طلاب', 'الطلاب', 'المجموعة', 'مجموعة',
  'ملخص', 'اعرض', 'اعرضلي', 'عرض', 'قولي', 'قول', 'عايز', 'اريد', 'أريد',
  'بكام', 'فلوس', 'فلوسه', 'دفع', 'دفعات', 'المركز', 'دلوقتي', 'لو', 'سمحت',
  'ده', 'دي', 'هو', 'هي', 'فيه', 'فيهه', 'بس', 'كل', 'ولا', 'او', 'أو',
])

/**
 * مفردات المجال نفسها مش أسماء ناس: «الفواتير المستحقة بكام؟» كان الحارس
 * بيقراها اسم طالب ويرد «مفيش طالب اسمه…». وجود أي كلمة من دول في
 * المرشّح يعني السؤال مش سؤال اسم، فالحارس ما يشتغلش والنية تروح لمسارها.
 */
const NAME_DOMAIN_TOKENS = new Set([
  'فواتير', 'الفواتير', 'فاتوره', 'الفاتوره', 'فاتورة', 'الفاتورة',
  'مستحق', 'المستحق', 'مستحقه', 'المستحقه', 'مستحقات', 'المستحقات',
  'مبلغ', 'المبلغ', 'اجمالي', 'الاجمالي', 'رصيد', 'الرصيد', 'ارصده', 'الارصده',
  'مدفوع', 'المدفوع', 'مدفوعات', 'المدفوعات', 'دفعه', 'الدفعه',
  'تحصيلات', 'التحصيلات', 'مديونيه', 'المديونيه', 'ديون', 'الديون',
  'اقساط', 'الاقساط', 'حضور', 'الحضور', 'غيابات', 'الغيابات',
  'واجبات', 'الواجبات', 'حصص', 'الحصص', 'درجات', 'الدرجات',
  'امتحانات', 'الامتحانات', 'تقرير', 'التقرير', 'ملخص', 'الملخص',
  'احصائيات', 'الاحصائيات', 'بيانات', 'البيانات', 'حساب', 'الحساب',
  'مركز', 'المركز', 'جدول', 'الجدول', 'مجموعات', 'المجموعات',
  'مجموعه', 'المجموعه', 'مجموعة', 'المجموعة', 'حصه', 'الحصه', 'واجب', 'الواجب',
  'بتاع', 'بتاعت', 'بتوع', 'كده', 'كام', 'بكام',
])

export function extractNameCandidate(norm: string): string | null {
  const tokens = norm
    // علامات الترقيم العربية (؟ ، ؛ ٫ ٬ ۔) جوّه نطاق 0600-06FF، فلازم
    // تتشال قبل التقطيع وإلا «متأخرات؟» ما تطابقش «متأخرات» وتتحوّل اسم
    .replace(/[\u060C\u061B\u061F\u066B\u066C\u06D4]/g, ' ')
    .split(/\s+/)
    .map((t) => t.replace(/[^\u0600-\u06FF0-9a-zA-Z]/g, ''))
    .filter(Boolean)
  const rest = tokens.filter((t) => !NAME_STOPWORDS.has(t) && !/^\d+$/.test(t))
  if (rest.some((t) => NAME_DOMAIN_TOKENS.has(t))) return null
  if (rest.length === 0 || rest.length > 4) return null
  const joined = rest.join(' ')
  if (joined.replace(/\s/g, '').length < 3) return null
  return joined
}

/** أقرب الأسماء المرشّحة لاسم لم يطابق — تشابه رموز بسيط */
function nearestNames(candidate: string, names: string[], limit = 3): string[] {
  const candTokens = similarityTokens(candidate)
  const scored = names.map((name) => {
    const tokens = similarityTokens(name)
    const shared = candTokens.filter((t) => tokens.includes(t)).length
    const prefix = tokens.some((t) => t.startsWith(candTokens[0] ?? '\u0000')) ? 1 : 0
    return { name, score: shared * 2 + prefix }
  })
  return scored
    .filter((s) => s.score > 0)
    .sort((a, b) => b.score - a.score)
    .slice(0, limit)
    .map((s) => s.name)
}

/** خطوة قراءة المتأخرات — بناء واحد لكل مسارات التوجيه */
function unpaidReadStep(): PlannedStep {
  return { type: 'read', tool: 'unpaid_students', args: {} }
}

/** أعداد مكتوبة بالحروف (عامية وفصحى) — «خمس مرات» تُقرأ كالرقم 5 */
const ARABIC_NUMBER_WORDS: Record<string, number> = {
  // وحدة العدّ والمثنى: «مرة» (مره بعد التطبيع) = 1 و«مرتين» = 2 —
  // بلا هذين كان «غاب اكتر من مرتين» يسقط للحدّ الافتراضي 3
  مره: 1,
  مرتين: 2,
  حصتين: 2,
  جلستين: 2,
  واحد: 1,
  اتنين: 2,
  اثنين: 2,
  تلات: 3,
  تلاته: 3,
  ثلاث: 3,
  اربع: 4,
  اربعه: 4,
  خمس: 5,
  خمسه: 5,
  ست: 6,
  سته: 6,
  سبع: 7,
  سبعه: 7,
  تمن: 8,
  تمانيه: 8,
  تسع: 9,
  تسعه: 9,
  عشر: 10,
  عشره: 10,
}

/** أول عدد في النص: رقم صريح أولاً، وإلا عدد مكتوب بالحروف */
function firstNumberIn(norm: string): number | null {
  const digit = firstIntegerIn(norm)
  if (digit !== null) return digit
  for (const t of similarityTokens(norm)) {
    const n = ARABIC_NUMBER_WORDS[t] ?? ARABIC_NUMBER_WORDS[stemArabicToken(t)]
    if (n !== undefined) return n
  }
  return null
}

/**
 * خطوة قراءة الغياب — الحد من أول عدد في الأمر، وافتراضياً 3 كالنحو الحرفي.
 * «أكتر من 3» نصّاً صريحاً = مقارنة صارمة (> 3) لا «>= 3»: طالب غاب 3
 * بالظبط مابقاش إجابة سؤال «أكتر من 3» (عيب QA 2026-12-11).
 * وفترة زمنية في الأمر («الأسبوع ده»/«الشهر ده»/«امبارح») تتحول لنطاق
 * تواريخ حقيقي في القراءة بدل إجمالي كل الأوقات.
 */
function absenceReadStep(norm: string, nowMs: number): PlannedStep {
  const n = firstNumberIn(norm)
  const strict = /(اكتر|اكثر|فوق|يتعدي|عدي)\s*(من)?/.test(norm)
  const threshold = n !== null && n >= 1 ? n : 3
  const args: Record<string, unknown> = {
    min_absences: strict && n !== null && n >= 1 ? threshold + 1 : threshold,
  }
  const range = resolveRelativeDateRange(norm, nowMs)
  if (range) {
    args.from = range.from
    args.to = range.to
  }
  return { type: 'read', tool: 'absence_summary', args }
}

/** خطوة قراءة التحصيل: فترة صريحة، وإلا تاريخ نسبي، وإلا شهر العبارة، وإلا الشهر الحالي */
function collectionReadStep(norm: string, nowMs: number): PlannedStep {
  const explicit = parseExplicitDateRange(norm)
  if (explicit) return { type: 'read', tool: 'collection_summary', args: explicit }
  // الجولة الثالثة: «حصلت كام امبارح/من 3 ايام/الاسبوع ده» — نطاق
  // نسبي حقيقي في الاستعلام بدل تجاهله والسقوط لشهر كامل
  const relative = resolveRelativeDateRange(norm, nowMs)
  if (relative) return { type: 'read', tool: 'collection_summary', args: relative }
  const month = resolveMonthPhrase(norm, nowMs) ?? currentMonthKey(nowMs)
  return { type: 'read', tool: 'collection_summary', args: monthDateRange(month) }
}

/** صيغة سؤال (لا أمر تنفيذي): علامة استفهام أو أداة استفهام مصرية */
function looksLikeQuestion(raw: string, norm: string): boolean {
  if (/[؟?]/.test(raw)) return true
  return /^(مين|هل|ايه|كام|ليه|ازاي)\b/.test(norm) || /\s(مين|هل)\s/.test(norm)
}

const MONTH_NAME_STRIP = Object.keys(AR_MONTH_NAMES)

/**
 * عبارات الشهر تُنزع من سياق الطلب السابق عند استكمال متابعة: شهر
 * المتابعة نفسها (إن ذُكر) هو الحاكم، وشهر الطلب القديم ضجيج.
 */
function stripMonthPhrases(norm: string): string {
  let out = norm
    .replace(/الشهر (الجاي|القادم|اللي جاي|اللي فات|الماضي|السابق|ده|دا|الحالي)/g, ' ')
    .replace(/هذا الشهر/g, ' ')
    .replace(/شهر\s+\d{1,2}\b/g, ' ')
    .replace(/\b20\d{2}-\d{1,2}\b/g, ' ')
    .replace(/\b20\d{2}\b/g, ' ')
  for (const name of MONTH_NAME_STRIP) out = out.split(name).join(' ')
  return out.replace(/\s+/g, ' ').trim()
}

/** أسماء أدوات خطوات المخطط التي هي نفسها أسماء نيّات قابلة للتعلّم */
const STEP_TOOL_INTENTS: ReadonlySet<string> = new Set([
  'generate_sessions',
  'add_student',
  'unpaid_students',
  'absence_summary',
  'collection_summary',
  'homework_summary',
  'sessions_overview',
  'daily_brief',
  'group_report',
  'compare_groups',
  'entity_search',
  'alert_status',
  'memory_list',
])

/** نية خطوة مخطط منفَّذة (قراءة/إجراء بأداة مسمّاة كنيّة) أو null */
function intentOfPlannedStep(step: PlannedStep): SimilarityIntent | null {
  if (step.type !== 'read' && step.type !== 'action') return null
  return STEP_TOOL_INTENTS.has(step.tool) ? (step.tool as SimilarityIntent) : null
}

/** أعلى نية مصنّفة فوق عتبة التوجيه لنص مُطبَّع — أو null */
function topScoredIntent(norm: string): SimilarityIntent | null {
  const scored = scoreSimilarityIntents(norm)
  return scored.length > 0 && scored[0].score >= INTENT_ROUTE_CONFIDENCE
    ? scored[0].intent
    : null
}

/** نيّات تُقرأ بعبارات الشهر — متابعة الشهر تعود لآخر طلب منها */
const MONTH_SCOPED_INTENTS: ReadonlySet<SimilarityIntent> = new Set([
  'collection_summary',
  'sessions_overview',
  'generate_sessions',
])

/** نيّات مربوطة بمجموعة واحدة — تصلح هدفاً لإحالة «والمجموعة التانية؟» */
const GROUP_SCOPED_INTENTS: ReadonlySet<SimilarityIntent> = new Set([
  'homework_summary',
  'sessions_overview',
  'generate_sessions',
  'add_student',
  'group_report',
])

/** كلمات إحالة المجموعة الأخرى في الرسائل العارية */
const GROUP_REFERENCE_MARKERS: ReadonlySet<string> = new Set([
  'التانيه', 'الثانيه', 'الاخري', 'تانيه', 'تاني', 'الاخر',
])

/**
 * هل الرسالة إحالة مجموعة عارية؟ (الجولة الخامسة): كل كلماتها من
 * قاموس الإحالة فقط — «طب»/واو عطف/«مجموعة»/اسم مجموعة مسجّلة/
 * علامة «التانية» — وبها إشارة إحالة واحدة على الأقل (علامة أو اسم
 * مجموعة). أي كلمة طلب حقيقية («تقرير»، «حصص») تُخرجها من العُري
 * فلا تُختطف أسئلة جديدة كاملة بحجة السياق.
 */
function isBareGroupReference(
  norm: string,
  groups: { id: string; name: string }[],
): boolean {
  const tokens = similarityTokens(norm)
  if (tokens.length === 0 || tokens.length > 3) return false
  const nameTokens = new Set(
    groups.flatMap((g) => similarityTokens(normalizeArabicText(g.name))),
  )
  let hasSignal = false
  for (const t of tokens) {
    const bare = t.startsWith('و') && t.length > 2 ? t.slice(1) : t
    if (GROUP_REFERENCE_MARKERS.has(t) || GROUP_REFERENCE_MARKERS.has(bare)) {
      hasSignal = true
      continue
    }
    if (nameTokens.has(t) || nameTokens.has(bare)) {
      hasSignal = true
      continue
    }
    if (t === 'مجموعه' || bare === 'مجموعه' || t === 'طب' || bare === 'طب') {
      continue
    }
    return false
  }
  return hasSignal
}

/** كلمات متابعة «البقية» بعد قراءة محدودة بحدّ عددي */
const REMAINDER_MARKERS: ReadonlySet<string> = new Set([
  'باقي', 'الباقي', 'باقيين', 'الباقين', 'كلهم', 'الكل',
])

/**
 * هل الرسالة متابعة بقية صرفة؟ («والباقي؟»، «طب كلهم؟» — كلمة بقية
 * واحدة بعد نزع «طب» وواو العطف الملتصقة).
 */
function isRemainderFollowUp(norm: string): boolean {
  // «وال» قائمة بذاتها (نقحرة «wel» أو كتابة مفصولة) تُنزع كالعطف
  // الملتصق — فلا يبقى إلا كلمة البقية وحدها
  const tokens = similarityTokens(norm).filter(
    (t) => t !== 'طب' && t !== 'وال' && t !== 'و',
  )
  if (tokens.length !== 1) return false
  const t = tokens[0]
  const bare = t.startsWith('و') && t.length > 2 ? t.slice(1) : t
  return REMAINDER_MARKERS.has(t) || REMAINDER_MARKERS.has(bare)
}

/**
 * استكمال سياقي لرسالة مجتزأة: الرسالة القصيرة (≤ ٣ كلمات — شهر
 * وحده/اسم مجموعة وحده) التي لا تُصنَّف وحدها تُلحق بطلب مستخدم
 * سابق في المحادثة (منزوع عبارات الشهر) وتُصنَّف كمطلب واحد. رسالة
 * أطول لا تُستكمل أبداً: سؤال جديد مكتمل لا يُختطف بسياق قديم.
 * متابعة الشهر تحديداً (٤ كلمات بحد أقصى — «والشهر اللي فات؟») تعود
 * لأحدث طلب شهري النطاق في المحادثة ولو فصل بينهما سؤال آخر: ذاكرة
 * الجلسة أطول من «آخر رسالة فقط» (الجيل التالي).
 */
/**
 * علامات الاستكمال المحضة (عيب QA 2026-12-11): «كمّل»، «ملخص»،
 * «والتاني؟»، «طب»، «تمام» — رسالة لا تحمل طلباً جديداً بذاتها،
 * معناها «كمّل على اللي قبله». تُستخدم لاختيار آخر طلب **حقيقي** في
 * المحادثة بدل آخر رسالة، فلا تنكسر السلسلة بعد أول متابعة.
 */
const CONTINUATION_ONLY_MARKERS = new Set([
  'كمل', 'كمّل', 'ملخص', 'تمام', 'طيب', 'طب', 'ماشي', 'ايوة', 'ايوه', 'اه',
  'اوك', 'ok', 'وبعدين', 'وبعدها', 'التاني', 'التانيه', 'التانى', 'التالية',
  'الباقي', 'باقي', 'وكمان', 'وبس', 'يعني',
])

/** هل الرسالة علامات استكمال فقط (بلا طلب جديد)؟ */
function isContinuationOnly(norm: string): boolean {
  const tokens = similarityTokens(norm).filter((t) => t !== 'و' && t !== '؟')
  if (tokens.length === 0 || tokens.length > 4) return false
  return tokens.every((t) => {
    const bare = t.startsWith('و') && t.length > 2 ? t.slice(1) : t
    if (CONTINUATION_ONLY_MARKERS.has(t) || CONTINUATION_ONLY_MARKERS.has(bare)) return true
    // أجزاء عبارة الشهر («الشهر اللي فات») ليست طلباً جديداً بذاتها
    return /^(الشهر|شهر|اللي|اللى|فات|الماضي|السابق|الجاي|القادم|ده|دا|الحالي|كام|امتى|ايه)$/.test(
      bare,
    )
  })
}

/** آخر طلب مستخدم حقيقي في المحادثة (يتخطى رسائل الاستكمال المحضة) */
function lastMeaningfulUserTurn(history: ChatHistoryTurn[]): ChatHistoryTurn | null {
  for (let i = history.length - 1; i >= 0; i--) {
    const t = history[i]
    if (t.role !== 'user') continue
    const norm = normalizeArabicText(transliterateFrancoText(t.text))
    if (!norm) continue
    if (isContinuationOnly(norm)) continue
    return t
  }
  return null
}

function augmentWithHistory(raw: string, history: ChatHistoryTurn[]): string | null {
  const norm = normalizeArabicText(raw)
  // متابعة شهر قد تأتي بكلمة «شهر» عارية بلا أداة («wel shahr elly
  // fat?» بعد نقحرتها: «وال شهر اللي فات») — كلمة شهر مع اتجاه
  // (فات/جاي) تكفي علامةً كالعبارة الملتصقة (الجولة الخامسة)
  const monthFollowUp =
    norm.includes('الشهر') ||
    resolveMonthPhrase(norm, Date.now()) !== null ||
    (similarityTokens(norm).includes('شهر') &&
      /(فات|جاي|القادم|الماضي|السابق)/.test(norm))
  if (similarityTokens(norm).length > (monthFollowUp ? 4 : 3)) return null
  const userTurns = history.filter((t) => t.role === 'user')
  if (userTurns.length === 0) return null
  // آخر طلب حقيقي لا آخر رسالة: «كمّل» بعد «والتاني؟» كان يلتصق
  // بالمتابعة السابقة فيسقط الطلب الأصلي (عيب QA 2026-12-11)
  let prevUser = lastMeaningfulUserTurn(userTurns) ?? userTurns[userTurns.length - 1]
  if (monthFollowUp) {
    for (let i = userTurns.length - 1; i >= 0; i--) {
      // رسائل المحادثة السابقة قد تكون فرانكو هي الأخرى — نقحرتها
      // قبل التسجيل شرط أن يتعرف البحث على نيتها (الجولة الخامسة)
      const top = topScoredIntent(
        normalizeArabicText(transliterateFrancoText(userTurns[i].text)),
      )
      if (top && MONTH_SCOPED_INTENTS.has(top)) {
        prevUser = userTurns[i]
        break
      }
    }
  }
  const prev = stripMonthPhrases(
    normalizeArabicText(transliterateFrancoText(prevUser.text)),
  )
  if (!prev) return null
  return `${raw} ${prev}`
}

/**
 * بقايا رسالة تصحيح ذاتي («لا قصدي…»): المدرّس يصحّح طلبه السابق —
 * علامات التصحيح تُنزع ويبقى المقصود الجديد وحده، أو null إن لم تكن
 * الرسالة تصحيحاً. التصحيح لا يُنفّذ شيئاً بنفسه: بقاياه تُصنَّف
 * كأي طلب (وحدها أولاً، ثم مدموجة بالطلب السابق منزوع الشهر).
 */
function correctionRemainder(norm: string): string | null {
  if (!/(^|\s)(لا قصدي|قصدي|اقصد|غلط|مش دي|مش ده)(\s|$)/.test(norm)) return null
  const out = norm
    .replace(/لا قصدي/g, ' ')
    .replace(/\bقصدي\b/g, ' ')
    .replace(/\bاقصد\b/g, ' ')
    .replace(/\bغلط\b/g, ' ')
    .replace(/مش (دي|ده)/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
  return out && out !== norm ? out : null
}

// ----------------------------------------------------------------------------
// محرك تصنيف النوايا الاحتمالي (إعادة هيكلة بند 6 — أمر المالك
// 2026-12-03: «مش تحسينات جزئية — إعادة هيكلة كاملة من جوه»).
//
// التشخيص الذي بُنيت عليه إعادة الهيكلة (مقاس ببطارية الصياغات
// scripts/assistant-phrasing-battery.mjs — الأساس 85.2%):
// • الطبقة الحرفية القديمة: مطابقة substring بقائمة كلمات صغيرة ثابتة
//   وأولوية بترتيب الكود — لا ترتيب ولا ثقة، فتخسر أي صياغة بمرادف أو
//   تصريف أو خطأ إملائي غير مُدرج حرفياً، وتُسكت نية صحيحة لصالح من
//   سبقها في الكود (قراءة الحصص كانت تلتهم «حضّر حصص» و«مين مبيجيش
//   الحصص» لأن «حصص» تُفحص قبل الغياب/التوليد).
// • لا تجذيع صرفي: «المتأخرين» ≠ «متأخر» على مستوى الكلمة، والاحتواء
//   النصي كان يخفي العجز جزئياً فقط.
// • طبقة التشابه القديمة: ليفنشتاين وحده بحدّ كلمة مرتفع (0.72) يقتل
//   أخطاء الكلمات القصيرة والتبديلات، وعتبات (0.68/0.12) غير معايَرة.
// • المخطط كان يتجاهل سياق المحادثة كلياً (input.history لا تُقرأ):
//   أي متابعة مجتزأة («الشهر الجاي»، اسم مجموعة وحده) تسقط للرد العام.
// • استخراج الكيانات: أرقام مكتوبة بالحروف لا تُقرأ («خمس مرات» = 3
//   افتراضياً)، وحلّ المجموعة بالاسم حرفي فقط (خطأ واحد = حلقة توضيح).
//
// البنية الجديدة — إضافة نية = بيانات في السجل، لا كود متشابك:
// ١) سجل نوايا معلَن (INTENT_REGISTRY): لكل نية مجموعات مفاهيم مرجّحة
//    (AND — كل مجموعة شرط تأهُّل)، وبوابة أيٍّ منها (OR) عند الحاجة،
//    وإشارات داعمة ترفع الثقة ولا تؤهِّل وحدها، وقاعدة كبح معلَنة.
// ٢) درجة ثقة احتمالية: تغطية أدلّة مرجّحة — درجة كل مجموعة = أقوى
//    إشارة فيها (وزن الإشارة × تشابهها)، وثقة النية = المتوسط المرجّح
//    لمجموعاتها معدَّلاً باحتمالية الإشارات الداعمة. قرار بثلاث مناطق:
//    ثقة ≥ عتبة التوجيه وهامش واضح عن أقرب منافس = توجيه؛ ثقة عالية
//    بهامش ضيّق = توضيح ببدائل مرتّبة بالثقة؛ دونها = لا توجيه.
// ٣) تشابه كلمات غني: تجذيع عربي خفيف (سوابق/لواحق) + مسافة تحرير +
//    معامل ثنائيات الحروف (Dice) — يلتقط التصريفات والأخطاء والتبديل.
// ٤) تحليل عبارات مركّبة: تُسجَّل النية على النص كله وعلى كل عبارة
//    مفصولة بـ«و» العطف، وتُؤخذ الأقوى — سؤالان في رسالة يظهران
//    بديلين مرتّبين في التوضيح بدل إسكات أحدهما.
// نموذج الأمان لم يُمس: نفس الأدوات والصلاحيات، والكتابة لا تتم إلا
// باقتراح + تأكيد بالهاش — التحسين في الفهم فقط.
// ----------------------------------------------------------------------------

/** أسماء النيّات القابلة للتوجيه بالتصنيف الاحتمالي */
export type SimilarityIntent =
  | 'help'
  | 'generate_sessions'
  | 'add_student'
  | 'unpaid_students'
  | 'absence_summary'
  | 'collection_summary'
  | 'homework_summary'
  | 'sessions_overview'
  | 'daily_brief'
  | 'group_report'
  | 'compare_groups'
  | 'entity_search'
  | 'alert_status'
  | 'memory_list'

/** إشارة واحدة في سجل نية: نصها المُطبَّع ووزنها (قوة دليلها) */
interface IntentCueSpec {
  text: string
  weight: number
}

/** مجموعة مفاهيم: أقوى إشارة فيها هي درجة المجموعة */
interface IntentGroupSpec {
  weight: number
  cues: IntentCueSpec[]
}

interface IntentSpec {
  intent: SimilarityIntent
  /** مجموعات AND: كلها شرط تأهُّل (نية مركّبة = مفهوم + فعل) */
  groups: IntentGroupSpec[]
  /** بوابة OR اختيارية: مجموعة واحدة يكفي تجاوزها حدّ التأهُّل */
  anyOf?: IntentGroupSpec
  /** إشارات داعمة ترفع الثقة بوزن احتمالي — لا تؤهِّل وحدها أبداً */
  boosters: IntentCueSpec[]
  /** نوايا تُكبح حين تتأهّل هذه النية فوق عتبة التوجيه */
  suppresses?: SimilarityIntent[]
  /**
   * ترجيح واعٍ بالكيانات (الجولة الثالثة): عوامل رفع تُطبَّق على
   * الثقة حين يكون الكيان المطلوب حاضراً فعلاً في بيانات/نص الطلب
   * (مجموعة مذكورة أو محلولة، عبارة شهر، نطاق تاريخ) — فالنية التي
   * تملك كياناتها تتقدّم على منافسة بلا كيانات.
   */
  entityBoosts?: { group?: number; month?: number; range?: number }
  /**
   * كيان لا غنى عنه دلالياً (مجموعة لتقرير/مقارنة): غياب أي إشارة
   * له من النص يُخفّض الثقة (×0.85) — النية بلا كيانها ضجيج غالباً.
   */
  entityRequired?: 'group'
  /** اسم النية ومثالها في توضيح التعادل وشبكة القدرات */
  label: string
  example: string
}

const cue = (text: string, weight = 1): IntentCueSpec => ({ text, weight })
const grp = (cues: IntentCueSpec[], weight = 1): IntentGroupSpec => ({ weight, cues })

/**
 * سجل النوايا — المصدر الوحيد لبيانات التصنيف. إضافة نية جديدة =
 * إدخال هنا + معالج في جدول إرسال المخطط، بلا لمس منطق التسجيل.
 * كل النصوص بصورتها المُطبَّعة (ة→ه، ى→ي، ئ→ي، ؤ→و، إ/أ/آ→ا).
 */
export const INTENT_REGISTRY: IntentSpec[] = [
  {
    intent: 'help',
    groups: [
      grp([
        cue('مساعده'),
        cue('ساعدني'),
        cue('الاوامر'),
        cue('اوامر', 0.9),
        cue('ازاي استخدمك'),
        cue('بتعرف تعمل ايه'),
        cue('ايه اللي بتقدر'),
        cue('ايه اللي تقدر'),
        cue('تقدر تعمل ايه'),
        cue('انت تقدر تعمل ايه'),
        cue('ممكن تعمل ايه', 0.95),
        cue('قدراتك', 0.9),
      ]),
    ],
    boosters: [],
    label: 'المساعدة والقدرات',
    example: 'مساعدة',
  },
  {
    intent: 'generate_sessions',
    groups: [
      grp([cue('حصص'), cue('حصه'), cue('جلسات'), cue('جلسه'), cue('الحصص', 0.95)]),
      grp([
        cue('ولد'),
        cue('انشي'),
        cue('جهز'),
        cue('اعمل'),
        cue('طلع'),
        cue('نظم'),
        cue('حضر'),
        cue('اولد'),
        cue('انشا'),
        cue('سوي', 0.9),
      ]),
    ],
    boosters: [],
    suppresses: ['sessions_overview'],
    entityBoosts: { group: 0.2, month: 0.15 },
    label: 'توليد حصص',
    example: 'ولّد حصص مجموعة السبت الشهر الجاي',
  },
  {
    intent: 'add_student',
    groups: [
      grp([cue('طالب'), cue('طالبه'), cue('طلاب')]),
      grp([
        cue('اضف'),
        cue('ضيف'),
        cue('زود'),
        cue('سجل'),
        cue('دخل'),
        cue('انشا'),
        cue('حط'),
        cue('اضافه', 0.95),
        cue('ضيفلي', 0.9),
        cue('جديد', 0.85),
      ]),
    ],
    boosters: [],
    entityBoosts: { group: 0.2 },
    label: 'إضافة طالب',
    example: 'أضف طالب كريم سامي في مجموعة السبت',
  },
  {
    intent: 'unpaid_students',
    groups: [
      grp([
        cue('متاخر'),
        cue('متاخرين', 0.95),
        cue('مديون'),
        cue('مديونيه'),
        cue('ديون'),
        cue('المستحقات'),
        cue('دفعش'),
        cue('مدفعش'),
        cue('مدفعوش'),
        cue('اقساط'),
        cue('عليه فلوس'),
        cue('عليهم فلوس'),
        cue('لسه مدفع', 0.95),
        // «الفلوس لسه بره» = مستحقات عند الطلاب لم تُحصَّل — صياغة
        // عامية بلا أي كلمة من قاموس الدفع الصريح (الجولة الثالثة)
        cue('لسه بره', 0.9),
        cue('مخلصش', 0.9),
      ]),
    ],
    boosters: [cue('فلوس'), cue('عليه'), cue('لسه')],
    label: 'المتأخرات',
    example: 'مين عليه متأخرات؟',
  },
  {
    intent: 'absence_summary',
    groups: [
      grp([
        cue('غياب'),
        cue('غاب'),
        cue('غايب'),
        cue('الغايبين'),
        cue('غايبين', 0.95),
        cue('بيغيب'),
        cue('بيغيبوا', 0.95),
        cue('تغيب'),
        cue('متغيب'),
        cue('غيابات'),
        cue('انقطاع'),
        cue('محضرش', 0.95),
        cue('مبيجيش', 0.95),
        cue('مبيحضرش', 0.95),
        // نفي الحضور بالعامية: «مجاش» = لم يحضر — دليل غياب صريح كان
        // غائباً فخسرت الصياغة أمام «حصص» («مين مجاش الحصص؟»)
        cue('مجاش'),
        cue('ماجاش', 0.95),
        cue('مش بييجي', 0.95),
      ]),
    ],
    boosters: [cue('حضور'), cue('مرات'), cue('كتير')],
    // سؤال غياب واضح لا تخطفه قراءة الحصص لمجرد ذكر «حصص» فيه
    suppresses: ['sessions_overview'],
    label: 'الغياب',
    example: 'مين غاب أكتر من 3 مرات؟',
  },
  {
    intent: 'collection_summary',
    groups: [
      grp([
        cue('تحصيل'),
        cue('حصلت'),
        cue('المحصل'),
        cue('المحصله'),
        cue('جمعت'),
        cue('لميت'),
        cue('اتلمت', 0.95),
        cue('ايراد'),
        cue('ايرادات'),
        cue('قبضت'),
        cue('حصيله'),
        cue('اتحصل', 0.95),
      ]),
    ],
    boosters: [cue('شهر'), cue('كام'), cue('فلوس')],
    entityBoosts: { month: 0.2, range: 0.25 },
    label: 'التحصيل',
    example: 'حصّلت كام الشهر ده؟',
  },
  {
    intent: 'homework_summary',
    groups: [
      grp([
        cue('واجب'),
        cue('واجبات', 0.95),
        cue('تكليف'),
        cue('تكليفات', 0.95),
        cue('فروض'),
      ]),
    ],
    boosters: [cue('مجموعه')],
    entityBoosts: { group: 0.15 },
    label: 'واجب مجموعة',
    example: 'واجب مجموعة السبت',
  },
  {
    intent: 'sessions_overview',
    groups: [],
    anyOf: grp([
      cue('جدول'),
      cue('مواعيد'),
      cue('جلسات'),
      // «عندي حصه/حصص» عبارة الحصص الذاتية الكاملة («عندي حصه
      // النهارده؟» سؤال مواعيد لا ملخص يوم) — دليلها أقوى من «حصه»
      // العارية ومن «عندي النهارده» المتفرّقة في ملخص اليوم
      // (الجولة الخامسة — حالة فرانكو موثقة «3andi hesa enaharda?»)
      cue('عندي حصه', 1),
      cue('عندي حصص', 1),
      // «حصص» وحدها إشارة أضعف (قد تكون توليداً/غياباً) — وزنها أقل
      // فتخسر أمام نية كاملة الثقة وتفوز حين لا منافس أقوى منها
      cue('حصص', 0.85),
      cue('حصه', 0.85),
    ]),
    // سؤال حصص صريح لا يخطفه ملخص اليوم: دليل «عندي النهارده» في
    // daily_brief يُسجَّل بمطابقة كلمات مبعثرة (عندي + النهارده ولو
    // فصلت بينهما «حصه») فيبلغ 0.8875 ويغلب «حصه» (0.85) — فأي سؤال
    // موضوعه الحصص/الجدول/المواعيد ولو في إطار «النهارده» هو سؤال
    // حصص لا طلب ملخص، وملخص اليوم الحقيقي لا يذكر موضوعاً أصلاً
    // (نفس منطق كبح الغياب لقراءة الحصص في absence_summary)
    suppresses: ['daily_brief'],
    boosters: [],
    entityBoosts: { group: 0.2, month: 0.15 },
    label: 'حصص مجموعة',
    example: 'حصص مجموعة السبت الشهر ده',
  },
  {
    // ملخص اليوم الاستباقي: إشاراته عبارات «اليوم/النهارده» المركّبة
    // حتى لا تلتقط «ملخص واجب» أو «حصص النهاردة» وحدها
    intent: 'daily_brief',
    groups: [
      grp([
        cue('ملخص اليوم'),
        cue('ملخص النهارده', 0.95),
        cue('ملخص يومي', 0.95),
        // «عندي النهارده» بلا «ايه» وحدها: سؤال «ايه اخبار الطقس
        // النهارده؟» يشارك «ايه/النهارده» ولا يشارك «عندي/ملخص» —
        // فالدليل الحاكم هو اقتران «عندي» بـ«النهارده» لا أيٌّ منهما.
        // وزنها 0.85 لا أعلى (الجولة الخامسة): الاقتران المتفرّق حول
        // اسم حصص («عندي حصه النهارده») دليل أضعف من العبارة الملتصقة
        // — فحين يتوسّطهما «حصه» يفوز سؤال المواعيد بحقه، والملتصقة
        // وحدها («ايه عندي النهارده؟») تبقى فوق عتبة التوجيه مريحة
        cue('عندي النهارده', 0.85),
        cue('اجنده اليوم', 0.9),
        cue('برنامج اليوم', 0.85),
        // «يومي ماشي ازاي؟» — سؤال ملخص يومي عامي بلا لفظ «ملخص»:
        // عبارته مركّبة مميزة لا تصادف أسئلة الموضوعات المفردة
        cue('يومي ماشي', 0.9),
        // «ملخص» وحدها / «اعملي ملخص سريع» (عيب QA 2026-12-11): كانت
        // تسقط لشبكة القدرات أو تُلصق بالطلب السابق
        cue('ملخص', 0.8),
      ]),
    ],
    boosters: [cue('النهارده'), cue('اليوم')],
    label: 'ملخص اليوم',
    example: 'ملخص اليوم',
  },
  {
    // تقرير مجموعة مركّب: «تقرير» وحدها دليله — والتقرير يشمل الواجب
    // والحصص ضمناً فيكبح قراءتيهما المفردتين حين يتصدّر
    intent: 'group_report',
    // «report» اللاتينية إشارة خلط عربي-إنجليزي شائعة («عايز report
    // عن المجموعة») — بلا ها لا دليل عربي في الجملة أصلاً (الجولة ٣)
    groups: [grp([cue('تقرير'), cue('report', 0.9)])],
    boosters: [cue('مجموعه'), cue('شامل', 0.9)],
    suppresses: ['homework_summary', 'sessions_overview'],
    entityBoosts: { group: 0.3, month: 0.1 },
    entityRequired: 'group',
    label: 'تقرير مجموعة',
    example: 'تقرير مجموعة السبت',
  },
  {
    // مقارنة مجموعتين: طلبها لا تخدمه أي قراءة مفردة (لكل قراءة
    // مجموعة واحدة) — فحين تتأهّل بثقة تكبح القراءات المفردة التي
    // قد تخطف كلماتها («في الواجب»، «في الحضور»)
    intent: 'compare_groups',
    groups: [
      grp([
        cue('قارن'),
        cue('مقارنه', 0.95),
        cue('قارني', 0.9),
        cue('الفرق بين', 0.9),
      ]),
    ],
    boosters: [cue('واجب'), cue('حصص'), cue('حضور')],
    suppresses: ['absence_summary', 'homework_summary', 'sessions_overview'],
    entityBoosts: { group: 0.25 },
    entityRequired: 'group',
    label: 'مقارنة مجموعتين',
    example: 'قارن بين مجموعة السبت ومجموعة الاثنين',
  },
  {
    // بحث موحّد عن كيان (جولة التطوير الثانية): إشاراته أفعال البحث
    // الصريحة فقط — صيغة «فين + كيان» ليست هنا عمداً: كلمة «فين»
    // تتطابق ضبابياً مع «في» فتتسلل لأسئلة المواعيد والمقارنات،
    // فصيغتها تُعالج في مرحلة نمطية دقيقة في المخطط (planFeinSearch)
    // بشرط غياب «حصص» من السؤال.
    intent: 'entity_search',
    groups: [
      grp([
        cue('دور علي'),
        cue('ابحث'),
        cue('اوصل ل', 0.9),
      ]),
    ],
    boosters: [cue('طالب'), cue('مجموعه')],
    label: 'بحث بالاسم',
    example: 'دوّر على كريم سامي',
  },
  {
    // حالة التنبيهات المحفوظة (جولة التطوير الثانية): كلمة التنبيه
    // نفسها دليله — وإنشاء القاعدة الشرطي نمط بنيوي سابق للتوجيه
    // فلا يتصادم معها («بلّغني» لا تحتوي «تنبيه» أصلاً).
    intent: 'alert_status',
    groups: [
      grp([
        cue('تنبيهات'),
        cue('التنبيه'),
        cue('قواعد التنبيه', 0.95),
      ]),
    ],
    boosters: [cue('اخبار'), cue('وريني')],
    label: 'التنبيهات المحفوظة',
    example: 'ايه اخبار التنبيهات؟',
  },
  {
    // ذاكرة المدرّس الدائمة (0131): سؤال المدرّس عن اللي المساعد
    // فاكره عنه — «فاكر» دليله الأول. الحفظ/النسيان صيغ نمطية سابقة
    // للتوجيه (planMemory) فلا تصل هنا أصلاً.
    intent: 'memory_list',
    groups: [
      grp([
        cue('فاكر عني'),
        cue('فاكر ايه'),
        cue('ذاكرتك'),
        cue('اللي فاكره', 0.95),
        cue('فاكره عني', 0.95),
        cue('محفوظ عني', 0.9),
        // نص زر «ذاكرة المساعد عنك» نفسه (عيب QA 2026-12-11): الزر
        // كان يبعت الجملة فترجع شبكة القدرات فيدور في حلقة
        cue('ذاكره المساعد', 0.95),
      ]),
    ],
    boosters: [cue('وريني'), cue('ايه')],
    label: 'ذاكرة المساعد عنك',
    example: 'إنت فاكر عني إيه؟',
  },
]

/** حدّ تأهُّل مجموعة مفاهيم واحدة في محرك التصنيف */
const INTENT_GROUP_FLOOR = 0.55
/** عتبة التوجيه: ثقة الفائز الأدنى للتنفيذ/القراءة المباشرة */
export const INTENT_ROUTE_CONFIDENCE = 0.66
/**
 * هامش التعادل الأقصى بين الفائز وأقرب منافس: الفعلي = 10% من ثقة
 * الفائز بحدّ أدنى 0.08 وأقصى هذه القيمة — فإشارة مخفَّضة الوزن
 * (0.85) لا تعادل نية شبه مؤكدة (0.95)، وتعادل التطابق التام (1/1)
 * يبقى توضيحاً دائماً.
 */
export const INTENT_TIE_MARGIN = 0.12

const STEM_PREFIXES = ['وال', 'فال', 'بال', 'كال', 'لل', 'ال']
const STEM_SUFFIXES = ['هما', 'هم', 'ها', 'ين', 'ون', 'ات', 'ان', 'ني', 'نا', 'ت', 'ه']

/**
 * تجذيع عربي خفيف للمطابقة فقط (لا يُخزَّن ولا يُعرض): ينزع سابقة
 * تعريف/عطف واحدة ولاصقة صرفية واحدة بشرط بقاء جذر من ٣ أحرف على
 * الأقل — فيساوي «المتأخرين» بـ«متأخر» و«حصلنا» بـ«حصلت» عند المقارنة.
 */
export function stemArabicToken(token: string): string {
  let s = token
  for (const p of STEM_PREFIXES) {
    if (s.startsWith(p) && s.length - p.length >= 3) {
      s = s.slice(p.length)
      break
    }
  }
  for (const suf of STEM_SUFFIXES) {
    if (s.endsWith(suf) && s.length - suf.length >= 3) {
      s = s.slice(0, s.length - suf.length)
      break
    }
  }
  return s
}

/** معامل دايس على ثنائيات الحروف — يلتقط التبديلات والأخطاء الموضعية */
function bigramDice(a: string, b: string): number {
  if (a.length < 2 || b.length < 2) return 0
  const grams = new Map<string, number>()
  for (let i = 0; i < a.length - 1; i++) {
    const g = a.slice(i, i + 2)
    grams.set(g, (grams.get(g) ?? 0) + 1)
  }
  let inter = 0
  for (let i = 0; i < b.length - 1; i++) {
    const g = b.slice(i, i + 2)
    const count = grams.get(g) ?? 0
    if (count > 0) {
      inter++
      grams.set(g, count - 1)
    }
  }
  return (2 * inter) / (a.length - 1 + (b.length - 1))
}

/** معامل دايس على ثلاثيات الحروف — بنية الكلمة الداخلية عند تشوّه موضعي */
export function trigramDice(a: string, b: string): number {
  if (a.length < 3 || b.length < 3) return 0
  const grams = new Map<string, number>()
  for (let i = 0; i < a.length - 2; i++) {
    const g = a.slice(i, i + 3)
    grams.set(g, (grams.get(g) ?? 0) + 1)
  }
  let inter = 0
  for (let i = 0; i < b.length - 2; i++) {
    const g = b.slice(i, i + 3)
    const count = grams.get(g) ?? 0
    if (count > 0) {
      inter++
      grams.set(g, count - 1)
    }
  }
  return (2 * inter) / (a.length - 2 + (b.length - 2))
}

const ROOT_PREFIXES = [
  'وال', 'فال', 'بال', 'كال', 'لل', 'است', 'ال', 'ات',
  'و', 'ف', 'ب', 'ك', 'ل', 'م', 'ت', 'ي', 'س', 'ا',
]
const ROOT_SUFFIXES = [
  'هما', 'ات', 'ون', 'ين', 'ان', 'ها', 'هم', 'ني', 'نا', 'ه', 'ي',
]

/**
 * تجذيع جذري تقريبي (الجولة الثالثة — للمطابقة فقط، لا يُخزَّن ولا
 * يُعرض): نزع تدرّجي (سابقتان + لاحقة بحدّ بقاء ٣ أحرف) ثم طيّ ألف
 * داخلي واحد في الكلمات الأطول — فيساوي صيغ الاشتقاق المختلفة عند
 * مقارنتها ببعضها من الطرفين: «متأخر» و«اتأخر» → «اخر»، و«غايبين»
 * و«غياب» → «غيب». أخطر من التجذيع الخفيف (قد يقرّب كلمات متباعدة)
 * فوزنه في التشابه أدنى منه ويُشترط طول جذر ≥ ٣.
 */
export function rootArabicToken(token: string): string {
  let s = token
  for (let n = 0; n < 2; n++) {
    let stripped = false
    for (const p of ROOT_PREFIXES) {
      if (s.startsWith(p) && s.length - p.length >= 3) {
        s = s.slice(p.length)
        stripped = true
        break
      }
    }
    if (!stripped) break
  }
  for (const suf of ROOT_SUFFIXES) {
    if (s.endsWith(suf) && s.length - suf.length >= 3) {
      s = s.slice(0, s.length - suf.length)
      break
    }
  }
  if (s.length >= 4) {
    const at = s.indexOf('ا', 1)
    if (at > 0) s = s.slice(0, at) + s.slice(at + 1)
  }
  return s
}

/** بصمة الأناغرام: الحروف مرتّبة — تساويها = نفس الحروف بترتيب مختلف */
function anagramKey(s: string): string {
  return [...s].sort().join('')
}

/** حدّ التشابه الغني للكلمة: أقل منه تُصفَّر المساهمة (ضد الضجيج) */
const RICH_TOKEN_FLOOR = 0.55
/** أقل طول لرمز يسمح بالمطابقة الضبابية في أسماء الكيانات — تحته
 * المطابقة بالحرف فقط (عيب «محمد»/«أحمد»، 2026-12-11) */
const MIN_FUZZY_TOKEN_LENGTH = 5

/**
 * تشابه كلمتين غني (محرك التصنيف): تطابق = 1، جذر موحّد = 0.95،
 * احتواء (بحدّ طول 3) = 0.9، وإلا الأعلى من نسبة مسافة التحرير
 * ومعامل الثنائيات ونسبة التحرير على الجذور — بحدّ أدنى ضد الضجيج.
 * (tokenSimilarity القديم باقٍ كما هو لتوافق الاختبارات المنشورة.)
 */
export function richTokenSimilarity(a: string, b: string): number {
  if (!a || !b) return 0
  if (a === b) return 1
  const sa = stemArabicToken(a)
  const sb = stemArabicToken(b)
  if (sa === sb && sa.length >= 2) return 0.95
  // الجولة الثالثة: جذر موحّد (تجذيع جذري من الطرفين) — يلتقط صيغ
  // الاشتقاق التي يفوتها التجذيع الخفيف («متأخر»/«اتأخر»). وزنه
  // أدنى من الجذر الخفيف لأنه أخطر تقريباً، ويُشترط أن تبقى
  // الجذوع الخفيفة قريبة أصلاً (≥ 0.6): بلا الحارس تلتقط المساواة
  // أصدقاء كاذبين من نفس الجذر («طالب» اسماً و«أطلب» فعلاً).
  const ra = rootArabicToken(a)
  const rb = rootArabicToken(b)
  // إشارات الجذر كلها (مساواة وتحريراً) مشروطة بقرب الجذوع الخفيفة:
  // بلا الشرط تعود ثغرة «طالب»/«أطلب» من باب نسبة تحرير الجذور
  // (جذران متساويان = 1.0 ولو تباعدت الصيغتان نفسيهما)
  const stemRatio = 1 - levenshtein(sa, sb) / Math.max(sa.length, sb.length)
  if (ra === rb && ra.length >= 3 && stemRatio >= 0.7) {
    return 0.9
  }
  // مساواة بعد نزع حرف قيادة واحد (ت/ا) من الجذرين: صيغ الفعل
  // المزيد بحرف («اتخر» من «متأخر» بعد حذف) تلتقي بجذرها ولو
  // اختلف موضع الحرف الزائد بين الصيغتين — بوزن أدنى وحارس صرفي
  const la = ra.length >= 3 && (ra[0] === 'ت' || ra[0] === 'ا') ? ra.slice(1) : ra
  const lb = rb.length >= 3 && (rb[0] === 'ت' || rb[0] === 'ا') ? rb.slice(1) : rb
  if (la === lb && la.length >= 2 && stemRatio >= 0.6 && (la !== ra || lb !== rb)) {
    return 0.85
  }
  // الجولة الثالثة: أناغرام (نفس الحروف بترتيب مختلف، طول ≥ ٤
  // وبنفس الحرف الأول) — قلب الحروف داخل الكلمة هو أشهر خطأ كتابة
  // سريعة («السبت»/«البست»، «الجاي»/«الجيا»). حدّا الطول والحرف
  // الأول يبعدان المصادفات بين كلمات حقيقية («طالب»/«أطلب»).
  if (
    a.length >= 4 &&
    a.length === b.length &&
    a[0] === b[0] &&
    anagramKey(a) === anagramKey(b)
  ) {
    return 0.87
  }
  // احتواء بحدّ نسبة: الكلمة القصيرة جزء معتبر من الطويلة (≥ 70%) —
  // بلا الحدّ تلتقط المصادفات («مين» داخل «لمينا») كأنها تطابق
  const shorter = Math.min(a.length, b.length)
  const longer = Math.max(a.length, b.length)
  if (shorter >= 3 && shorter / longer >= 0.7 && (a.includes(b) || b.includes(a))) {
    return 0.9
  }
  // نسبة تحرير الجذور لا تُحسب إلا قوية (≥ 0.75) وموثوقة صرفياً:
  // على جذور من ٣ أحرف تعني 0.67 خطوة واحدة — وهي مسافة «مجاش»
  // من «الجاي» أيضاً، فبلا الحدّين تصنع أصدقاء كاذبين يخطفون
  // صياغات سليمة («الشهر الجاي» كانت تُقرأ غياباً)
  const rootLev = 1 - levenshtein(ra, rb) / Math.max(ra.length, rb.length, 1)
  // نسبة تحرير الجذوع بداميرو (الجولة الخامسة): حدّ مستقل لا يغذّي
  // بوابات الجذر أعلاه (تبقى بليفنشتاين العادي حتى لا تنفتح ثغرة
  // «طالب»/«أطلب» من باب الجذر الموحّد) — مساهمته وحده بلا رفع
  // جذري، فلا يتجاوز تشابه الجذوع نفسه أبداً. ويُشترط أن يكون
  // أطول الجذعين ≥ ٤ أحرف: على جذر ثلاثي عارٍ التحرير الواحد كلمة
  // أخرى لا خطأ كتابة («ساب» من «سابت» الفرانكو ≠ «غاب»)
  const stemRatioDamerau =
    Math.max(sa.length, sb.length) >= 4
      ? 1 - damerauLevenshtein(sa, sb) / Math.max(sa.length, sb.length, 1)
      : 0
  // طيّ الحرف المكرّر + داميرو (الجولة السابعة): خطأ كتابة مركّب
  // شائع على كلمات النوايا نفسها («ااوجب» لـ«الواجب»: تكرار الألف
  // الأولى + قلب) كان يخسر مرتين — مرة للتكرار ومرة للقلب — فتسقط
  // الكلمة كاملة. الطيّ يزيل التكرار المتجاور من الجذعين ثم داميرو
  // على المطويّين. حرّاسه: لا يعمل إلا إن غيّر الطيُّ أحد الجذعين
  // فعلاً (كلمة سليمة بلا تكرار متجاور لا يمسّها بحال — وفخ
  // «طالب»/«أطلب» بلا تكرار في أيٍّ منهما فيبقى مقفلاً)، ويشترط
  // أن تكون نسبة داميرو الجذوع الأصلية ≥ 0.5 (قرب قائم أصلاً فلا
  // يصنع قرباً من لا شيء)، وأن يتفوّق على تلك النسبة نفسها (إشارة
  // استرداد لا ضجيج)، وسقفه 0.85 فيبقى دون إشارات الجذر الموحّد.
  const collapsedA = collapseDoubledLetters(sa)
  const collapsedB = collapseDoubledLetters(sb)
  const collapsedDamerau =
    (collapsedA !== sa || collapsedB !== sb) &&
    stemRatioDamerau >= 0.5 &&
    Math.max(collapsedA.length, collapsedB.length) >= 4
      ? Math.min(
          0.85,
          Math.max(
            0,
            1 -
              damerauLevenshtein(collapsedA, collapsedB) /
                Math.max(collapsedA.length, collapsedB.length, 1),
          ),
        )
      : 0
  const sim = Math.max(
    1 - levenshtein(a, b) / Math.max(a.length, b.length),
    stemRatio >= 0.7 && rootLev >= 0.75 ? rootLev : 0,
    stemRatioDamerau,
    collapsedDamerau > stemRatioDamerau ? collapsedDamerau : 0,
    bigramDice(a, b),
    trigramDice(a, b),
  )
  return sim >= RICH_TOKEN_FLOOR ? sim : 0
}

/** حدّ تشابه الكلمة الواحدة: أقل منه تُصفَّر المساهمة (ضد ضجيج الكلمات القصيرة) */
const TOKEN_SIMILARITY_FLOOR = 0.72

/**
 * طيّ الحروف المكرّرة المتجاورة («اا» ← «ا») — للمطابقة فقط:
 * تكرار الحرف خطأ كتابة/مدّ صوتي مكتوب، وطيّه قبل المقارنة يعزل
 * أثره عن بقية التشويشات في الكلمة نفسها (الجولة السابعة).
 */
function collapseDoubledLetters(s: string): string {
  let out = ''
  for (const ch of s) {
    if (out[out.length - 1] !== ch) out += ch
  }
  return out
}

/**
 * مسافة داميرو-ليفنشتاين (محاذاة السلاسل المثلى): قلب حرفين
 * متجاورين = تحرير واحد لا اثنان — أشهر خطأ كتابة سريعة في
 * الكلمات القصيرة («واجب» تُكتب «اوجب») كان ليفنشتاين العادي
 * يحسبه خطأين فيُصفِّر كلمة من ٤ أحرف كاملة (الجولة الخامسة).
 */
function damerauLevenshtein(a: string, b: string): number {
  if (a === b) return 0
  if (a.length === 0) return b.length
  if (b.length === 0) return a.length
  const rows: number[][] = []
  for (let i = 0; i <= a.length; i++) {
    rows.push(Array.from({ length: b.length + 1 }, (_, j) => (i === 0 ? j : i)))
  }
  for (let i = 1; i <= a.length; i++) {
    for (let j = 1; j <= b.length; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1
      let best = Math.min(
        rows[i - 1][j] + 1,
        rows[i][j - 1] + 1,
        rows[i - 1][j - 1] + cost,
      )
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
        best = Math.min(best, rows[i - 2][j - 2] + 1)
      }
      rows[i][j] = best
    }
  }
  return rows[a.length][b.length]
}

/** مسافة ليفنشتاين — السلاسل كلمات قصيرة فالمصفوفة رخيصة */
function levenshtein(a: string, b: string): number {
  if (a === b) return 0
  if (a.length === 0) return b.length
  if (b.length === 0) return a.length
  let prev = Array.from({ length: b.length + 1 }, (_, j) => j)
  for (let i = 1; i <= a.length; i++) {
    const cur = [i]
    for (let j = 1; j <= b.length; j++) {
      cur[j] = Math.min(
        prev[j] + 1,
        cur[j - 1] + 1,
        prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1),
      )
    }
    prev = cur
  }
  return prev[b.length]
}

/**
 * تشابه كلمتين مُطبَّعتين: تطابق = 1، احتواء (بحدّ طول 3) = 0.9،
 * وإلا نسبة مسافة التحرير. تُصفَّر النتيجة دون حدّ الكلمة.
 */
export function tokenSimilarity(a: string, b: string): number {
  if (!a || !b) return 0
  if (a === b) return 1
  let sim: number
  if (a.length >= 3 && b.length >= 3 && (a.includes(b) || b.includes(a))) {
    sim = 0.9
  } else {
    sim = 1 - levenshtein(a, b) / Math.max(a.length, b.length)
  }
  return sim >= TOKEN_SIMILARITY_FLOOR ? sim : 0
}

/** كلمات النص المُطبَّع (الفواصل: أي حرف ليس حرفاً ولا رقماً) */
function similarityTokens(norm: string): string[] {
  return norm.split(/[^\p{L}\p{N}]+/u).filter((t) => t.length > 0)
}

/**
 * درجة إشارة واحدة ضد نص: حضور حرفي = 1؛ إشارة من كلمة = أفضل تشابه
 * غني لكلمة؛ عبارة متعددة = متوسط أفضل تشابه لكل كلماتها.
 */
function cueMatchScore(norm: string, tokens: string[], cueText: string): number {
  if (norm.includes(cueText)) return 1
  const words = cueText.split(' ').filter((w) => w.length > 0)
  if (words.length === 0) return 0
  let sum = 0
  for (const w of words) {
    let best = 0
    for (const t of tokens) best = Math.max(best, richTokenSimilarity(t, w))
    sum += best
  }
  return sum / words.length
}

/** درجة مجموعة مفاهيم واحدة = أقوى إشاراتها (وزن الإشارة × تشابهها) */
function groupMatchScore(
  group: IntentGroupSpec,
  norm: string,
  tokens: string[],
): number {
  let best = 0
  for (const c of group.cues) {
    best = Math.max(best, c.weight * cueMatchScore(norm, tokens, c.text))
  }
  return best
}

/**
 * ثقة نية واحدة على نص واحد، أو null إن لم تتأهّل: كل مجموعات AND
 * وبوابة OR (إن وُجدت) فوق حدّ المجموعة شرط؛ الثقة = المتوسط المرجّح
 * لدرجات المجموعات، ترفعها أقوى إشارة داعمة بنسبة من الفجوة إلى 1
 * (إشارة داعمة وحدها لا تصنع ثقة من لا شيء: التأهُّل قبلها شرط).
 */
function intentConfidence(
  spec: IntentSpec,
  norm: string,
  tokens: string[],
): number | null {
  const parts: { score: number; weight: number }[] = []
  for (const g of spec.groups) {
    const s = groupMatchScore(g, norm, tokens)
    if (s < INTENT_GROUP_FLOOR) return null
    parts.push({ score: s, weight: g.weight })
  }
  if (spec.anyOf) {
    const s = groupMatchScore(spec.anyOf, norm, tokens)
    if (s < INTENT_GROUP_FLOOR) return null
    parts.push({ score: s, weight: spec.anyOf.weight })
  }
  if (parts.length === 0) return null
  let totalWeight = 0
  let weighted = 0
  for (const p of parts) {
    weighted += p.score * p.weight
    totalWeight += p.weight
  }
  let confidence = weighted / totalWeight
  if (spec.boosters.length > 0) {
    let bestBooster = 0
    for (const b of spec.boosters) {
      bestBooster = Math.max(bestBooster, b.weight * cueMatchScore(norm, tokens, b.text))
    }
    if (bestBooster > 0) confidence += (1 - confidence) * 0.25 * bestBooster
  }
  return confidence
}

/**
 * تقسيم النص المُطبَّع إلى عبارات عند «و» العطف الملتصقة ببداية كلمة
 * (العامية تلصقها: «ومين») وعلامات الترقيم الفاصلة — لتحليل الأسئلة
 * المركّبة: كل عبارة تُسجَّل وحدها وتُؤخذ أقوى نتيجة.
 */
function clauseTokenSets(tokens: string[]): string[][] {
  const sets: string[][] = []
  let current: string[] = []
  for (const t of tokens) {
    if (t.length > 1 && t.startsWith('و') && current.length > 0) {
      sets.push(current)
      current = [t.slice(1)]
    } else {
      current.push(t)
    }
  }
  if (current.length > 0) sets.push(current)
  return sets.filter((s) => s.length > 0)
}

/**
 * درجات ثقة النيّات المؤهَّلة لصياغة مُطبَّعة (مرتّبة تنازلياً بالثقة):
 * ثقة النية = الأقوى من تسجيلها على النص كله وعلى كل عبارة مركّبة
 * فيه. الكبح معلَن في السجل: نية فوق عتبة التوجيه تُخرج مكبوحاتها
 * من المنافسة (توليد الحصص يكبح قراءة الحصص).
 */
export function scoreSimilarityIntents(
  norm: string,
): { intent: SimilarityIntent; score: number }[] {
  const tokens = similarityTokens(norm)
  if (tokens.length === 0) return []
  const clauses = clauseTokenSets(tokens)
  const scored: { intent: SimilarityIntent; score: number }[] = []
  for (const spec of INTENT_REGISTRY) {
    let best = intentConfidence(spec, norm, tokens)
    for (const clause of clauses) {
      if (clause.length === tokens.length) continue
      const s = intentConfidence(spec, clause.join(' '), clause)
      if (s !== null && (best === null || s > best)) best = s
    }
    if (best !== null) scored.push({ intent: spec.intent, score: best })
  }
  const out = scored.filter(
    (s) =>
      !scored.some((other) => {
        if (other.intent === s.intent || other.score < INTENT_ROUTE_CONFIDENCE) {
          return false
        }
        const spec = INTENT_REGISTRY.find((r) => r.intent === other.intent)
        return (spec?.suppresses ?? []).includes(s.intent)
      }),
  )
  return out.sort((a, b) => b.score - a.score)
}

/** سياق كيانات الطلب للمصنّف الواعي بالكيانات (الجولة الثالثة) */
export interface IntentEntityContext {
  /** مجموعة مذكورة بالاسم أو بكلمة «مجموعة» أو محلولة ضبابياً */
  groupMentioned: boolean
  /** عبارة شهر قابلة للحلّ في النص */
  monthMentioned: boolean
  /** نطاق تاريخ صريح أو نسبي في النص */
  rangeMentioned: boolean
}

/** هل يشير النص إلى مجموعة: كلمة «مجموعة» أو اسم مجموعة حرفياً/ضبابياً */
export function mentionsAnyGroup(
  norm: string,
  groups: { id: string; name: string }[],
): boolean {
  if (similarityTokens(norm).includes('مجموعه')) return true
  for (const g of groups) {
    const name = normalizeArabicText(g.name)
    if (name.length > 0 && norm.includes(name)) return true
  }
  return fuzzyGroupResolution(norm, groups).status !== 'none'
}

/**
 * تعديلات الكيانات على درجات النيّات المؤهَّلة: نية تملك كياناتها
 * المطلوبة حاضرة تُرفع نحو ١ بعاملها المعلَن في السجل، ونية كيانها
 * الإلزامي غائب تماماً تُخفَّض — فتتقدّم النية المُسنَدة ببيانات
 * المدرّس الفعلية على منافسة لفظية عارية (الجولة الثالثة).
 */
export function applyEntityAdjustments(
  scored: { intent: SimilarityIntent; score: number }[],
  ctx: IntentEntityContext,
): { intent: SimilarityIntent; score: number }[] {
  const out = scored.map((s) => {
    const spec = INTENT_REGISTRY.find((r) => r.intent === s.intent)
    if (!spec) return s
    let score = s.score
    // الرفع للمتأهّلات فوق عتبة التوجيه فقط: الترجيح يحسم منافسة
    // بين طلبات حقيقية، ولا يُحيي نية دون العتبة — فجزء إحالة مثل
    // «ومجموعة السبت؟» (حصص 0.60 خاماً) يجب أن يسقط لخطوة الإحالة
    // لا أن يعبر العتبة بوقود الكيان فيخطف التدفق
    const b = s.score >= INTENT_ROUTE_CONFIDENCE ? spec.entityBoosts : undefined
    if (b) {
      if (ctx.groupMentioned && b.group) score += (1 - score) * b.group
      if (ctx.monthMentioned && b.month) score += (1 - score) * b.month
      if (ctx.rangeMentioned && b.range) score += (1 - score) * b.range
    }
    if (spec.entityRequired === 'group' && !ctx.groupMentioned) score *= 0.85
    return { intent: s.intent, score }
  })
  return out.sort((x, y) => y.score - x.score)
}

const NEGATION_MARKERS: ReadonlySet<string> = new Set(['مش', 'موش', 'مشش'])
const NEGATION_SKIP: ReadonlySet<string> = new Set(['عايز', 'عاوز', 'طالب', 'محتاج'])
const AFFIRM_MARKERS: ReadonlySet<string> = new Set([
  'عايز', 'عاوز', 'قصدي', 'اقصد', 'وريني', 'هات', 'هاتلي', 'ابعت', 'بس', 'لكن',
  // «طالب» فعل إرادة («مش طالب حصص، طالب أعرف…»): الثانية إثبات —
  // تُبحث بعد تخطّي «طالب» النفي الأولى في NEGATION_SKIP فلا تلتبس
  'طالب',
])

/** أقوى مطابقة إشارة لأي مجموعة مفاهيم في نص جزئي (لنطاق النفي) */
function specCueHitOnText(
  spec: IntentSpec,
  text: string,
  tokens: string[],
): number {
  let best = 0
  const groups = spec.anyOf ? [...spec.groups, spec.anyOf] : spec.groups
  for (const g of groups) {
    for (const c of g.cues) {
      best = Math.max(best, cueMatchScore(text, tokens, c.text))
    }
  }
  return best
}

/**
 * نطاق النفي الصريح (الجولة الثالثة): «مش عايز الغايبين، عايز أعرف
 * مين عليه فلوس» — المفهوم الواقع بين علامة النفي وعلامة الإثبات
 * التالية ليس طلباً ولو تطابق حرفياً مع إشارات نيته: تُخمَّد نيته
 * (×0.25) ما لم تكن هي نفسها مُثبتة في الجزء التالي بقوة مساوية.
 * النفي الضمني في الإشارات نفسها («مادفعش») ليس علامة مستقلة فلا
 * يتأثر — النطاق يبدأ من «مش/موش» قائمة بذاتها فقط.
 */
export function applyNegationScope(
  norm: string,
  scored: { intent: SimilarityIntent; score: number }[],
): { intent: SimilarityIntent; score: number }[] {
  const tokens = similarityTokens(norm)
  const negAt = tokens.findIndex((t) => NEGATION_MARKERS.has(t))
  if (negAt < 0) return scored
  let start = negAt + 1
  if (start < tokens.length && NEGATION_SKIP.has(tokens[start])) start++
  let end = tokens.length
  for (let i = start; i < tokens.length; i++) {
    if (AFFIRM_MARKERS.has(tokens[i])) {
      end = i
      break
    }
  }
  const negTokens = tokens.slice(start, end)
  if (negTokens.length === 0) return scored
  const negText = negTokens.join(' ')
  const affTokens = tokens.slice(end)
  const affText = affTokens.join(' ')
  const out = scored.map((s) => {
    const spec = INTENT_REGISTRY.find((r) => r.intent === s.intent)
    if (!spec) return s
    const neg = specCueHitOnText(spec, negText, negTokens)
    if (neg < 0.85) return s
    const aff = affTokens.length > 0 ? specCueHitOnText(spec, affText, affTokens) : 0
    if (aff >= neg) return s
    return { intent: s.intent, score: s.score * 0.25 }
  })
  return out.sort((x, y) => y.score - x.score)
}

/** إشارة تعلّم تصحيح محفوظة: نية صُحّح إليها المدرّس بعيداً عن أخرى */
export interface IntentCorrectionSignal {
  from_intent: SimilarityIntent
  to_intent: SimilarityIntent
  hits: number
}

/**
 * انحياز التعلّم من التصحيحات (الجولة الثالثة): تعادل/شبه تعادل
 * سبق أن حسمه المدرّس نفسه بتصحيح محفوظ (من الفائز الحالي إلى نية
 * أخرى داخل هامش التعلّم) يُحسم لصالح المتعلَّم مباشرة — التصحيح
 * السابق هو التوضيح، وتكرار سؤاله إزعاج لا دقّة. الهامش يكبر مع
 * تكرار التصحيح (0.15 + 0.05 لكل مرة، بسقف 0.3).
 */
export function applyCorrectionBias(
  scored: { intent: SimilarityIntent; score: number }[],
  signals: IntentCorrectionSignal[],
): { scored: { intent: SimilarityIntent; score: number }[]; learnedWinner: SimilarityIntent | null } {
  if (signals.length === 0 || scored.length === 0) return { scored, learnedWinner: null }
  const top = scored[0]
  const ordered = [...signals].sort((a, b) => b.hits - a.hits)
  for (const sig of ordered) {
    if (sig.from_intent !== top.intent || sig.to_intent === top.intent) continue
    const to = scored.find((s) => s.intent === sig.to_intent)
    if (!to) continue
    const margin = Math.min(0.3, 0.15 + 0.05 * sig.hits)
    if (top.score - to.score <= margin) {
      const rest = scored.filter((s) => s.intent !== to.intent)
      return { scored: [to, ...rest], learnedWinner: to.intent }
    }
  }
  return { scored, learnedWinner: null }
}

/** توضيح التعادل المصمم: سطر قصير + خيارات المتعادلات أزراراً بأمثلتها */
function similarityTieText(_tied: { intent: SimilarityIntent }[]): string {
  return 'الصياغة دي قريبة من أكتر من أمر — اختار قصدك من الأزرار دي:'
}

/** أقصى خيارات في توضيح تعادل واحد — فوقها تُعرض الأقوى فقط */
export const TIE_OPTIONS_MAX = 3

/**
 * أزرار توضيح التعادل: زر لكل نية متعادلة — اسمه اسمها ورسالته
 * مثالها — مرتّبة بالأقوى درجةً ثم بترتيب أولوية الاقتراحات عند
 * تساوي الدرجات، وبحدّ أقصى TIE_OPTIONS_MAX فلا تتحول التوضيحات
 * إلى قائمة طويلة (جولة التطوير السادسة).
 */
function similarityTieOptions(
  tied: { intent: SimilarityIntent; score?: number }[],
): AssistantReplyOption[] {
  return [...tied]
    .sort((a, b) => {
      const ds = (b.score ?? 0) - (a.score ?? 0)
      return ds !== 0 ? ds : suggestionRank(a.intent) - suggestionRank(b.intent)
    })
    .slice(0, TIE_OPTIONS_MAX)
    .map((t) => {
      const spec = INTENT_REGISTRY.find((s) => s.intent === t.intent)
      return { id: t.intent, label: spec?.label ?? t.intent, message: spec?.example ?? '' }
    })
}

const STRICT_COMMAND_PATTERN =
  /^(?:unpaid|absence(?::.*)?|collect:.*|add-student:.*|homework:.*|sessions:.*|set-homework:.*|gen-sessions:.*)$/s

/**
 * امتداد توليد متعدد الشهور في النص المُطبَّع («لمدة 3 شهور»/«شهرين»/
 * «الشهر ده واللي بعده») → عدد الشهور (2 فأكثر) أو null (طلب شهر
 * واحد معتاد). الأعداد أرقاماً أو حروفاً من قاموس الأعداد نفسه.
 */
function generateSpanMonths(norm: string): number | null {
  if (/الشهر ده واللي بعده|الشهر الحالي واللي بعده/.test(norm)) return 2
  const tokens = similarityTokens(norm)
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i] === 'شهرين') return 2
    const n =
      ARABIC_NUMBER_WORDS[tokens[i]] ?? ARABIC_NUMBER_WORDS[stemArabicToken(tokens[i])]
    if (
      n !== undefined &&
      i + 1 < tokens.length &&
      (tokens[i + 1] === 'شهور' || tokens[i + 1] === 'اشهر')
    ) {
      return n
    }
  }
  const digit = norm.match(/(\d+)\s*(شهور|اشهر)/)
  if (digit) return Number(digit[1])
  return null
}

/** قائمة شهور متتالية من شهر بداية — بنفس عدد الامتداد */
function consecutiveMonths(startMonth: string, count: number): string[] {
  const [y, m] = startMonth.split('-').map(Number)
  const out: string[] = []
  for (let i = 0; i < count; i++) out.push(shiftedMonthKey(y, m, i))
  return out
}

export class DeterministicPlanner implements AssistantPlanner {
  private deps: DeterministicPlannerDeps
  /** مدرّس الطلب الجاري — لإشارات التعلّم (تُضبط في أول plan) */
  private activeTeacherId: string | null = null
  constructor(deps: DeterministicPlannerDeps) {
    this.deps = deps
  }

  async plan(input: PlanInput): Promise<PlannedStep> {
    this.activeTeacherId = input.teacherId
    const raw = input.message.trim()
    // ١) الصيغ الحرفية المنمّطة أولاً — نفس نحو المخطط الاختباري حرفياً
    // (على النص الأصلي: مفردات الأوامر الصارمة فيها لاتيني مقصود
    // زي «unpaid»، فالنقحرة تيجي بعدها لا قبلها).
    if (STRICT_COMMAND_PATTERN.test(raw)) return planStrictAssistantCommand(raw)

    // طبقة النقحرة: الفرانكو يُترجم لعربي قبل تصنيف النوايا، والنص
    // العربي يمر بلا تغيير (لا لاتيني فيه) — فالمسار العربي القائم
    // لا يتأثر إطلاقًا.
    const sourceText = transliterateFrancoText(raw)
    const norm = normalizeArabicText(sourceText)
    if (!norm) {
      return {
        type: 'answer',
        text: deterministicFallbackText(),
        options: deterministicCapabilityOptions(),
      }
    }
    const now = this.deps.now ?? (() => Date.now())

    let groupsCache: { id: string; name: string }[] | null = null
    const loadGroupsOnce = async (): Promise<{ id: string; name: string }[]> => {
      if (groupsCache === null) {
        groupsCache = await this.deps.loadGroups(input.teacherId).catch(() => [])
      }
      return groupsCache
    }
    // ذاكرة المدرّس الدائمة (0131): تُحمّل كسولاً عند أول حاجة نمطية
    // (نسيان يطابق على المحفوظ) — غياب الاعتماد = قائمة فارغة.
    let memoryCache: TeacherMemoryRow[] | null = null
    const loadMemoryOnce = async (): Promise<TeacherMemoryRow[]> => {
      if (memoryCache === null) {
        memoryCache = this.deps.loadTeacherMemory
          ? await this.deps.loadTeacherMemory(input.teacherId).catch(() => [])
          : []
      }
      return memoryCache
    }
    // تعليم الواجب يحتاج معرّفات من نتيجة سابقة — لا صياغة حرة له:
    // إرشاد صادق للصيغة المنمّطة بدل أي تنفيذ يُفهم خطأً، وزر يبدأ
    // ملخص الواجب (الخطوة الأولى من نفس التدفق). الحارس للأمر
    // التنفيذي فقط: صيغة السؤال («مين سلّم الواجب؟») سؤال قراءة عن
    // التسليم فيكمل لمحرك التصنيف ولا يُختطف هنا.
    if (
      norm.includes('واجب') &&
      !looksLikeQuestion(sourceText, norm) &&
      includesAnyArabic(norm, ['علم', 'سلم الواجب'])
    ) {
      return {
        type: 'answer',
        text: setHomeworkGuidanceText(),
        options: [
          { id: 'homework_summary', label: 'واجب مجموعة', message: 'واجب مجموعة' },
        ],
      }
    }

    // ١.٥) أنماط بنيوية سابقة للتوجيه (جولة التطوير الثانية): صيغ لا
    // يخدمها تصنيف النية وحده — تلخيص المحادثة (طلب عن الحوار نفسه)،
    // والتذكير («ذكّرني…» أمر حفظ لا سؤال بيانات)، وقاعدة التنبيه
    // الشرطية («لو غاب… بلّغني» = حفظ قاعدة لا قراءة غياب لحظية —
    // بلا هذا الحارس كانت تُقرأ غياباً حالياً وتضيع القاعدة).
    const summary = this.conversationSummaryStep(norm, input.history)
    if (summary) return summary
    const reminder = this.planCreateReminder(norm, raw, now())
    if (reminder) return reminder
    const alertRule = this.planAlertRule(norm)
    if (alertRule) return alertRule
    const memory = await this.planMemory(norm, raw, loadMemoryOnce)
    if (memory) return memory
    const feinSearch = await this.planFeinSearch(norm, loadGroupsOnce)
    if (feinSearch) return feinSearch

    // ١.٦) تصحيح ذاتي صريح قبل التوجيه العام (الجولة الثالثة):
    // «لا قصدي…» بصياغة تُوجَّه بنفسها أصلاً كانت تُستهلك في الخطوة
    // التالية فلا تصل خطوة التصحيح أبداً ولا تُسجَّل إشارة تعلّمها.
    // تقديمها لا يغيّر نتيجة أي تصحيح (بقاياها هي المقصودة دائماً)
    // ويضمن التسجيل — وفشلها يبقى null فيكمل التدفق كما كان.
    const correctedEarly = await this.correctionStep(raw, input.history, loadGroupsOnce, now())
    if (correctedEarly) return correctedEarly

    // ١.٧) إحالة مجموعة عارية قبل التوجيه العام (الجولة الخامسة):
    // رسالة من كلمات إحالة فقط («طب والتانية؟»، «ومجموعة الاثنين؟»)
    // قد تُخطف ضبابياً لنية غريبة («والتانيه» ≈ «التنبيه») قبل أن
    // تصل خطوة الإحالة أصلاً — فحين تكون الرسالة إحالة صرفة تُجرَّب
    // الإحالة أولاً، وفشلها يعيد التدفق لطبيعته. رسالة فيها أي
    // كلمة طلب حقيقية («تقرير مجموعة الاثنين») ليست عارية أبداً.
    if (similarityTokens(norm).length <= 3) {
      const groups = await loadGroupsOnce()
      if (isBareGroupReference(norm, groups)) {
        const referenced = await this.referenceStep(
          raw,
          input.history,
          loadGroupsOnce,
          now(),
        )
        if (referenced) return referenced
      }
    }

    // ٢) محرك تصنيف النوايا الاحتمالي الموحّد (سجل INTENT_REGISTRY):
    // فائز فوق عتبة الثقة وبهامش واضح = توجيه لمعالج نيته نفسه (نفس
    // حلّ الكيانات وآلة التأكيد)؛ تعادل القمة = توضيح ببدائل مرتّبة
    // بالثقة (أو إجراء مجمّع إن تعادلت إجراءات فقط)؛ دون العتبة =
    // لا توجيه.
    // (D140) صيغة قصيرة بلا فعل أمر: «TEST-QA-A4 موبايل 0109… في
    // TEST-QA-G3». التصنيف الضبابي كان يرميها لقائمة القدرات رغم إن
    // الاسم والموبايل والمجموعة مكتوبين صريح. الشرط ضيّق بالقصد:
    // رقم موبايل + كلمة «موبايل» + اسم مجموعة يطابق حرفياً.
    const bareAdd = await this.bareAddStudentStep(raw, loadGroupsOnce)
    if (bareAdd) return bareAdd

    const routed = await this.routeByIntent(norm, sourceText, loadGroupsOnce, now(), raw)
    if (routed) return routed

    // ٣) إحالة مجموعة (الجيل التالي): «ومجموعة الاثنين؟» / «والتانية؟»
    // بعد طلب مربوط بمجموعة أخرى = نفس الطلب السابق بمجموعة جديدة —
    // الاسم يُستبدل في نص الطلب السابق ويُعاد تصنيفه، فتصل المتابعة
    // لمقصودها بدل حلقة توضيح أو تنفيذ على المجموعة القديمة.
    const referenced = await this.referenceStep(raw, input.history, loadGroupsOnce, now())
    if (referenced) return referenced

    // ٣.٥) متابعة «الباقي» (الجولة الخامسة): سؤال مجتزأ عن البقية
    // بعد قراءة غياب بحدّ عددي — تُقرأ قبيل الاستكمال العام لأن
    // الاستكمال كان يلصقها بالطلب المحدود نفسه فيعيد نفس الحدّ
    const remainder = this.remainderStep(raw, input.history)
    if (remainder) return remainder

    // ٤) متابعة سياقية: رسالة مجتزأة قصيرة (شهر وحده، اسم مجموعة
    // وحده) بعد طلب سابق — تُستكمل من طلب مستخدم سابق وتُصنَّف من
    // جديد، فلا تسقط المتابعات المشروعة للرد العام.
    const augmented = augmentWithHistory(sourceText, input.history)
    if (augmented) {
      const step = await this.routeByIntent(
        normalizeArabicText(augmented),
        augmented,
        loadGroupsOnce,
        now(),
      )
      if (step) return step
    }

    // ٦) لا نية معروفة: الرد المصمم بشبكة القدرات أزراراً
    return {
      type: 'answer',
      text: deterministicFallbackText(),
      options: deterministicCapabilityOptions(),
    }
  }

  /**
   * خطوة الإحالة: آخر طلب مستخدم مربوط بمجموعة واحدة (بنية مربوطة
   * بمجموعة ومصنّفة بثقة) + رسالة حالية تسمّي مجموعة أخرى (أو
   * «التانية» بمركز من مجموعتين) = إعادة تصنيف الطلب السابق باسم
   * المجموعة الجديدة. أي غموض (لا مجموعة سابقة، طلب غير مربوط
   * بمجموعة، لا هدف واضح) = null فيكمل التدفق العادي.
   */
  /**
   * خطوة متابعة البقية: «والباقي؟»/«كلهم؟» بعد قراءة غياب (بحدّ
   * عددي صريح أو افتراضي) = نفس القراءة بلا حدّ فعلياً (كل من غاب
   * ولو مرة) — البقية هي من دون الحدّ نفسه، فإعادة الطلب السابق
   * كما هو (مسار الاستكمال) كانت تردّ بنفس القائمة المحدودة.
   * النية السابقة تُعرَف من تسجيلها بعد نقحرة فرانكو محتملة.
   */
  private remainderStep(
    raw: string,
    history: ChatHistoryTurn[],
  ): PlannedStep | null {
    if (!isRemainderFollowUp(normalizeArabicText(transliterateFrancoText(raw)))) {
      return null
    }
    const prevUser = [...history].reverse().find((t) => t.role === 'user')
    if (!prevUser) return null
    const prevNorm = normalizeArabicText(transliterateFrancoText(prevUser.text))
    if (topScoredIntent(prevNorm) !== 'absence_summary') return null
    return {
      type: 'read',
      tool: 'absence_summary',
      args: { min_absences: 1 },
    }
  }

  private async referenceStep(
    raw: string,
    history: ChatHistoryTurn[],
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep | null> {
    const prevUser = [...history].reverse().find((t) => t.role === 'user')
    if (!prevUser) return null
    const groups = await loadGroupsOnce()
    if (groups.length === 0) return null
    // الطلب السابق قد يكون فرانكو: نقحرته هي أساس حلّ مجموعته
    // وإعادة كتابته (الجولة الخامسة)
    const prevText = transliterateFrancoText(prevUser.text)
    const prevNorm = normalizeArabicText(prevText)
    const prevRes = resolveGroupByName(prevNorm, groups)
    if (prevRes.status !== 'one') return null
    const prevIntent = topScoredIntent(prevNorm)
    if (!prevIntent || !GROUP_SCOPED_INTENTS.has(prevIntent)) return null
    const norm = normalizeArabicText(raw)
    let target: { id: string; name: string } | null = null
    const res = resolveGroupByName(norm, groups)
    if (res.status === 'one' && res.group.id !== prevRes.group.id) {
      target = res.group
    }
    if (!target && groups.length === 2 && includesAnyArabic(norm, ['التانيه', 'الثانيه', 'الاخري'])) {
      target = groups.find((g) => g.id !== prevRes.group.id) ?? null
    }
    if (!target) return null
    const rewrittenNorm = prevNorm
      .split(normalizeArabicText(prevRes.group.name))
      .join(normalizeArabicText(target.name))
    if (rewrittenNorm === prevNorm) return null
    const rewrittenRaw = prevText.split(prevRes.group.name).join(target.name)
    return this.routeByIntent(
      rewrittenNorm,
      rewrittenRaw === prevText ? rewrittenNorm : rewrittenRaw,
      loadGroupsOnce,
      nowMs,
    )
  }

  /**
   * خطوة التصحيح الذاتي: بقايا «لا قصدي…» تُصنَّف وحدها أولاً (تصحيح
   * نية كاملة)، ثم مدموجة بالطلب السابق منزوع عبارات الشهر (تصحيح
   * كيان: شهر/فترة) — وأي فشل فيهما = null فيكمل التدفق العادي.
   */
  private async correctionStep(
    raw: string,
    history: ChatHistoryTurn[],
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep | null> {
    const remainder = correctionRemainder(
      normalizeArabicText(transliterateFrancoText(raw)),
    )
    if (!remainder) return null
    const direct = await this.routeByIntent(remainder, remainder, loadGroupsOnce, nowMs)
    if (direct) {
      await this.noteCorrection(history, direct)
      return direct
    }
    const prevUser = [...history].reverse().find((t) => t.role === 'user')
    if (!prevUser) return null
    // الدمج ينزع من الطلب السابق شهره واسم مجموعته معاً: تصحيح
    // كيان (مجموعة/شهر جديد في البقايا) يجب أن يحلّ محل القديم لا
    // أن يجاوره — مجاورة اسمين كانت تنتج توضيح «يطابق أكتر من
    // مجموعة» بدل تنفيذ التصحيح نفسه
    const prevNorm = normalizeArabicText(transliterateFrancoText(prevUser.text))
    let base = stripMonthPhrases(prevNorm)
    const prevGroup = resolveGroupByName(prevNorm, await loadGroupsOnce())
    if (prevGroup.status === 'one') {
      base = base.split(normalizeArabicText(prevGroup.group.name)).join(' ')
    }
    const merged = `${base} ${remainder}`
      .replace(/\s+/g, ' ')
      .trim()
    if (!merged || merged === remainder) return null
    const step = await this.routeByIntent(normalizeArabicText(merged), merged, loadGroupsOnce, nowMs)
    if (step) await this.noteCorrection(history, step)
    return step
  }

  /**
   * تسجيل إشارة تعلّم من تصحيح ناجح (الجولة الثالثة): فائز الطلب
   * الأصلي (قبل التصحيح) ← نية الخطوة المصحَّحة، إن اختلفا ووُجدت
   * اعتمادية الحفظ. الحفظ منتظَر هنا عمداً (تصحيحات نادرة وثمن
   * ضياع الإشارة أعلى من ٥٠ms)، وفشله مصيره معلَن: يُبتلع بتعليل —
   * خسارة عيّنة تعلّم واحدة مقبولة وكسر رد المدرّس بسببه مرفوض.
   */
  private async noteCorrection(
    history: ChatHistoryTurn[],
    step: PlannedStep,
  ): Promise<void> {
    const record = this.deps.recordIntentCorrection
    if (!record || !this.activeTeacherId) return
    const prevUser = [...history].reverse().find((t) => t.role === 'user')
    if (!prevUser) return
    const from = topScoredIntent(
      normalizeArabicText(transliterateFrancoText(prevUser.text)),
    )
    const to = intentOfPlannedStep(step)
    if (!from || !to || from === to) return
    try {
      await record(this.activeTeacherId, from, to)
    } catch {
      // مصير معلَن: إشارة التعلّم أفضل-جهد — انظر التعليل فوق
    }
  }

  /** توليد الحصص: مجموعة بالاسم + شهر لازم (غيابه = سؤال، لا تخمين) */
  private async planGenerateSessions(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    const res = resolveGroupByName(norm, groups)
    const span = generateSpanMonths(norm)
    // جدولة متكررة بطلب واحد (جولة التطوير الثانية): امتداد شهور
    // لمجموعة واحدة = حزمة توليد بخطوة لكل شهر (تأكيد واحد كالحزمة
    // المعتادة) — والحدّ 3 شهور في الطلب حتى تبقى المعاينة قابلة
    // للمراجعة؛ فوقه جواب مصمم بزرّ الـ3.
    if (res.status === 'one' && span !== null && span >= 2) {
      if (span > 3) {
        return {
          type: 'answer',
          text: 'أقدر أولّد لحد 3 شهور في طلب واحد — أكتر من كده قسّمه على طلبين عشان تراجع كل فترة لوحدها.',
          options: [
            {
              id: 'gen_span_3',
              label: 'ولّد 3 شهور من الشهر الجاي',
              message: `ولّد حصص ${res.group.name} لمدة 3 شهور من الشهر الجاي`,
            },
          ],
        }
      }
      const base =
        resolveMonthPhrase(norm, nowMs, { preferFuture: true }) ?? currentMonthKey(nowMs)
      const steps = consecutiveMonths(base, span).map((month) => ({
        tool: 'generate_sessions',
        payload: { group_id: res.group.id, month },
      }))
      return { type: 'action', tool: 'batch_actions', payload: { steps } }
    }
    // مجموعتان مسمّاتان صراحة في طلب واحد (بلا امتداد): حزمة توليد
    // بخطوة لكل مجموعة لنفس الشهر — الشهر لازم هنا كالمفردة.
    if (res.status === 'many' && res.matches.length === 2 && span === null) {
      const month = resolveMonthPhrase(norm, nowMs, { preferFuture: true })
      if (month) {
        const steps = res.matches.map((g) => ({
          tool: 'generate_sessions',
          payload: { group_id: g.id, month },
        }))
        return { type: 'action', tool: 'batch_actions', payload: { steps } }
      }
    }
    if (res.status !== 'one') {
      return groupClarificationStep(groups, res, (name) => `ولّد حصص ${name} الشهر ده`)
    }
    const month = resolveMonthPhrase(norm, nowMs, { preferFuture: true })
    if (!month) {
      return {
        type: 'answer',
        text: 'لأي شهر أولّد الحصص؟ اختار من الأزرار دي أو اكتب الشهر في الأمر — «الشهر الجاي» أو اسم شهر (ديسمبر) أو صيغة 2026-12.',
        options: [
          {
            id: 'month_current',
            label: 'الشهر ده',
            message: `ولّد حصص ${res.group.name} الشهر ده`,
          },
          {
            id: 'month_next',
            label: 'الشهر الجاي',
            message: `ولّد حصص ${res.group.name} الشهر الجاي`,
          },
        ],
      }
    }
    return {
      type: 'action',
      tool: 'generate_sessions',
      payload: { group_id: res.group.id, month },
    }
  }

  /**
   * (D140) إضافة طالب بصيغة قصيرة بلا فعل أمر: رقم موبايل + «موبايل» +
   * اسم مجموعة يطابق حرفياً = اقتراح إضافة مباشر. أي شرط ناقص = null
   * فيكمل المسار العادي (لا تخمين ولا افتراضي).
   */
  private async bareAddStudentStep(
    raw: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
  ): Promise<PlannedStep | null> {
    if (!/موبايل|جوال|تليفون/.test(raw)) return null
    const phone = extractEgyptianPhone(raw)
    if (!phone) return null
    const name = extractAddedStudentName(raw)
    if (!name) return null
    const groups = await loadGroupsOnce()
    const res = resolveGroupStrict(raw, groups)
    if (res.status !== 'one') return null
    return {
      type: 'action',
      tool: 'add_student',
      payload: { name, group_id: res.group.id, phone },
    }
  }

  /**
   * إضافة طالب: الاسم من النص الخام (لا المُطبَّع)، والمجموعة بالاسم،
   * ورقم الموبايل اختياري. غياب الاسم أو المجموعة = توضيح لا اقتراح ناقص.
   */
  private async planAddStudent(
    norm: string,
    raw: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    // (D140) المطابقة حرفية على النص الأصلي أولاً، ثم على المُطبَّع (لو
    // المدرّس كتب اسم المجموعة بفرانكو) — بلا تخمين وبلا افتراضي.
    let res: ReturnType<typeof resolveGroupStrict> = resolveGroupStrict(raw, groups)
    if (res.status === 'none') {
      const viaNorm = resolveGroupStrict(norm, groups)
      if (viaNorm.status !== 'none') res = viaNorm
    }
    const name = extractAddedStudentName(raw)
    const phone = extractEgyptianPhone(raw)
    if (!name) {
      return {
        type: 'answer',
        text: 'اكتب اسم الطالب في الأمر — مثال: «أضف طالب كريم سامي في مجموعة السبت».',
      }
    }
    if (res.status !== 'one') {
      return groupClarificationStep(
        groups,
        res.status === 'many'
          ? { status: 'many', matches: res.matches }
          : { status: 'none' },
        (groupName) =>
          `أضف طالب ${name}${phone ? ` وموبايله ${phone}` : ''} في ${groupName}`,
        res.status === 'none' && res.named
          ? 'مش لاقي المجموعة دي، تقصد أنهاي؟ اختار من الأزرار:'
          : undefined,
      )
    }
    const payload: Record<string, unknown> = { name, group_id: res.group.id }
    if (phone) payload.phone = phone
    // (D140) الاستبدال بيتعرض صريح في البروبوزال («مش لاقي «X» — هحطها
    // في «Y». صح؟») — مش بيتخفي.
    if (res.recoveredFrom) payload.group_recovered_from = res.recoveredFrom
    // كشف الطالب المكرر قبل أي اقتراح (طلب المالك 2026-12-11): نفس
    // الموبايل أو نفس الاسم = سؤال صريح بأزرار، ولا اقتراح إلا بعد
    // «ضيفه برضه» (والحارس نفسه مكرر عند التنفيذ).
    if (this.deps.loadStudents && this.activeTeacherId) {
      const allowDuplicate = /ضيفه برضه|ضيفها برضه|اضفه برضه|اكد الاضافه المكرره/.test(norm)
      if (!allowDuplicate) {
        let students: StudentRow[] = []
        try {
          students = await this.deps.loadStudents(this.activeTeacherId)
        } catch {
          students = []
        }
        const dup = findDuplicateStudent(students, name, phone)
        if (dup) {
          return {
            type: 'answer',
            text: `فيه طالب اسمه «${dup.name}» ${dup.samePhone ? 'بنفس الموبايل' : 'بنفس الاسم'} بالفعل في السنتر. تحب أضيفه تاني كصف جديد؟`,
            options: [
              {
                id: 'add_duplicate_yes',
                label: 'أيوه، ضيفه',
                message: `ضيفه برضه: ${raw.trim()}`,
              },
            ],
          }
        }
      } else {
        payload.allow_duplicate = true
      }
    }
    return { type: 'action', tool: 'add_student', payload }
  }

  /** ملخص واجب مجموعة — يحتاج مجموعة محددة بالاسم */
  private async planHomework(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    const exc = groupExceptionStep(norm, groups, (name) => `واجب ${name}`)
    if (exc && 'step' in exc) return exc.step
    const res: GroupResolution =
      exc && 'group' in exc
        ? { status: 'one', group: exc.group }
        : resolveGroupByName(norm, groups)
    if (res.status !== 'one') {
      return groupClarificationStep(groups, res, (name) => `واجب ${name}`)
    }
    return {
      type: 'read',
      tool: 'homework_summary',
      args: { group_id: res.group.id },
      ...recoveredGroupNote(res),
    }
  }

  /** حصص مجموعة في شهر — الشهر افتراضياً الحالي */
  private async planSessions(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    const exc = groupExceptionStep(norm, groups, (name) => `حصص ${name} الشهر ده`)
    if (exc && 'step' in exc) return exc.step
    const res: GroupResolution =
      exc && 'group' in exc
        ? { status: 'one', group: exc.group }
        : resolveGroupByName(norm, groups)
    if (res.status !== 'one') {
      return groupClarificationStep(groups, res, (name) => `حصص ${name} الشهر ده`)
    }
    const month = resolveMonthPhrase(norm, nowMs) ?? currentMonthKey(nowMs)
    return {
      type: 'read',
      tool: 'sessions_overview',
      args: { group_id: res.group.id, month },
      ...recoveredGroupNote(res),
    }
  }

  /** ملخص اليوم: التاريخ من ساعة المخطط والمجموعات من سياق السنتر */
  private async planDailyBrief(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    // استثناء صريح («ملخص اليوم إلا مجموعة السبت») يُصفّي قائمة
    // المجموعات نفسها — الملخص يجمع الكل أصلاً فالاستثناء طبيعي هنا
    const excluded = parseExcludedGroup(norm, groups)
    const active = excluded ? groups.filter((g) => g.id !== excluded.id) : groups
    if (excluded && active.length === 0) {
      return {
        type: 'answer',
        text: `«${excluded.name}» هي المجموعة الوحيدة المسجلة — استثناؤها من ملخص اليوم يلغي الملخص نفسه. اطلب «ملخص اليوم» من غير استثناء وهعرضه كامل.`,
      }
    }
    return {
      type: 'read',
      tool: 'daily_brief',
      args: {
        date: new Date(nowMs).toISOString().slice(0, 10),
        groups: active.map((g) => ({ id: g.id, name: g.name })),
      },
    }
  }

  /** تقرير مجموعة مركّب: مجموعة بالاسم + شهر (افتراضياً الحالي) */
  private async planGroupReport(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    const exc = groupExceptionStep(norm, groups, (name) => `تقرير ${name}`)
    if (exc && 'step' in exc) return exc.step
    const res: GroupResolution =
      exc && 'group' in exc
        ? { status: 'one', group: exc.group }
        : resolveGroupByName(norm, groups)
    if (res.status !== 'one') {
      return groupClarificationStep(groups, res, (name) => `تقرير ${name}`)
    }
    const month = resolveMonthPhrase(norm, nowMs) ?? currentMonthKey(nowMs)
    return {
      type: 'read',
      tool: 'group_report',
      args: { group_id: res.group.id, month },
      ...recoveredGroupNote(res),
    }
  }

  /**
   * مقارنة مجموعتين: اسمان في الرسالة = هما الطرفان؛ اسم واحد =
   * سؤال عن الطرف الثاني بأزرار الباقيات؛ لا اسم = توضيح المجموعة
   * المعتاد. الشهر افتراضياً الحالي.
   */
  private async planCompare(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
  ): Promise<PlannedStep> {
    const groups = await loadGroupsOnce()
    const res = resolveGroupByName(norm, groups)
    const month = resolveMonthPhrase(norm, nowMs) ?? currentMonthKey(nowMs)
    if (res.status === 'many' && res.matches.length === 2) {
      return {
        type: 'read',
        tool: 'compare_groups',
        args: { group_id_a: res.matches[0].id, group_id_b: res.matches[1].id, month },
      }
    }
    if (res.status === 'one') {
      const first = res.group
      const others = groups.filter((g) => g.id !== first.id)
      if (others.length === 0) {
        return {
          type: 'answer',
          text: 'المقارنة محتاجة مجموعتين — السنتر ده فيه مجموعة واحدة بس.',
        }
      }
      return {
        type: 'answer',
        text: `أقارن ${first.name} بإيه؟ اختار المجموعة التانية من الأزرار دي:`,
        options: others.map((g) => ({
          id: `group:${g.id}`,
          label: g.name,
          message: `قارن بين ${first.name} و${g.name}`,
        })),
      }
    }
    return groupClarificationStep(groups, res, (name) => `قارن بين ${name} ومجموعة تانية`)
  }

  /**
   * تلخيص المحادثة (جولة التطوير الثانية): «لخّص اللي عملناه» — عدّ
   * طلبات المدرّس السابقة في الحوار مصنّفة بنواياها من سجل النوايا
   * نفسه. التلخيص من نص الحوار المتاح للمخطط (طلبات المستخدم كما
   * أرسلها العميل) — لا يدّعي نتائج تنفيذ لا تصل المخطط أصلاً.
   */
  private conversationSummaryStep(
    norm: string,
    history: ChatHistoryTurn[],
  ): PlannedStep | null {
    if (!norm.includes('لخص')) return null
    if (!/(عملناه|سويناه|المحادثه|كلامنا|طلباتي|اللي فات)/.test(norm)) return null
    const userTurns = history.filter((t) => t.role === 'user')
    if (userTurns.length === 0) {
      return {
        type: 'answer',
        text: 'لسه مفيش طلبات سابقة في المحادثة دي ألخّصها — اطلب أي حاجة دلوقتي، وبعدها أقدر ألخّص اللي اتطلب.',
      }
    }
    const counts = new Map<string, number>()
    for (const turn of userTurns) {
      const intent = topScoredIntent(normalizeArabicText(turn.text))
      const label = intent
        ? (INTENT_REGISTRY.find((s) => s.intent === intent)?.label ?? 'طلبات تانية')
        : 'طلبات تانية'
      counts.set(label, (counts.get(label) ?? 0) + 1)
    }
    const lines = [...counts.entries()].map(([label, n]) => `• ${label}: ${n}`)
    return {
      type: 'answer',
      text: [
        `ملخص طلباتك في المحادثة دي (${countWordAr(userTurns.length, 'طلب', 'طلبين', 'طلبات', 'طلب')}):`,
        ...lines,
        'اطلب أي حاجة جديدة وأنا أكمّل من هنا.',
      ].join('\n'),
    }
  }

  /**
   * تذكير متابعة (جولة التطوير الثانية): «ذكّرني <موضوع> <ميعاد>» —
   * إجراء حفظ يُقترح ويُؤكَّد كأي كتابة. الميعاد: النهاردة/بكرة/
   * الأسبوع الجاي/بعد N يوم — وغياب أي ميعاد = بكرة (يظهر في معاينة
   * البطاقة بتاريخه الصريح قبل التأكيد فلا تخمين صامت). الموضوع من
   * نص المدرّس الخام بعد نزع فعل التذكير وكلمات الميعاد؛ غيابه =
   * سؤال بأزرار مواضيع جاهزة.
   */
  private planCreateReminder(
    norm: string,
    raw: string,
    nowMs: number,
  ): PlannedStep | null {
    if (!/(ذكرني|فكرني)/.test(norm)) return null
    let deltaDays = 1
    if (/(النهارده|اليوم)/.test(norm)) deltaDays = 0
    else if (/الاسبوع الجاي/.test(norm)) deltaDays = 7
    else {
      const after = norm.match(/بعد\s+(\S+)\s+(يوم|ايام)/)
      if (after) {
        const n = /^\d+$/.test(after[1])
          ? Number(after[1])
          : (ARABIC_NUMBER_WORDS[after[1]] ?? null)
        if (n !== null && n >= 1 && n <= 30) deltaDays = n
      }
    }
    const due = new Date(nowMs + deltaDays * 86_400_000).toISOString().slice(0, 10)
    const note = raw
      .replace(/ذكّ?رني|فكرني/g, ' ')
      .replace(/الأسبوع الجاي|الاسبوع الجاي|النهاردة|النهارده|بكرة|بكره|اليوم/g, ' ')
      .replace(/بعد\s+\S+\s+(يوم|ايام|أيام)/g, ' ')
      .replace(/\s+/g, ' ')
      .replace(/^[،,.\s]+|[،,.\s؟?]+$/g, '')
      .trim()
    if (!note) {
      return {
        type: 'answer',
        text: 'أذكّرك بإيه؟ اختار موضوع التذكير من الأزرار دي أو اكتبه في نفس الجملة — مثال: «ذكّرني أتابع المتأخرين بكرة».',
        options: [
          { id: 'remind_unpaid', label: 'متابعة المتأخرين', message: 'ذكّرني أتابع المتأخرين بكرة' },
          { id: 'remind_absence', label: 'متابعة الغياب', message: 'ذكّرني أتابع الغياب بكرة' },
          { id: 'remind_homework', label: 'متابعة الواجب', message: 'ذكّرني أراجع الواجب بكرة' },
        ],
      }
    }
    return {
      type: 'action',
      tool: 'create_reminder',
      payload: { note, due_date: due },
    }
  }

  /**
   * ذاكرة المدرّس الدائمة (بند تحسينات المالك ٢ — 0131): صيغ صريحة
   * بنيوية لا يخدمها تصنيف النية وحده:
   * • «افتكر إن…» / «خليك فاكر إن…» = حفظ بند (مفتاح قصير مشتق من
   *   أول كلمات المعلومة، أو قبل «:» إن كتبها المدرّس) — إجراء
   *   ببطاقة تأكيد كبقية الكتابات، لا حفظ صامت.
   * • «ناديني…» = الاسم المفضل بمفتاح ثابت ('الاسم المفضل').
   * • «انسَ…» = نسيان يُطابَق على البنود المحفوظة فعلياً (بالمفتاح
   *   أو بنص القيمة) — مطابقة وحيدة = إجراء تأكيد، وتعدّد/غياب =
   *   توضيح مصمم بخيارات، و«انسَ الكل» = مفتاح null (الكل).
   * عرض الذاكرة نفسه نية مسجّلة (memory_list) لا مرحلة نمطية.
   */
  private async planMemory(
    norm: string,
    raw: string,
    loadMemoryOnce: () => Promise<TeacherMemoryRow[]>,
  ): Promise<PlannedStep | null> {
    // الاسم المفضل: مفتاح ثابت حتى يتراكم بند واحد لا نسخ بصياغات
    const nameMatch = /(ناديني|اسمي المفضل|اسم الدلع|قولي يا)/.test(norm)
    if (nameMatch) {
      const value = raw
        .replace(/نادّ?يني|اسمي المفضل|اسم الدلع|قولي يا|قولي/g, ' ')
        .replace(/^[هو:\s،,.]+/, '')
        .replace(/\s+/g, ' ')
        .trim()
      if (!value) {
        return {
          type: 'answer',
          text: 'أناديك بإيه؟ اكتب الاسم بعد «ناديني» — مثال: «ناديني أبو كريم» وهفتكره على طول.',
        }
      }
      return {
        type: 'action',
        tool: 'memory_remember',
        payload: { mem_key: 'الاسم المفضل', mem_value: value },
      }
    }

    // النسيان: فعل صريح في أول الجملة أو «من ذاكرتك»
    // (بلا \b: حدود الكلمة في JS regex لا ترى الحروف العربية)
    const forgetCue =
      /^(انس|انسي|انسا)(?=\s|$)/.test(norm) || /(امسح|شيل).{0,12}ذاكرتك/.test(norm)
    if (forgetCue) {
      const items = await loadMemoryOnce()
      const rest = norm
        .replace(/^(انس|انسي|انسا)\s*/, '')
        .replace(/^(امسح|شيل)\s*/, '')
        .replace(/من ذاكرتك/g, '')
        .replace(/ذاكرتك/g, '')
        .replace(/اللي افتكرته/g, '')
        .replace(/^(ان|إن)\s+/, '')
        .replace(/[؟?\s]+$/, '')
        .trim()
      if (
        rest === '' ||
        ['الكل', 'كل حاجه', 'كل اللي فاكره', 'كله', 'كلها'].includes(rest)
      ) {
        if (items.length === 0) {
          return { type: 'answer', text: 'ذاكرتي عنك فاضية أصلاً — مفيش حاجة أنساها.' }
        }
        return {
          type: 'action',
          tool: 'memory_forget',
          payload: { mem_key: null },
        }
      }
      // المفتاح المخزن قد يكون فرانكو (لاتيني) بينما rest منقحر للعربي:
      // نقّح المخزن بنفس طبقة النقحرة قبل المقارنة، وطابق حرفيًا كمان
      // على النص الخام — يغطي المفاتيح اللي النقحرة ما تشتغلش عليها.
      const rawNorm = normalizeArabicText(raw).toLowerCase()
      const matches = items.filter((m) => {
        const key = normalizeArabicText(transliterateFrancoText(m.mem_key))
        const value = normalizeArabicText(transliterateFrancoText(m.mem_value))
        const keyRaw = normalizeArabicText(m.mem_key).toLowerCase()
        const valueRaw = normalizeArabicText(m.mem_value).toLowerCase()
        return (
          key === rest ||
          key.includes(rest) ||
          value.includes(rest) ||
          rawNorm.includes(keyRaw) ||
          rawNorm.includes(valueRaw)
        )
      })
      if (matches.length === 1) {
        return {
          type: 'action',
          tool: 'memory_forget',
          payload: { mem_key: matches[0].mem_key },
        }
      }
      if (matches.length === 0) {
        return {
          type: 'answer',
          text:
            items.length === 0
              ? 'ذاكرتي عنك فاضية أصلاً — مفيش حاجة أنساها.'
              : `مش لاقي في ذاكرتي حاجة باسم «${rest}». اللي فاكره عنك: ${items.map((m) => m.mem_key).join('، ')} — اختار اللي أنساه من الأزرار دي:`,
          ...(items.length > 0
            ? {
                options: items.slice(0, 5).map((m, i) => ({
                  id: `memory_forget_pick_${i}`,
                  label: `انسَ: ${m.mem_key}`,
                  message: `انسَ ${m.mem_key}`,
                })),
              }
            : {}),
        }
      }
      return {
        type: 'answer',
        text: `«${rest}» بيطابق أكتر من بند في ذاكرتي — أنهو اللي أنساه؟`,
        options: matches.slice(0, 5).map((m, i) => ({
          id: `memory_forget_pick_${i}`,
          label: `انسَ: ${m.mem_key}`,
          message: `انسَ ${m.mem_key}`,
        })),
      }
    }

    // التذكّر الصريح: فعل افتكر/خليك فاكر/احفظ عندك في أول الجملة
    const rememberCue =
      /^(افتكر|خليك فاكر|احفظ عندك|سجل عندك)(?=\s|:|$)/.test(norm) ||
      /(^|\s)(افتكر ان|خليك فاكر ان)(?=\s|$)/.test(norm)
    if (!rememberCue) return null
    const content = raw
      .replace(/^(افتكر|افتكري|خليك فاكر|احفظ عندك|سجل عندك)\s*/i, '')
      .replace(/^(إن|ان|أن)(?=\s|$)\s*/, '')
      .replace(/^[:：،\-\s]+/, '')
      .replace(/\s+/g, ' ')
      .trim()
    if (!content) {
      return {
        type: 'answer',
        text: 'أفتكر إيه؟ اكتب المعلومة بعد «افتكر إن» — مثال: «افتكر إن حصتي المفضلة يوم السبت»، أو بمفتاح وقيمة: «افتكر: رقم الواتساب — 0100».',
        options: [
          { id: 'memory_list', label: 'ذاكرة المساعد عنك', message: 'إنت فاكر عني إيه؟' },
        ],
      }
    }
    if (content.length > 500) {
      return {
        type: 'answer',
        text: 'المعلومة دي أطول من حدّ الذاكرة (500 حرف) — اختصرها شوية وابعتهالي تاني.',
      }
    }
    let memKey: string
    let memValue = content
    const colonAt = content.indexOf(':')
    if (colonAt > 0 && colonAt <= 80) {
      memKey = content.slice(0, colonAt).trim()
      const after = content.slice(colonAt + 1).trim()
      if (after) memValue = after
    } else {
      memKey = content.split(/\s+/).slice(0, 3).join(' ').slice(0, 80)
    }
    if (!memKey) return null
    return {
      type: 'action',
      tool: 'memory_remember',
      payload: { mem_key: memKey, mem_value: memValue },
    }
  }

  /**
   * قواعد التنبيه الشرطية (جولة التطوير الثانية): «لو غاب… بلّغني» =
   * حفظ قاعدة تُقيَّم عند الطلب — قراءة وتقييم فقط، والإنشاء نفسه
   * إجراء ببطاقة تأكيد كأي كتابة. بلا حدّ صريح = سؤال بأزرار حدود.
   * والحذف بنفس البنية («شيل تنبيه الغياب») — بلا عدد = كل القواعد
   * (يُصرَّح بذلك في معاينة البطاقة).
   */
  private planAlertRule(norm: string): PlannedStep | null {
    const absenceCue = /(غاب|غياب|غايب|تغيب|محضرش|مبيجيش)/.test(norm)
    if (includesAnyArabic(norm, ['شيل', 'الغي', 'امسح', 'احذف', 'وقف']) &&
      norm.includes('تنبيه')) {
      const n = firstNumberIn(norm)
      return {
        type: 'action',
        tool: 'delete_alert_rule',
        payload: { min_absences: n !== null && n >= 1 && n <= 50 ? n : 0 },
      }
    }
    const conditional = /(^|\s)(لو|اذا)\s/.test(norm) || norm.startsWith('لو ')
    const notifyCue = /(بلغني|نبهني|علمني|خبرني|قولي)/.test(norm)
    if (!conditional || !notifyCue || !absenceCue) return null
    const n = firstNumberIn(norm)
    if (n === null || n < 1 || n > 50) {
      return {
        type: 'answer',
        text: 'أبلّغك لما طالب يغيب أكتر من كام مرة؟ اختار الحدّ من الأزرار دي:',
        options: [
          { id: 'alert_min_2', label: 'أكتر من مرتين', message: 'لو غاب طالب أكتر من مرتين بلّغني' },
          { id: 'alert_min_3', label: 'أكتر من 3 مرات', message: 'لو غاب طالب أكتر من 3 مرات بلّغني' },
          { id: 'alert_min_5', label: 'أكتر من 5 مرات', message: 'لو غاب طالب أكتر من 5 مرات بلّغني' },
        ],
      }
    }
    return {
      type: 'action',
      tool: 'create_alert_rule',
      payload: { kind: 'absence', min_absences: n },
    }
  }

  /**
   * صيغة «فين + كيان» (جولة التطوير الثانية): سؤال مكان/وصول عن طالب
   * أو مجموعة = بحث موحّد — بشرط غياب «حصص» (سؤال المواعيد «فين
   * حصص…؟» ليس بحث كيان). مرحلة نمطية لا إشارة سجل: «فين» تتطابق
   * ضبابياً مع «في» في محرك التشابه فتخطف أسئلة لا تخصها.
   */
  private async planFeinSearch(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
  ): Promise<PlannedStep | null> {
    if (!norm.includes('فين')) return null
    if (norm.includes('حصص')) return null
    if (!/(مجموعه|طالب|طالبه)/.test(norm)) return null
    return this.planEntitySearch(norm, loadGroupsOnce)
  }

  /**
   * بحث موحّد عن كيان (جولة التطوير الثانية): الاستعلام من النص بعد
   * نزع أفعال/حروف البحث ونوع الكيان — والبحث الفعلي (طلاب/مجموعات/
   * حصص قادمة) في أداة القراءة بالمطابقة الضبابية نفسها. استعلام
   * فارغ بعد النزع = سؤال مصمم لا بحث أعمى.
   */
  private async planEntitySearch(
    norm: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
  ): Promise<PlannedStep> {
    let query = ` ${norm} `
    for (const phrase of [
      ' دور علي ',
      ' ابحث عن ',
      ' ابحث ',
      ' فين الطالب ',
      ' فين المجموعه ',
      ' اوصل ل ',
      ' طالب اسمه ',
      ' اسمه ',
      ' اسم ',
      ' طالب ',
      ' مجموعه ',
      ' فين ',
      ' عن ',
    ]) {
      query = query.split(phrase).join(' ')
    }
    query = query.replace(/\s+/g, ' ').replace(/[؟?]+$/g, '').trim()
    if (!query) {
      return {
        type: 'answer',
        text: 'أدوّر على مين؟ اكتب الاسم في نفس الجملة — مثال: «دوّر على كريم سامي» أو «فين مجموعة السبت؟».',
      }
    }
    const groups = await loadGroupsOnce()
    return {
      type: 'read',
      tool: 'entity_search',
      args: { query, groups: groups.map((g) => ({ id: g.id, name: g.name })) },
    }
  }


  /**
   * حارس الأسماء في أسئلة القراءة (عيب 2026-12-11): سؤال فيه اسم شخص
   * إما يخصّ الطالب المطابق، أو يوقّف ويسأل «تقصد مين؟» — ولا يسقط
   * أبداً على استعلام المركز كله (١٢١٣٠ ج ظهرت لحد مش طالبها).
   */
  private async planNameScopedRead(
    tool: 'unpaid_students' | 'absence_summary',
    norm: string,
  ): Promise<PlannedStep | null> {
    if (!this.deps.loadStudents || !this.activeTeacherId) return null
    const candidate = extractNameCandidate(norm)
    if (!candidate) return null
    let students: StudentRow[] = []
    try {
      students = await this.deps.loadStudents(this.activeTeacherId)
    } catch {
      return null
    }
    if (students.length === 0) return null
    const normalized = (v: string) => normalizeArabicText(v).replace(/\s+/g, ' ').trim()
    const cand = normalized(candidate)
    const exact = students.filter((s) => {
      const name = normalized(s.name)
      return name === cand || name.includes(cand) || cand.includes(name)
    })
    if (exact.length === 1) {
      return { type: 'read', tool, args: { student_name: exact[0].name } }
    }
    const pool = exact.length > 1 ? exact.map((s) => s.name) : nearestNames(candidate, students.map((s) => s.name))
    const lines = pool.slice(0, 3).map((n) => `• ${n}`)
    const body = pool.length
      ? [`مفيش طالب اسمه «${candidate}» بشكل مؤكد.`, 'تقصد مين؟', ...lines, 'اكتب الاسم زي ما هو مسجّل عندك.']
      : [`مفيش طالب اسمه «${candidate}» في المركز.`, 'اكتب الاسم زي ما هو مسجّل عندك، أو اطلب «مين عليه متأخرات؟» لقايمة المركز.']
    return { type: 'answer', text: body.join('\n') }
  }

  /** إرسال نية واحدة لمعالجها — جدول الإرسال الوحيد لكل مسارات التوجيه */
  private async dispatchIntent(
    intent: SimilarityIntent,
    norm: string,
    raw: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
    rawOriginal?: string,
  ): Promise<PlannedStep> {
    switch (intent) {
      case 'help':
        return {
          type: 'answer',
          text: deterministicCapabilitiesText(),
          options: deterministicCapabilityOptions(),
        }
      case 'generate_sessions':
        return this.planGenerateSessions(norm, loadGroupsOnce, nowMs)
      case 'add_student':
        return this.planAddStudent(norm, rawOriginal ?? raw, loadGroupsOnce)
      case 'unpaid_students': {
        const scoped = await this.planNameScopedRead('unpaid_students', norm)
        return scoped ?? unpaidReadStep()
      }
      case 'absence_summary': {
        const base = absenceReadStep(norm, nowMs)
        const scoped = await this.planNameScopedRead('absence_summary', norm)
        if (!scoped) return base
        if (scoped.type === 'read' && base.type === 'read') {
          return { ...scoped, args: { ...base.args, ...scoped.args } }
        }
        return scoped
      }
      case 'collection_summary':
        return collectionReadStep(norm, nowMs)
      case 'homework_summary':
        return this.planHomework(norm, loadGroupsOnce)
      case 'sessions_overview':
        return this.planSessions(norm, loadGroupsOnce, nowMs)
      case 'daily_brief':
        return this.planDailyBrief(norm, loadGroupsOnce, nowMs)
      case 'group_report':
        return this.planGroupReport(norm, loadGroupsOnce, nowMs)
      case 'compare_groups':
        return this.planCompare(norm, loadGroupsOnce, nowMs)
      case 'entity_search':
        return this.planEntitySearch(norm, loadGroupsOnce)
      case 'alert_status':
        return { type: 'read', tool: 'alert_status', args: {} }
      case 'memory_list':
        return { type: 'read', tool: 'memory_list', args: {} }
    }
  }

  /**
   * إجراء مجمّع من تعادل إجراءات: تعادل القمة بين نيّات إجراء فقط
   * (توليد حصص + إضافة طالب) = طلب متسلسل واحد — كل معالج يبني
   * خطوته من النص الكامل. الحزمة كلها تقترح مرة واحدة وتُؤكَّد مرة
   * واحدة (نفس آلة الهاش).
   *
   * حزمة جزئية (جولة التطوير الثانية — سدّ فجوة #315 المعلنة): إن
   * رجع معالج نية بتوضيح (كيان ناقص) لا يسقط التجميع كله: الخطوة
   * تُعلَن مُتخطّاة بسببها في حمولة الحزمة نفسها (فتظهر في المعاينة
   * والنتيجة)، والباقي يُبنى. سقوط الكل (صفر خطوات قابلة للبناء) =
   * null فيرجع التعادل لتوضيحه المعتاد كما كان.
   */
  private async tryBatchActions(
    tied: { intent: SimilarityIntent; score: number }[],
    norm: string,
    raw: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
    rawOriginal?: string,
  ): Promise<PlannedStep | null> {
    const ACTION_INTENTS: ReadonlySet<SimilarityIntent> = new Set([
      'generate_sessions',
      'add_student',
    ])
    if (tied.length < 2 || tied.length > 3) return null
    if (!tied.every((t) => ACTION_INTENTS.has(t.intent))) return null
    const SKIP_REASONS: Record<string, string> = {
      add_student: 'إضافة الطالب ناقصة البيانات (الاسم أو المجموعة مش متحددة في الطلب)',
      generate_sessions: 'توليد الحصص ناقص التحديد (المجموعة أو الشهر مش متحدد في الطلب)',
    }
    const steps: { tool: string; payload: Record<string, unknown> }[] = []
    const skipped: BatchSkip[] = []
    for (const t of tied) {
      const step = await this.dispatchIntent(
        t.intent,
        norm,
        raw,
        loadGroupsOnce,
        nowMs,
        rawOriginal,
      )
      if (step.type === 'action' && step.tool !== 'batch_actions') {
        steps.push({ tool: step.tool, payload: step.payload })
      } else if (step.type === 'action') {
        // معالج رجع حزمة بنفسه (توليد متعدد الشهور/المجموعات): حزمة
        // داخل حزمة مرفوضة بنيوياً — تُعلَن مُتخطّاة لا تُبتلع.
        skipped.push({
          tool: t.intent,
          reason: 'الطلب ده مركّب وبيتنفذ لوحده — اطلبه في رسالة منفصلة',
        })
      } else {
        skipped.push({
          tool: t.intent,
          reason: SKIP_REASONS[t.intent] ?? 'بيانات الخطوة ناقصة — اطلبها لوحدها وهنسألك عن الناقص',
        })
      }
    }
    if (steps.length === 0) return null
    return {
      type: 'action',
      tool: 'batch_actions',
      payload: { steps, ...(skipped.length > 0 ? { skipped } : {}) },
    }
  }

  /**
   * توجيه التصنيف الاحتمالي (جدول إرسال النوايا): فائز وحيد فوق عتبة
   * الثقة وبهامش واضح يُمرَّر لمعالج نيته نفسه (نفس حلّ الكيانات
   * وآلة التأكيد)؛ تعادل القمة (أكثر من نية داخل الهامش) = توضيح
   * مصمم ببدائل مرتّبة بالثقة — إلا تعادل الإجراءات وحده فيُبنى منه
   * إجراء مجمّع بتأكيد واحد؛ دون العتبة = null فيكمل الرد المصمم.
   * إضافة نية جديدة = إدخال في INTENT_REGISTRY + سطر في جدول الإرسال.
   */
  private async routeByIntent(
    norm: string,
    raw: string,
    loadGroupsOnce: () => Promise<{ id: string; name: string }[]>,
    nowMs: number,
    // (D140) النص الأصلي كما كتبه المدرّس. `raw` هنا نسخة النقحرة
    // (اللاتيني اتحوّل عربي)، فاستخراج اسم الطالب منها كان بيرجّع
    // «تاست-قا-اسس» بدل TEST-QA-ASS.
    rawOriginal?: string,
  ): Promise<PlannedStep | null> {
    let scored = scoreSimilarityIntents(norm)
    if (scored.length === 0) return null
    // الجولة الثالثة — طبقات تعديل فوق التسجيل الخام، بالترتيب:
    // ١) نطاق النفي يُخمّد المنفيّ صراحة ولو تطابق حرفياً.
    scored = applyNegationScope(norm, scored)
    // ٢) ترجيح الكيانات: نية تملك مجموعة/شهر/نطاقاً حاضراً فعلاً
    //    في بيانات المدرّس تتقدّم، ونية بلا كيانها الإلزامي تنخفض.
    const groups = await loadGroupsOnce()
    scored = applyEntityAdjustments(scored, {
      groupMentioned: mentionsAnyGroup(norm, groups),
      monthMentioned: resolveMonthPhrase(norm, nowMs) !== null,
      rangeMentioned:
        resolveRelativeDateRange(norm, nowMs) !== null ||
        parseExplicitDateRange(norm) !== null,
    })
    // ٣) انحياز التعلّم من تصحيحات المدرّس المحفوظة: حسم سابق لنفس
    //    التعادل يُحترم بلا إعادة سؤال (يُتجاوز به منطق التعادل).
    let learnedWinner: SimilarityIntent | null = null
    if (this.deps.loadIntentCorrections && this.activeTeacherId) {
      const signals = await this.deps
        .loadIntentCorrections(this.activeTeacherId)
        .catch(() => [] as IntentCorrectionSignal[])
      const bias = applyCorrectionBias(scored, signals)
      scored = bias.scored
      learnedWinner = bias.learnedWinner
    }
    if (scored.length === 0) return null
    const top = scored[0]
    if (top.score < INTENT_ROUTE_CONFIDENCE) return null
    if (learnedWinner !== null && top.intent === learnedWinner) {
      return this.dispatchIntent(top.intent, norm, raw, loadGroupsOnce, nowMs, rawOriginal)
    }
    const tieMargin = Math.min(
      INTENT_TIE_MARGIN,
      Math.max(0.08, top.score * 0.1),
    )
    // منافس التعادل يجب أن يكون متأهّلاً بنفسه فوق عتبة التوجيه:
    // نية دونها (ضجيج 0.60) ليست بديلاً معقولاً يُسأل عنه — وجودها
    // داخل الهامش كان يحوّل توجيهات صحيحة إلى توضيحات زائدة
    const tied = scored.filter(
      (s) => s.score >= INTENT_ROUTE_CONFIDENCE && top.score - s.score < tieMargin,
    )
    if (tied.length > 1) {
      // تعادل قراءة × توليد في صيغة سؤال (الجولة الخامسة): «مين
      // محضرش الحصص؟» كانت تعادلاً زائفاً لأن «محضرش» تحمل «حضر»
      // (فعل تجهيز التوليد) حرفياً — لكن السؤال لا يولّد حصصاً
      // أبداً: التوليد أمر تنفيذي، فحين يتعادل مع قراءة في جملة
      // استفهامية تُحسم القراءة. التعادل بلا استفهام يبقى توضيحاً
      const READ_INTENTS: ReadonlySet<SimilarityIntent> = new Set([
        'unpaid_students', 'absence_summary', 'collection_summary',
        'homework_summary', 'sessions_overview', 'daily_brief',
        'group_report', 'compare_groups', 'entity_search', 'alert_status',
      ])
      if (
        tied.length === 2 &&
        tied.some((t) => t.intent === 'generate_sessions') &&
        tied.some((t) => READ_INTENTS.has(t.intent)) &&
        looksLikeQuestion(raw, norm)
      ) {
        const read = tied.find((t) => READ_INTENTS.has(t.intent))
        if (read) {
          return this.dispatchIntent(read.intent, norm, raw, loadGroupsOnce, nowMs, rawOriginal)
        }
      }
      const batch = await this.tryBatchActions(tied, norm, raw, loadGroupsOnce, nowMs, rawOriginal)
      if (batch) return batch
      return {
        type: 'answer',
        text: similarityTieText(tied),
        options: similarityTieOptions(tied),
      }
    }
    return this.dispatchIntent(top.intent, norm, raw, loadGroupsOnce, nowMs, rawOriginal)
  }
}

function hasToolPermission(ctx: CallerContext, spec: ToolSpec): boolean {
  if (ctx.role === 'owner') return true
  if (ctx.permissions[spec.permission] !== true) return false
  // الأدوات المركّبة: صلاحيات كل مجالاتها شرط معاً (تقاطع لا اتحاد)
  return (spec.alsoPermissions ?? []).every((p) => ctx.permissions[p] === true)
}

/** خطوات حزمة إجراءات من حمولة مخزّنة/مقترحة — أو null عند أي خلل شكل */
export interface BatchStep {
  tool: string
  payload: Record<string, unknown>
}

/**
 * خطوة مُتخطّاة معلنة في حزمة جزئية (جولة التطوير الثانية — سدّ فجوة
 * #315): إجراء طلبه المدرّس ولم يُبنَ لعجز كيانه وقت التخطيط أو وقت
 * التأكيد — يُصرَّح به في المعاينة والنتيجة، لا يختفي بصمت أبداً.
 */
export interface BatchSkip {
  tool: string
  /** سبب التخطي بجملة عربية جاهزة للعرض على المدرّس */
  reason: string
}

/** خطوات الحزمة المُتخطّاة المعلنة — [] عند غيابها، وnull عند خلل شكلها */
export function batchSkippedOf(payload: Record<string, unknown>): BatchSkip[] | null {
  const skipped = payload.skipped
  if (skipped === undefined) return []
  if (!Array.isArray(skipped) || skipped.length > 3) return null
  const out: BatchSkip[] = []
  for (const item of skipped) {
    if (
      !isRecord(item) ||
      typeof item.tool !== 'string' ||
      typeof item.reason !== 'string' ||
      item.reason.trim() === ''
    ) {
      return null
    }
    if (item.tool === 'batch_actions') return null
    out.push({ tool: item.tool, reason: item.reason })
  }
  return out
}

export function batchStepsOf(payload: Record<string, unknown>): BatchStep[] | null {
  const steps = payload.steps
  if (!Array.isArray(steps) || steps.length < 1 || steps.length > 3) return null
  // عقد الجولة الثانية: الحزمة خطوة قابلة للتنفيذ واحدة على الأقل،
  // ومجموع (الخطوات + المُتخطّاة المعلنة) بين 2 و4 — فالحزمة الجزئية
  // (خطوة + تخطٍّ معلن) صالحة، والخطوة الوحيدة بلا أي سياق مجمّع لا.
  const skipped = batchSkippedOf(payload)
  if (skipped === null) return null
  const total = steps.length + skipped.length
  if (total < 2 || total > 4) return null
  const out: BatchStep[] = []
  for (const item of steps) {
    if (!isRecord(item) || typeof item.tool !== 'string' || !isRecord(item.payload)) {
      return null
    }
    if (item.tool === 'batch_actions') return null
    out.push({ tool: item.tool, payload: item.payload })
  }
  return out
}

// ----------------------------------------------------------------------------
// دوال حساب نقية (تُختبر مباشرة في المحاكاة)
// ----------------------------------------------------------------------------

function round2(n: number): number {
  return Math.round(n * 100) / 100
}

function isIsoDate(s: string): boolean {
  return /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(Date.parse(s))
}

export interface UnpaidStudentLine {
  student_id: string
  name: string
  balance: number
  overdue_balance: number
  open_invoices: number
}

export function computeUnpaid(
  balances: BalanceRow[],
  students: StudentRow[],
  currentMonth: string,
): { students: UnpaidStudentLine[]; count: number; total_balance: number; overdue_total: number } {
  const names = new Map(students.map((s) => [s.id, s.name]))
  const byStudent = new Map<string, UnpaidStudentLine>()
  for (const b of balances) {
    if (b.balance <= 0) continue
    const cur = byStudent.get(b.student_id) ?? {
      student_id: b.student_id,
      name: names.get(b.student_id) ?? '',
      balance: 0,
      overdue_balance: 0,
      open_invoices: 0,
    }
    cur.balance = round2(cur.balance + b.balance)
    if (b.period_month < currentMonth) {
      cur.overdue_balance = round2(cur.overdue_balance + b.balance)
    }
    cur.open_invoices += 1
    byStudent.set(b.student_id, cur)
  }
  const rows = [...byStudent.values()].sort((a, b) => b.balance - a.balance)
  return {
    students: rows,
    count: rows.length,
    total_balance: round2(rows.reduce((s, r) => s + r.balance, 0)),
    overdue_total: round2(rows.reduce((s, r) => s + r.overdue_balance, 0)),
  }
}

export interface AbsenceLine {
  student_id: string
  name: string
  absences: number
}

export function computeAbsence(
  attendance: AttendanceRow[],
  students: StudentRow[],
  minAbsences: number,
  range?: { from: string; to: string },
): { students: AbsenceLine[]; total_absences: number; marked_rows: number } {
  const names = new Map(students.map((s) => [s.id, s.name]))
  const counts = new Map<string, number>()
  let marked = 0
  for (const row of attendance) {
    if (row.status === null) continue
    // فترة الطلب (إن وُجدت): صف بلا تاريخ حصة لا يُحسب داخل فترة
    // محددة (لا يمكن إثبات أنه فيها)، وصف بتاريخ خارجها يُطرح.
    if (range) {
      const date = row.session_date ?? ''
      if (!date || date < range.from || date > range.to) continue
    }
    marked += 1
    if (row.status === 'a') {
      counts.set(row.student_id, (counts.get(row.student_id) ?? 0) + 1)
    }
  }
  const rows = [...counts.entries()]
    .map(([student_id, absences]) => ({
      student_id,
      name: names.get(student_id) ?? '',
      absences,
    }))
    .filter((r) => r.absences >= minAbsences)
    .sort((a, b) => b.absences - a.absences)
  return {
    students: rows,
    total_absences: [...counts.values()].reduce((s, n) => s + n, 0),
    marked_rows: marked,
  }
}

export function computeCollection(
  payments: PaymentRow[],
): { total: number; count: number; by_method: Record<string, number> } {
  // دلالة السجل الصافي (نفس view ‏invoice_balances): دفعات العكس صفوف
  // سالبة بقيمتها، فالمجموع المباشر هو الصافي الفعلي للفترة.
  const byMethod: Record<string, number> = {}
  let total = 0
  for (const p of payments) {
    total += p.amount
    byMethod[p.method] = round2((byMethod[p.method] ?? 0) + p.amount)
  }
  return { total: round2(total), count: payments.length, by_method: byMethod }
}

/** حاضر فعلياً — نفس دلالة isAttended في التطبيق (p/l/m) */
function isAttendedStatus(status: string | null): boolean {
  return status === 'p' || status === 'l' || status === 'm'
}

export interface HomeworkPendingLine {
  student_id: string
  name: string
}

/**
 * ملخص واجب حصة واحدة — نفس دلالة summarizeHomework في التطبيق:
 * المتابعة للحاضرين أساساً؛ الغائب ومن بلا حالة لا يدخلون العدّادات.
 */
export function computeHomeworkSummary(
  session: SessionRow | null,
  marks: HomeworkMarkRow[],
  students: StudentRow[],
): {
  session: { id: string; session_date: string; start_time: string } | null
  attended: number
  submitted: number
  pending: number
  rate: number | null
  pending_students: HomeworkPendingLine[]
} {
  if (!session) {
    return { session: null, attended: 0, submitted: 0, pending: 0, rate: null, pending_students: [] }
  }
  const names = new Map(students.map((s) => [s.id, s.name]))
  let attended = 0
  let submitted = 0
  const pendingStudents: HomeworkPendingLine[] = []
  for (const m of marks) {
    if (m.session_id !== session.id) continue
    if (!isAttendedStatus(m.status)) continue
    attended += 1
    if (m.homework_done) submitted += 1
    else pendingStudents.push({ student_id: m.student_id, name: names.get(m.student_id) ?? '' })
  }
  return {
    session: { id: session.id, session_date: session.session_date, start_time: session.start_time },
    attended,
    submitted,
    pending: attended - submitted,
    rate: attended > 0 ? Math.round((submitted / attended) * 100) : null,
    pending_students: pendingStudents,
  }
}

// ----------------------------------------------------------------------------
// نص الإجابة المختصر (بند 6 «هـ» — تقصير الردود): من بيانات القراءة نفسها
// يُبنى نص عربي واحد — عنوان + سطر إجماليات + أول 5 أسطر تفصيلية +
// «…وN كمان» عند التجاوز — ويُرفق بردّ القراءة في حقل answer_text
// الإضافي. حمولة التدقيق تبقى البيانات الكاملة كما هي بلا مساس،
// والعميل يعرض النص عند حضوره ويرجع للعرض الهيكلي عند غيابه (نشر
// أقدم) — نفس تسامح needs_key في طبقة BYOK. الصياغات مرآة مفاتيح
// assistant.read* في العميل حرفياً قدر الإمكان.
// ----------------------------------------------------------------------------

/** أقصى أسطر تفصيلية في نص الإجابة المختصر */
export const READ_ANSWER_MAX_LINES = 5

const READ_METHOD_LABELS: Record<string, string> = {
  cash: 'كاش',
  instapay: 'إنستاباي',
  wallet: 'محفظة',
  card: 'كارت',
}

function answerRecord(v: unknown): Record<string, unknown> | null {
  return typeof v === 'object' && v !== null && !Array.isArray(v)
    ? (v as Record<string, unknown>)
    : null
}

function answerRows(v: unknown): Record<string, unknown>[] {
  if (!Array.isArray(v)) return []
  const rows: Record<string, unknown>[] = []
  for (const item of v) {
    const rec = answerRecord(item)
    if (rec) rows.push(rec)
  }
  return rows
}

function answerNum(v: unknown): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : 0
}

function answerStr(v: unknown): string {
  return typeof v === 'string' ? v : ''
}

function answerName(row: Record<string, unknown>): string {
  return answerStr(row.name) || answerStr(row.student_id)
}

function answerMoney(n: number): string {
  return `${n.toLocaleString('en-US')} ج`
}

/** أسماء الشهور العربية لعرض مفاتيح الشهور/التواريخ في الردود */
const AR_MONTH_LABELS = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
]

/**
 * مفتاح شهر «2026-11» ← «نوفمبر 2026» (جولة التطوير السادسة: لا
 * مفاتيح خام في وجه المدرّس). صيغة غير متوقعة ترجع كما هي.
 */
export function formatMonthKeyAr(monthKey: string): string {
  const m = /^(\d{4})-(\d{2})$/.exec(monthKey)
  if (!m) return monthKey
  const month = Number(m[2])
  if (month < 1 || month > 12) return monthKey
  return `${AR_MONTH_LABELS[month - 1]} ${m[1]}`
}

/** تاريخ ISO ‏«2026-11-25» ← «25 نوفمبر 2026» — وغير المتوقع كما هو */
export function formatDateAr(isoDate: string): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(isoDate)
  if (!m) return isoDate
  const month = Number(m[2])
  if (month < 1 || month > 12) return isoDate
  return `${Number(m[3])} ${AR_MONTH_LABELS[month - 1]} ${m[1]}`
}

/**
 * عدد + اسم معدود بصياغة عربية سليمة (جولة التطوير السادسة):
 * ٢ ← المثنى، ٣–١٠ ← جمع القلة، وغيرها (١ و١١+) ← صيغة «الكثير»
 * (المفرد المنصوب غالباً). الأرقام غربية دائماً — أسلوب موحّد في
 * كل مخرجات المساعد. مثال: countWordAr(2,'طالب','طالبين','طلاب',
 * 'طالب') = «2 طالبين»، و(7,...) = «7 طلاب»، و(15,...) = «15 طالب».
 */
export function countWordAr(
  n: number,
  one: string,
  two: string,
  few: string,
  many: string,
): string {
  if (n === 2) return `${n} ${two}`
  if (n >= 3 && n <= 10) return `${n} ${few}`
  if (n === 1) return `${n} ${one}`
  return `${n} ${many}`
}

/** «N طالب» بصياغاتها — اختصار للاسم الأكثر تكراراً في الردود */
function studentsWordAr(n: number): string {
  return countWordAr(n, 'طالب', 'طالبين', 'طلاب', 'طالب')
}

/** «N مرة» بصياغاتها (مرتين/مرات) — المثنى بلا رقم مكرر: «غاب مرتين» لا «غاب 2 مرتين» */
function timesWordAr(n: number): string {
  if (n === 2) return 'مرتين'
  return countWordAr(n, 'مرة', 'مرتين', 'مرات', 'مرة')
}

/** «N دفعة» بصياغاتها (دفعتين/دفعات) */
function paymentsWordAr(n: number): string {
  return countWordAr(n, 'دفعة', 'دفعتين', 'دفعات', 'دفعة')
}

/** سطر «…وN كمان» عند تجاوز الأسطر حدّ النص المختصر — أو null */
function answerRestLine(total: number, maxLines: number = READ_ANSWER_MAX_LINES): string | null {
  const rest = total - maxLines
  return rest > 0 ? `…و${rest} كمان` : null
}

export function buildReadAnswerText(
  tool: string,
  data: unknown,
  opts?: { maxLines?: number },
): string | null {
  const maxLines = opts?.maxLines ?? READ_ANSWER_MAX_LINES
  const d = answerRecord(data)
  if (!d) return null
  if (tool === 'unpaid_students') {
    const rows = answerRows(d.students)
    if (rows.length === 0) return 'المتأخرات الحالية\nمفيش طلاب عليهم متأخرات.'
    const lines = rows.slice(0, maxLines).map((r) => {
      const base = `• ${answerName(r)}: ${answerMoney(answerNum(r.balance))}`
      return answerNum(r.overdue_balance) > 0
        ? `${base} (منها متأخرة ${answerMoney(answerNum(r.overdue_balance))})`
        : base
    })
    const rest = answerRestLine(rows.length, maxLines)
    return [
      'المتأخرات الحالية',
      `الإجمالي: ${answerMoney(answerNum(d.total_balance))} — على ${studentsWordAr(answerNum(d.count))}`,
      ...lines,
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'absence_summary') {
    const rows = answerRows(d.students)
    const range = answerRecord(d.range)
    const periodLine =
      range && answerStr(range.from) && answerStr(range.to)
        ? `الفترة: من ${formatDateAr(answerStr(range.from))} إلى ${formatDateAr(answerStr(range.to))}`
        : null
    if (rows.length === 0) {
      return [
        'الغياب المتكرر',
        ...(periodLine ? [periodLine] : []),
        'مفيش طالب عدّى حد الغياب.',
      ].join('\n')
    }
    const lines = rows
      .slice(0, maxLines)
      .map((r) => `• ${answerName(r)}: غاب ${timesWordAr(answerNum(r.absences))}`)
    const rest = answerRestLine(rows.length, maxLines)
    return [
      'الغياب المتكرر',
      ...(periodLine ? [periodLine] : []),
      `إجمالي الغياب: ${timesWordAr(answerNum(d.total_absences))}`,
      ...lines,
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'collection_summary') {
    const byMethod = answerRecord(d.by_method) ?? {}
    // ترتيب منظّم (جولة التطوير السادسة): الوسائل المعروفة بقيمتها
    // تنازلياً — الأكبر أولاً — وأي وسائل غير معروفة تُجمَّع في بند
    // «أخرى» واحد أخير بدل أسطر مكررة بنفس الاسم.
    const known: [string, number][] = []
    let otherTotal = 0
    let hasOther = false
    for (const [method, amount] of Object.entries(byMethod)) {
      if (READ_METHOD_LABELS[method]) known.push([method, answerNum(amount)])
      else {
        otherTotal += answerNum(amount)
        hasOther = true
      }
    }
    known.sort((a, b) => b[1] - a[1])
    const entries: [string, number][] = hasOther
      ? [...known, ['__other__', otherTotal]]
      : known
    const lines = entries
      .slice(0, maxLines)
      .map(
        ([method, amount]) =>
          `• ${method === '__other__' ? 'أخرى' : READ_METHOD_LABELS[method]}: ${answerMoney(amount)}`,
      )
    const rest = answerRestLine(entries.length, maxLines)
    return [
      'التحصيل في الفترة',
      `الإجمالي: ${answerMoney(answerNum(d.total))} من ${paymentsWordAr(answerNum(d.count))}`,
      ...lines,
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'homework_summary') {
    const session = answerRecord(d.session)
    if (!session) return 'المجموعة دي لسه ما عندهاش حصص.'
    const pending = answerRows(d.pending_students)
    const lines = pending.slice(0, maxLines).map((r) => `• ${answerName(r)}`)
    const rest = answerRestLine(pending.length, maxLines)
    return [
      `واجب آخر حصة (${formatDateAr(answerStr(session.session_date))})`,
      `الحضور: ${answerNum(d.attended)} — سلّم الواجب: ${answerNum(d.submitted)} — لسه ما سلّم: ${answerNum(d.pending)}`,
      ...(pending.length > 0 ? ['لسه ما سلّمش:', ...lines] : []),
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'sessions_overview') {
    const rows = answerRows(d.sessions)
    const lines = rows
      .slice(0, maxLines)
      .map((r) => `• ${answerStr(r.session_date)} — ${answerStr(r.start_time).slice(0, 5)}`)
    const rest = answerRestLine(rows.length, maxLines)
    return [
      `حصص ${formatMonthKeyAr(answerStr(d.month))}`,
      `عدد الحصص: ${answerNum(d.count)}`,
      ...lines,
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'daily_brief') {
    const rows = answerRows(d.sessions)
    const collection = answerRecord(d.collection) ?? {}
    const unpaid = answerRecord(d.unpaid) ?? {}
    const lines = rows
      .slice(0, maxLines)
      .map(
        (r) =>
          `• ${answerStr(r.start_time).slice(0, 5)} — ${answerStr(r.group_name)}`,
      )
    const rest = answerRestLine(rows.length, maxLines)
    // تنبيهات مُطلقة وتذكيرات مستحقة (جولة التطوير الثانية): أسطر
    // ختامية في نفس الملخص — غياب القسمين يبقي النص كما كان حرفياً.
    const alertLines = answerRows(d.alerts).map((r) => {
      const names = answerRows(r.triggered)
        .slice(0, 3)
        .map((s) => answerName(s))
        .join('، ')
      return `تنبيه غياب (${timesWordAr(answerNum(r.min_absences))} فأكثر): ${studentsWordAr(answerNum(r.triggered_count))}${names ? ` — ${names}` : ''}`
    })
    const reminderLines = answerRows(d.reminders)
      .slice(0, maxLines)
      .map((r) => `تذكير: ${answerStr(r.note)}`)
    return [
      `ملخص اليوم (${formatDateAr(answerStr(d.date))})`,
      rows.length > 0 ? `حصص النهاردة: ${answerNum(d.sessions_count)}` : 'مفيش حصص النهاردة.',
      ...lines,
      ...(rest ? [rest] : []),
      `تحصيل النهاردة: ${answerMoney(answerNum(collection.total))} من ${paymentsWordAr(answerNum(collection.count))}`,
      `إجمالي المتأخرات: ${answerMoney(answerNum(unpaid.total_balance))} على ${studentsWordAr(answerNum(unpaid.count))}`,
      ...alertLines,
      ...reminderLines,
    ].join('\n')
  }
  if (tool === 'entity_search') {
    const students = answerRows(d.students)
    const groups = answerRows(d.groups)
    const sessions = answerRows(d.sessions)
    if (students.length === 0 && groups.length === 0) {
      return `بحث عن «${answerStr(d.query)}»\nمفيش طالب ولا مجموعة بالاسم ده.`
    }
    // سقف الأسطر نفسه كباقي القراءات (جولة التطوير السادسة): نتائج
    // كتير لا تتحول لجدار نص — أول 5 أسطر + سطر البقية.
    const detail: string[] = []
    for (const s of students) detail.push(`• طالب: ${answerName(s)}`)
    for (const g of groups) {
      const sess = sessions.find((x) => answerStr(x.group_id) === answerStr(g.id))
      detail.push(
        `• مجموعة: ${answerStr(g.name)}${sess ? ` — أقرب حصة ${formatDateAr(answerStr(sess.session_date))} ${answerStr(sess.start_time).slice(0, 5)}` : ''}`,
      )
    }
    const rest = answerRestLine(detail.length, maxLines)
    // علم التقريبي (إصلاح ١١ ديسمبر): لو مفيش مطابقة بالحرف، العنوان بيقول
    // «نتائج قريبة» صراحةً — ممنوع تقديم اسم مش مطابق كأنه هو.
    const nearOnly = answerStr(d.match_quality) === 'near'
    return [
      nearOnly
        ? `نتائج قريبة لـ«${answerStr(d.query)}» — مفيش اسم مطابق بالحرف`
        : `نتائج البحث عن «${answerStr(d.query)}»`,
      ...detail.slice(0, maxLines),
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'alert_status') {
    if (d.storage_available === false) {
      return 'التنبيهات المحفوظة لسه مش مفعّلة على الخادم — القواعد هتظهر هنا أول ما تتفعّل.'
    }
    const rules = answerRows(d.rules)
    if (rules.length === 0) {
      return 'التنبيهات المحفوظة\nمفيش قواعد تنبيه محفوظة لسه — جرّب: «لو غاب طالب أكتر من 3 مرات بلّغني».'
    }
    const lines = rules.map((r) => {
      const names = answerRows(r.triggered)
        .slice(0, maxLines)
        .map((s) => `${answerName(s)} (${answerNum(s.absences)})`)
        .join('، ')
      return answerNum(r.triggered_count) > 0
        ? `• غياب أكتر من ${timesWordAr(answerNum(r.min_absences))}: ${studentsWordAr(answerNum(r.triggered_count))} دلوقتي — ${names}`
        : `• غياب أكتر من ${timesWordAr(answerNum(r.min_absences))}: مفيش حد عدّاه دلوقتي`
    })
    return ['التنبيهات المحفوظة', ...lines].join('\n')
  }
  if (tool === 'memory_list') {
    if (d.storage_available === false) {
      return 'ذاكرة المساعد الدائمة لسه مش مفعّلة على الخادم — اللي تفتكره هيظهر هنا أول ما تتفعّل.'
    }
    const items = answerRows(d.items)
    if (items.length === 0) {
      return 'اللي فاكره عنك\nذاكرتي عنك فاضية لسه — جرّب: «افتكر إن حصتي المفضلة يوم السبت» وهتلاقيها هنا من الجلسة الجاية.'
    }
    const lines = items
      .slice(0, maxLines)
      .map((m) => `• ${answerStr(m.mem_key)}: ${answerStr(m.mem_value)}`)
    const rest = answerRestLine(items.length, maxLines)
    return ['اللي فاكره عنك', ...lines, ...(rest ? [rest] : [])].join('\n')
  }
  if (tool === 'group_report') {
    const homework = answerRecord(d.homework) ?? {}
    const hwSession = answerRecord(homework.session)
    const unpaid = answerRecord(d.unpaid) ?? {}
    const rows = answerRows(unpaid.students)
    const lines = rows
      .slice(0, maxLines)
      .map((r) => `• ${answerName(r)}: ${answerMoney(answerNum(r.balance))}`)
    const rest = answerRestLine(rows.length, maxLines)
    return [
      `تقرير ${answerStr(d.group_name)} — ${formatMonthKeyAr(answerStr(d.month))}`,
      `الحصص: ${countWordAr(answerNum(d.sessions_count), 'حصة', 'حصتين', 'حصص', 'حصة')} في الشهر`,
      hwSession
        ? `واجب آخر حصة (${formatDateAr(answerStr(hwSession.session_date))}): الحضور: ${answerNum(homework.attended)} — سلّم الواجب: ${answerNum(homework.submitted)} — لسه ما سلّم: ${answerNum(homework.pending)}`
        : 'الواجب: لسه مفيش حصص للمجموعة دي.',
      rows.length > 0
        ? `متأخرات المجموعة: ${answerMoney(answerNum(unpaid.total_balance))} على ${studentsWordAr(answerNum(unpaid.count))}`
        : 'متأخرات المجموعة: مفيش متأخرات.',
      ...lines,
      ...(rest ? [rest] : []),
    ].join('\n')
  }
  if (tool === 'compare_groups') {
    const groups = answerRows(d.groups)
    if (groups.length !== 2) return null
    const line = (g: Record<string, unknown>): string => {
      const hw = answerRecord(g.homework) ?? {}
      const rate = typeof hw.rate === 'number' ? `${hw.rate}٪` : 'لسه مش محسوب'
      return `• ${answerStr(g.name)}: حصص ${answerNum(g.sessions_count)} — تسليم الواجب ${rate} (${answerNum(hw.submitted)} من ${answerNum(hw.attended)})`
    }
    const [a, b] = groups
    const ra = typeof answerRecord(a.homework)?.rate === 'number'
      ? answerNum(answerRecord(a.homework)?.rate)
      : null
    const rb = typeof answerRecord(b.homework)?.rate === 'number'
      ? answerNum(answerRecord(b.homework)?.rate)
      : null
    const verdict =
      ra !== null && rb !== null && ra !== rb
        ? `الأعلى في تسليم الواجب: ${ra > rb ? answerStr(a.name) : answerStr(b.name)}`
        : null
    return [
      `مقارنة المجموعتين — ${formatMonthKeyAr(answerStr(d.month))}`,
      line(a),
      line(b),
      ...(verdict ? [verdict] : []),
    ].join('\n')
  }
  return null
}

// ----------------------------------------------------------------------------
// اقتراحات المتابعة الذكية (الجيل التالي): بعد كل قراءة تُرفق بالرد
// خيارات «التالي المحتمل» — أزرار صياغات النوايا الأقرب لسياق ما
// ظهر (من سجل النوايا نفسه فلا تنحرف عنه). حقل options إضافي على رد
// القراءة: العميل الحالي يرسمه حبوباً تحت الرد أصلاً، والأقدم
// يتجاهله بأمان.
// ----------------------------------------------------------------------------

const FOLLOW_UP_INTENTS: Record<string, SimilarityIntent[]> = {
  unpaid_students: ['absence_summary', 'collection_summary', 'daily_brief'],
  absence_summary: ['unpaid_students', 'homework_summary'],
  collection_summary: ['unpaid_students', 'daily_brief'],
  homework_summary: ['absence_summary', 'sessions_overview'],
  sessions_overview: ['homework_summary', 'generate_sessions'],
  daily_brief: ['unpaid_students', 'absence_summary', 'collection_summary'],
  group_report: ['compare_groups', 'homework_summary'],
  compare_groups: ['group_report', 'sessions_overview'],
  entity_search: ['sessions_overview', 'group_report'],
  alert_status: ['absence_summary', 'daily_brief'],
}

/**
 * اقتراحات المتابعة: ثابتة من سجل النوايا + واعية بالبيانات (جولة
 * التطوير الثانية) — تذكير متابعة أو قاعدة تنبيه يُقترحان فقط حين
 * توجد نتيجة تستحق المتابعة فعلاً (متأخرون/غائبون/واجب معلّق)،
 * وبحثٌ وجد مجموعة واحدة يقترح تقريرها وواجبها باسمها. الحدّ 5.
 */
export function followUpOptionsFor(tool: string, data?: unknown): AssistantReplyOption[] {
  const out: AssistantReplyOption[] = []
  const d = answerRecord(data)
  if (tool === 'unpaid_students' && d && answerNum(d.count) > 0) {
    out.push({
      id: 'remind_unpaid',
      label: 'ذكّرني أتابعهم',
      message: 'ذكّرني أتابع المتأخرين بكرة',
    })
  }
  if (tool === 'absence_summary' && d && answerRows(d.students).length > 0) {
    out.push({
      id: 'alert_rule',
      label: 'اعمل تنبيه غياب',
      message: 'لو غاب طالب أكتر من 3 مرات بلّغني',
    })
    out.push({
      id: 'remind_absence',
      label: 'ذكّرني أتابع الغياب',
      message: 'ذكّرني أتابع الغياب الأسبوع الجاي',
    })
  }
  if (tool === 'homework_summary' && d && answerNum(d.pending) > 0) {
    out.push({
      id: 'remind_homework',
      label: 'ذكّرني أتابع الواجب',
      message: 'ذكّرني أراجع الواجب بكرة',
    })
  }
  if (tool === 'entity_search' && d) {
    const groups = answerRows(d.groups)
    if (groups.length === 1) {
      const name = answerStr(groups[0].name)
      if (name) {
        out.push({ id: 'entity_group_report', label: `تقرير ${name}`, message: `تقرير ${name}` })
        out.push({ id: 'entity_group_homework', label: `واجب ${name}`, message: `واجب ${name}` })
      }
    }
  }
  if (tool === 'memory_list' && d) {
    // عرض الذاكرة (0131): كل بند معروض زرار نسيانه تحته مباشرة —
    // الضغط يبعت «انسَ {المفتاح}» فيتحول لإجراء تأكيد كأي كتابة.
    const items = answerRows(d.items)
    items.slice(0, 4).forEach((m, i) => {
      const key = answerStr(m.mem_key)
      if (key) {
        out.push({
          id: `memory_forget_${i}`,
          label: `انسَ: ${key}`,
          message: `انسَ ${key}`,
        })
      }
    })
  }
  const intents = FOLLOW_UP_INTENTS[tool] ?? []
  for (const intent of intents) {
    const spec = INTENT_REGISTRY.find((s) => s.intent === intent)
    if (spec) out.push({ id: intent, label: spec.label, message: spec.example })
  }
  // بلا تكرار (جولة التطوير السادسة): خيار واعٍ بالبيانات وخيار نية
  // بنفس المعرّف لا يظهران مرتين — الأول (الأكثر صلة) يكسب مكانه.
  const seen = new Set<string>()
  return out
    .filter((o) => (seen.has(o.id) ? false : (seen.add(o.id), true)))
    .slice(0, 5)
}

// ----------------------------------------------------------------------------
// تشفير مفتاح المزوّد (BYOK) — AES-GCM خادمي فقط. مفتاح التشفير (32 بايت،
// base64) من بيئة الدالة حصراً؛ الدوال هنا نقية وتأخذ البايتات صراحةً
// حتى تُختبر في المحاكاة، وindex.ts هو من يقرأ البيئة.
// ----------------------------------------------------------------------------

function bytesToBase64(bytes: Uint8Array): string {
  let bin = ''
  for (const b of bytes) bin += String.fromCharCode(b)
  return btoa(bin)
}

function base64ToBytes(b64: string): Uint8Array<ArrayBuffer> {
  const bin = atob(b64)
  const out = new Uint8Array(bin.length)
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i)
  return out
}

/** يفكّ مفتاح التشفير من base64 — يرمي إن لم يكن 32 بايت بالضبط */
export function parseEncryptionKey(b64: string): Uint8Array<ArrayBuffer> {
  const bytes = base64ToBytes(b64.trim())
  if (bytes.length !== 32) {
    throw new Error('encryption key must be 32 bytes (base64)')
  }
  return bytes
}

export async function aesGcmEncrypt(
  plaintext: string,
  keyBytes: Uint8Array<ArrayBuffer>,
): Promise<{ ciphertext: string; iv: string }> {
  const key = await globalThis.crypto.subtle.importKey('raw', keyBytes, 'AES-GCM', false, [
    'encrypt',
  ])
  const iv = globalThis.crypto.getRandomValues(new Uint8Array(12))
  const cipher = await globalThis.crypto.subtle.encrypt(
    { name: 'AES-GCM', iv },
    key,
    new TextEncoder().encode(plaintext),
  )
  return { ciphertext: bytesToBase64(new Uint8Array(cipher)), iv: bytesToBase64(iv) }
}

export async function aesGcmDecrypt(
  ciphertextB64: string,
  ivB64: string,
  keyBytes: Uint8Array<ArrayBuffer>,
): Promise<string> {
  const key = await globalThis.crypto.subtle.importKey('raw', keyBytes, 'AES-GCM', false, [
    'decrypt',
  ])
  const plain = await globalThis.crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: base64ToBytes(ivB64) },
    key,
    base64ToBytes(ciphertextB64),
  )
  return new TextDecoder().decode(plain)
}
/** JSON حتمي (مفاتيح مرتبة على كل المستويات) — أساس هاش الحمولة المستقر */
export function canonicalJson(value: unknown): string {
  if (value === null || typeof value !== 'object') return JSON.stringify(value) ?? 'null'
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(',')}]`
  const entries = Object.entries(value as Record<string, unknown>)
    .filter(([, v]) => v !== undefined)
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
  return `{${entries.map(([k, v]) => `${JSON.stringify(k)}:${canonicalJson(v)}`).join(',')}}`
}

export async function hashPayload(payload: Record<string, unknown>): Promise<string> {
  const bytes = new TextEncoder().encode(canonicalJson(payload))
  const digest = await globalThis.crypto.subtle.digest('SHA-256', bytes)
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('')
}

// ----------------------------------------------------------------------------
// المعالج الرئيسي
// ----------------------------------------------------------------------------

// CORS للمتصفح: الاستدعاء من التطبيق يمرّ بـ preflight OPTIONS
// (Authorization + apikey + content-type ترويسات غير بسيطة)، فبلا معالج
// OPTIONS وبلا ترويسات CORS يُحجب النداء قبل وصوله للدالة (405 بلا
// Access-Control-* — ثبت حياً 2026-11-25). النمط الموثّق من Supabase:
// ‏Allow-Origin: * يصلح مع ترويسة Authorization (بلا كوكيز/credentials).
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

function jsonError(status: number, message: string, code?: string): Response {
  return json(status, {
    error: { http_code: status, message, ...(code ? { code } : {}) },
  })
}

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v)
}

function validateAddStudentPayload(
  payload: Record<string, unknown>,
): AddStudentPayload | null {
  const name = typeof payload.name === 'string' ? payload.name.trim() : ''
  const groupId = typeof payload.group_id === 'string' ? payload.group_id.trim() : ''
  if (!name || !groupId) return null
  const out: AddStudentPayload = { name, group_id: groupId }
  for (const key of ['phone', 'guardian_name', 'guardian_phone', 'grade'] as const) {
    const v = payload[key]
    if (typeof v === 'string' && v.trim()) out[key] = v.trim()
  }
  if (payload.allow_duplicate === true) out.allow_duplicate = true
  return out
}

export interface DuplicateStudentMatch {
  id: string
  name: string
  samePhone: boolean
}

/** رقم موبايل موحّد للمقارنة: أرقام فقط، بلا 00/20 مصرية، وبصفر بادئ */
function normalizedPhone(phone: string | null | undefined): string {
  let digits = (phone ?? '').replace(/\D/g, '')
  if (!digits) return ''
  if (digits.startsWith('00')) digits = digits.slice(2)
  if (digits.startsWith('20') && digits.length > 10) digits = digits.slice(2)
  if (!digits.startsWith('0')) digits = `0${digits}`
  return digits
}

/**
 * كشف طالب مكرر قبل الإضافة (طلب المالك 2026-12-11): نفس الموبايل
 * أولاً (أقوى دليل)، وإلا نفس الاسم بعد التطبيع. المطابقة بالاسم وحده
 * مقصودة: سؤال قبل الإضافة أرحم من صفّين لنفس الطالب — والموافقة
 * الصريحة («ضيفه برضه») تسمح بالإضافة. بلا موبايل في الطالبين يبقى
 * الاسم هو الدليل الوحيد المتاح.
 */
export function findDuplicateStudent(
  students: StudentRow[],
  name: string,
  phone: string | null,
): DuplicateStudentMatch | null {
  const targetPhone = normalizedPhone(phone)
  if (targetPhone) {
    for (const s of students) {
      if (normalizedPhone(s.phone) === targetPhone) {
        return { id: s.id, name: s.name, samePhone: true }
      }
    }
  }
  const targetName = normalizeArabicText(name)
  if (!targetName) return null
  for (const s of students) {
    if (normalizeArabicText(s.name) === targetName) {
      return { id: s.id, name: s.name, samePhone: false }
    }
  }
  return null
}

const KEY_ACTIONS = new Set(['key_status', 'key_save', 'key_delete'])
const CHAT_ACTIONS = new Set(['message', 'confirm', 'stop', 'cancel'])

export async function handleAssistantChat(
  req: Request,
  env: AssistantEnv,
  deps: AssistantDeps,
  planner: AssistantPlanner,
  log: (msg: string) => void,
): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS_HEADERS })
  if (req.method !== 'POST') return jsonError(405, 'POST only')

  let body: unknown
  try {
    body = await req.json()
  } catch {
    return jsonError(400, 'request body must be JSON')
  }
  if (!isRecord(body)) return jsonError(400, 'request body must be a JSON object')
  const teacherId = typeof body.teacher_id === 'string' ? body.teacher_id : ''
  const action = typeof body.action === 'string' ? body.action : ''
  if (!teacherId) return jsonError(400, 'teacher_id is required')

  // بوابة Kill switch المنصة — لأفعال المحادثة فقط، وقبل أي أثر جانبي
  // (نمط 3A-300: غياب العلم = OFF). أفعال إدارة المفتاح والحالة إعدادات
  // مالك لا تشغيل مساعد، فتبقى متاحة والمساعد مطفأ — كإعدادات واتساب.
  if (CHAT_ACTIONS.has(action) && env.ASSISTANT_ENABLED !== 'true') {
    return jsonError(503, 'assistant is disabled')
  }

  const userId = await deps.getUserId(req)
  if (!userId) return jsonError(401, 'invalid or missing JWT')

  const ctx = await deps.getCallerContext(teacherId, userId)
  if (!ctx) return jsonError(403, 'not a member of this centre')

  if (KEY_ACTIONS.has(action)) {
    return handleKeyAction(action, body, teacherId, ctx, deps)
  }
  if (action === 'status') {
    let row: StoredKeyRow | null = null
    try {
      row = await deps.readProviderKeyRow(teacherId)
    } catch {
      return jsonError(500, 'assistant status check failed')
    }
    // مصدر المفتاح الفعّال: BYOK أولاً، ثم مفتاح المنصة المركزي —
    // نفس ترتيب الحلّ في المخطط (مهمة 22). غياب الدالة الاختيارية =
    // غير مضبوط (محاكاة/عقود قديمة).
    const platform = deps.platformKeyStatus?.() ?? {
      configured: false,
      provider: null,
      model: null,
    }
    const deterministicMode = env.ASSISTANT_PLANNER === 'deterministic'
    // بوابة تجربة ذكاء المنصة: مدرّس مدرج في القائمة + مفتاح منصة
    // مضبوط = مساره الفعلي هو المزوّد (برجوع حتمي عند الفشل)، فحالته
    // تُبلِّغ planner_mode=provider وneeds_key=true — ومفتاحه موجود
    // أصلاً: has_key=true من platform.configured وkey_source=platform.
    // غير المدرج — أو بلا مفتاح منصة — يبقى في الوضع الحتمي حرفياً.
    const aiActive =
      deterministicMode && platform.configured && isAiTeacherAllowed(teacherId, env)
    const effectiveDeterministic = deterministicMode && !aiActive
    return json(200, {
      status: 'ok',
      enabled: env.ASSISTANT_ENABLED === 'true',
      has_key: row !== null || platform.configured,
      provider: row?.provider ?? platform.provider,
      key_source: row !== null ? 'byok' : platform.configured ? 'platform' : null,
      // الوضع الحتمي (3A-924) لا يحتاج مفتاحاً أصلاً: العميل يعرض
      // المحادثة بلا بطاقة «أضف مفتاحك». نشر أقدم بلا الحقل = يحتاج
      // مفتاحاً (الافتراض الآمن في العميل).
      needs_key: !effectiveDeterministic,
      planner_mode: effectiveDeterministic
        ? 'deterministic'
        : env.ASSISTANT_PLANNER === 'test'
          ? 'test'
          : 'provider',
    })
  }
  if (action === 'permissions') {
    // مصفوفة الصلاحيات المعلنة (مهمة 22): معلومة منشورة لا تشغيل —
    // خارج علم القتل كالحالة، فيراها المدرس والمساعد مطفأ.
    return json(200, { status: 'ok', matrix: buildPermissionMatrix() })
  }
  if (action === 'message') {
    return handleMessage(body, teacherId, ctx, deps, planner, log)
  }
  if (action === 'confirm') {
    return handleConfirm(body, teacherId, deps, log)
  }
  if (action === 'stop' || action === 'cancel') {
    const runId = typeof body.run_id === 'string' ? body.run_id : ''
    if (!runId) return jsonError(400, 'run_id is required')
    const res = await deps.cancelRun(runId, action === 'stop' ? 'stopped' : 'cancelled')
    if (!res.ok) return jsonError(409, res.error ?? 'run cannot be cancelled')
    return json(200, { status: action === 'stop' ? 'stopped' : 'cancelled', run_id: runId })
  }
  return jsonError(400, `unknown action: ${action || '(missing)'}`)
}

/**
 * إدارة مفتاح المزوّد (BYOK — 0049): مالك السنتر فقط، والمفتاح الصريح
 * يمر هنا مرة واحدة (يُشفَّر فوراً ولا يُسجَّل ولا يُعاد في أي رد).
 */
async function handleKeyAction(
  action: string,
  body: Record<string, unknown>,
  teacherId: string,
  ctx: CallerContext,
  deps: AssistantDeps,
): Promise<Response> {
  if (ctx.role !== 'owner') {
    return jsonError(403, 'only the centre owner can manage the provider key')
  }
  if (action === 'key_status') {
    const status = await deps.providerKeyStatus(teacherId)
    if (!status) return jsonError(500, 'key status check failed')
    return json(200, {
      status: 'key_status',
      is_set: status.is_set,
      provider: status.provider ?? null,
      model: status.model ?? null,
      updated_at: status.updated_at ?? null,
    })
  }
  if (action === 'key_delete') {
    const ok = await deps.deleteProviderKey(teacherId)
    if (!ok) return jsonError(500, 'key delete failed')
    return json(200, { status: 'key_deleted', is_set: false })
  }
  // key_save
  const provider = typeof body.provider === 'string' ? body.provider : ''
  if (!['openai', 'anthropic', 'gemini', 'openai_compatible'].includes(provider)) {
    return jsonError(400, 'unsupported provider')
  }
  const apiKey = typeof body.api_key === 'string' ? body.api_key.trim() : ''
  if (apiKey.length < 8 || apiKey.length > 4096) {
    return jsonError(400, 'api_key is required (8-4096 chars)')
  }
  const model =
    typeof body.model === 'string' && body.model.trim()
      ? body.model.trim().slice(0, 100)
      : null
  const baseUrl =
    typeof body.base_url === 'string' && body.base_url.trim() ? body.base_url.trim() : null
  if (provider === 'openai_compatible' && (!baseUrl || !baseUrl.startsWith('https://'))) {
    return jsonError(400, 'openai_compatible needs an https base_url')
  }
  let encrypted: { ciphertext: string; iv: string }
  try {
    encrypted = await deps.encryptApiKey(apiKey)
  } catch {
    return jsonError(500, 'key storage is not configured on the platform')
  }
  const saved = await deps.saveProviderKey(
    teacherId,
    provider,
    model,
    baseUrl,
    encrypted.ciphertext,
    encrypted.iv,
  )
  if (!saved) return jsonError(500, 'key save failed')
  return json(200, {
    status: 'key_saved',
    is_set: true,
    provider: saved.provider ?? provider,
    model: saved.model ?? model,
    updated_at: saved.updated_at ?? null,
  })
}

function parseHistory(body: Record<string, unknown>): ChatHistoryTurn[] {
  if (!Array.isArray(body.history)) return []
  const turns: ChatHistoryTurn[] = []
  for (const raw of body.history.slice(-10)) {
    if (!isRecord(raw)) continue
    const role = raw.role === 'assistant' ? 'assistant' : raw.role === 'user' ? 'user' : null
    const text = typeof raw.text === 'string' ? raw.text.slice(0, 2000) : ''
    if (role && text) turns.push({ role, text })
  }
  return turns
}

async function handleMessage(
  body: Record<string, unknown>,
  teacherId: string,
  ctx: CallerContext,
  deps: AssistantDeps,
  planner: AssistantPlanner,
  log: (msg: string) => void,
): Promise<Response> {
  const message = typeof body.message === 'string' ? body.message : ''
  if (!message.trim()) return jsonError(400, 'message is required')

  // حساب غير مفعّل: توقف من أول رسالة برسالة عربية واضحة (عيب QA
  // 2026-12-11) — بدل ما يبني أرقاماً ويقع عند الكتابة.
  if (deps.isTeacherActivated) {
    let activated = true
    try {
      activated = await deps.isTeacherActivated(teacherId)
    } catch {
      activated = true
    }
    if (!activated) {
      return jsonError(403, 'account not activated yet', 'account_not_activated')
    }
  }

  // حد رسائل الذكاء للباقة (مهمة 22 + 0062): قبل أي نداء نموذج —
  // فالرسالة المرفوضة لا تستهلك شيئاً. غياب الدالة أو أي خطأ فيها =
  // بلا حد (يُسمح) — الحد قاعدة أعمال لا حدود أمنية (نمط الخطوة 5).
  if (deps.checkAiLimit) {
    let check: { allowed: boolean; limit: number | null; used: number } | null = null
    try {
      check = await deps.checkAiLimit(teacherId)
    } catch {
      check = null
    }
    if (check && !check.allowed) {
      return jsonError(429, 'ai usage limit reached', 'limit_reached')
    }
  }

  let step: PlannedStep
  try {
    step = await planner.plan({
      message,
      teacherId,
      history: parseHistory(body),
    })
  } catch (e) {
    if (e instanceof PlannerError) return jsonError(e.httpStatus, e.message, e.code)
    throw e
  }

  // إجابة نصية من المخطط (بلا أدوات): تُدقَّق كقراءة ولا تلمس بيانات.
  // الخيارات السريعة (إن وُجدت) حقل إضافي أعلى الرد — العملاء الأقدم
  // يتجاهلونه بأمان ويرون النص وحده (نمط الحقول الإضافية نفسه).
  if (step.type === 'answer') {
    const runId = await deps.beginRead(teacherId, 'assistant_answer', message, {
      text: step.text,
    })
    // MR-D131/D132: فشل قيد التدقيق لا يحبس الإجابة — يُسجَّل صراحةً
    // ويكمل الرد بلا run_id (الصرامة باقية على مسار الاقتراحات وحده).
    if (!runId) {
      log(
        `assistant audit write failed (continuing without run_id): teacher=${teacherId} tool=assistant_answer`,
      )
    }
    return json(200, {
      status: 'answered',
      run_id: runId,
      tool: 'assistant_answer',
      result: { text: step.text },
      ...(step.options && step.options.length > 0 ? { options: step.options } : {}),
    })
  }

  const spec = ASSISTANT_TOOLS[step.tool]
  if (!spec) return jsonError(422, `unknown tool: ${step.tool}`)
  // بوابة الصلاحية قبل أي جلب بيانات — الرفض لا يلمس البيانات أصلاً.
  // الحزمة استثناء شكلي واحد: بوابتها صلاحية كل خطوة فرعية على حدة
  // (لا صلاحية جامعة لها) — فعضو ناقص صلاحية أي خطوة يُرفض كله.
  if (step.tool === 'batch_actions') {
    if (step.type !== 'action') return jsonError(400, 'invalid payload for tool batch_actions')
    const subs = batchStepsOf(step.payload)
    if (!subs) return jsonError(400, 'invalid payload for tool batch_actions')
    for (const sub of subs) {
      const subSpec = ASSISTANT_TOOLS[sub.tool]
      if (!subSpec || subSpec.kind !== 'action') {
        return jsonError(422, `unknown action tool: ${sub.tool}`)
      }
      if (!hasToolPermission(ctx, subSpec)) {
        return jsonError(403, `missing permission: ${subSpec.permission}`)
      }
    }
  } else if (!hasToolPermission(ctx, spec)) {
    return jsonError(403, `missing permission: ${spec.permission}`)
  }

  if (step.type === 'read') {
    if (spec.kind !== 'read') return jsonError(422, `tool ${step.tool} is not a read tool`)
    const result = await runReadTool(step.tool, step.args, teacherId, deps)
    if (!result.ok) return jsonError(400, result.error)
    // حمولة التدقيق هي البيانات الكاملة كما هي؛ نص الإجابة المختصر
    // (بند 6 «هـ») يُبنى منها ويُرفق بالرد فقط، فلا يدخل التدقيق ولا
    // يغيّر عقد النتيجة. واقتراحات المتابعة (الجيل التالي) حقل options
    // إضافي بنفس النمط.
    // MR-D131/D132: فشل القيد يُسجَّل صراحةً ويكمل الرد بـ run_id = null —
    // التدقيق سجل لاحق لا بوابة إجابة (الصرامة باقية على الاقتراحات).
    const runId = await deps.beginRead(teacherId, step.tool, message, result.data)
    if (!runId) {
      log(
        `assistant audit write failed (continuing without run_id): teacher=${teacherId} tool=${step.tool}`,
      )
    }
    const baseAnswerText = buildReadAnswerText(step.tool, result.data)
    // النص الكامل بلا سقف الأسطر الخمسة (عيب QA 2026-12-11): الشات كان
    // يعرض 5 صفوف و«…وN كمان» بلا طريق لرؤية الباقي أو نسخه. النص
    // الكامل حقل إضافي — العملاء الأقدم يتجاهلونه بأمان.
    const fullAnswerText = buildReadAnswerText(step.tool, result.data, {
      maxLines: Number.POSITIVE_INFINITY,
    })
    // سطر إظهار الفهم (استرداد كيان مشوّش) يتصدّر الإجابة — يُبنى
    // من قرار المخطط كالنص المختصر: يُرفق بالرد فقط ولا يدخل التدقيق
    const answerText = step.note
      ? baseAnswerText
        ? `${step.note}\n${baseAnswerText}`
        : step.note
      : baseAnswerText
    const answerFullText = step.note
      ? fullAnswerText
        ? `${step.note}\n${fullAnswerText}`
        : step.note
      : fullAnswerText
    const followUps = followUpOptionsFor(step.tool, result.data)
    return json(200, {
      status: 'answered',
      run_id: runId,
      tool: step.tool,
      result: result.data,
      ...(answerText ? { answer_text: answerText } : {}),
      ...(answerFullText && answerFullText !== answerText
        ? { answer_full_text: answerFullText }
        : {}),
      ...(followUps.length > 0 ? { options: followUps } : {}),
    })
  }

  // إجراء: تحقق شكلي من الحمولة ثم اقتراح فقط — صفر كتابات أعمال هنا
  if (spec.kind !== 'action') return jsonError(422, `tool ${step.tool} is not an action tool`)
  const payload = normalizeActionPayload(step.tool, step.payload)
  if (!payload) return jsonError(400, `invalid payload for tool ${step.tool}`)
  const payloadHash = await hashPayload(payload)
  const receipt = await deps.createProposal(teacherId, step.tool, message, payload, payloadHash)
  if (!receipt) return jsonError(500, 'proposal write failed')
  log(`assistant proposal created: run=${receipt.id} tool=${step.tool}`)
  return json(200, {
    status: 'proposed',
    run_id: receipt.id,
    tool: step.tool,
    payload_hash: receipt.payload_hash,
    expires_at: receipt.expires_at,
    preview: payload,
  })
}

export interface SetHomeworkPayload {
  session_id: string
  student_id: string
  done: boolean
}

function validateSetHomeworkPayload(
  payload: Record<string, unknown>,
): SetHomeworkPayload | null {
  const sessionId = typeof payload.session_id === 'string' ? payload.session_id.trim() : ''
  const studentId = typeof payload.student_id === 'string' ? payload.student_id.trim() : ''
  if (!sessionId || !studentId || typeof payload.done !== 'boolean') return null
  return { session_id: sessionId, student_id: studentId, done: payload.done }
}

export interface GenerateSessionsPayload {
  group_id: string
  month: string
}

function validateGenerateSessionsPayload(
  payload: Record<string, unknown>,
): GenerateSessionsPayload | null {
  const groupId = typeof payload.group_id === 'string' ? payload.group_id.trim() : ''
  const month = typeof payload.month === 'string' ? payload.month.trim() : ''
  if (!groupId || !/^\d{4}-\d{2}$/.test(month)) return null
  return { group_id: groupId, month }
}

export interface CreateAlertRulePayload {
  kind: 'absence'
  min_absences: number
}

function validateCreateAlertRulePayload(
  payload: Record<string, unknown>,
): CreateAlertRulePayload | null {
  const min = typeof payload.min_absences === 'number' ? payload.min_absences : NaN
  if (payload.kind !== 'absence' || !Number.isInteger(min) || min < 1 || min > 50) {
    return null
  }
  return { kind: 'absence', min_absences: min }
}

export interface DeleteAlertRulePayload {
  /** حدّ القواعد المحذوفة — 0 يعني كل قواعد تنبيه الغياب */
  min_absences: number
}

function validateDeleteAlertRulePayload(
  payload: Record<string, unknown>,
): DeleteAlertRulePayload | null {
  const min = typeof payload.min_absences === 'number' ? payload.min_absences : NaN
  if (!Number.isInteger(min) || min < 0 || min > 50) return null
  return { min_absences: min }
}

export interface CreateReminderPayload {
  note: string
  due_date: string
}

function validateCreateReminderPayload(
  payload: Record<string, unknown>,
): CreateReminderPayload | null {
  const note = typeof payload.note === 'string' ? payload.note.trim() : ''
  const due = typeof payload.due_date === 'string' ? payload.due_date.trim() : ''
  if (!note || note.length > 200 || !isIsoDate(due)) return null
  return { note, due_date: due }
}

export interface RememberMemoryPayload {
  mem_key: string
  mem_value: string
}

function validateRememberMemoryPayload(
  payload: Record<string, unknown>,
): RememberMemoryPayload | null {
  const key = typeof payload.mem_key === 'string' ? payload.mem_key.trim() : ''
  const value = typeof payload.mem_value === 'string' ? payload.mem_value.trim() : ''
  if (!key || key.length > 80 || !value || value.length > 500) return null
  return { mem_key: key, mem_value: value }
}

export interface ForgetMemoryPayload {
  /** مفتاح البند المراد نسيانه — null = الذاكرة كلها */
  mem_key: string | null
}

function validateForgetMemoryPayload(
  payload: Record<string, unknown>,
): ForgetMemoryPayload | null {
  if (payload.mem_key === null || payload.mem_key === undefined) {
    return { mem_key: null }
  }
  const key = typeof payload.mem_key === 'string' ? payload.mem_key.trim() : ''
  if (!key || key.length > 80) return null
  return { mem_key: key }
}

function normalizeActionPayload(
  tool: string,
  payload: Record<string, unknown>,
): Record<string, unknown> | null {
  if (tool === 'add_student') {
    const valid = validateAddStudentPayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'set_homework') {
    const valid = validateSetHomeworkPayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'generate_sessions') {
    const valid = validateGenerateSessionsPayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'create_alert_rule') {
    const valid = validateCreateAlertRulePayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'delete_alert_rule') {
    const valid = validateDeleteAlertRulePayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'create_reminder') {
    const valid = validateCreateReminderPayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'memory_remember') {
    const valid = validateRememberMemoryPayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'memory_forget') {
    const valid = validateForgetMemoryPayload(payload)
    return valid ? { ...valid } : null
  }
  if (tool === 'batch_actions') {
    // حزمة متسلسلة: كل خطوة تُطبَّع بمحقّق أداتها نفسه، وحزمة داخل
    // حزمة مرفوضة بنيوياً (batchStepsOf) — فالحمولة المخزّنة للهاش
    // هي الخطوات المُطبَّعة وإعلانات التخطي كما هي فقط.
    const subs = batchStepsOf(payload)
    if (!subs) return null
    const skipped = batchSkippedOf(payload)
    if (skipped === null) return null
    const steps: BatchStep[] = []
    for (const sub of subs) {
      const normalized = normalizeActionPayload(sub.tool, sub.payload)
      if (!normalized) return null
      steps.push({ tool: sub.tool, payload: normalized })
    }
    return { steps, ...(skipped.length > 0 ? { skipped } : {}) }
  }
  return null
}

/**
 * مطابقة اسم كيان لاستعلام بحث موحّد (جولة التطوير الثانية): احتواء
 * متبادل بالنص المُطبَّع، أو تطابق كل رموز الاستعلام برمز من الاسم
 * بالتشابه الغني نفسه المستخدم في تصنيف النوايا (أخطاء إملائية
 * محتملة بلا تخمين فضفاض).
 */
export function entityNameMatches(query: string, name: string): boolean {
  return entityNameMatchTier(query, name) !== 'none'
}

/**
 * درجة مطابقة اسم كيان (إصلاح بحث المساعد — ١١ ديسمبر):
 * - `exact`: **كل** رموز الاستعلام موجودة بالحرف نفسه في الاسم (مقارنة
 *   رمز-برمز بعد التطبيع). «محمد» تطابق «محمد ريم حسن» بالحرف، و«أحمد»
 *   **لا** تطابق «محمد» ولو فرق حرف واحد — الحرف الواحد يخرج من الدقيق.
 * - `near`: كل رمز من الاستعلام يلاقي رمزاً **شبيهاً** في الاسم (نفس
 *   محرك التشابه الغني المستخدم في تصنيف النوايا) — احتياطي فقط، لا يخلط
 *   مع الدقيق في نفس القائمة.
 * - `none`: لا مطابقة.
 * المقارنة على مستوى الكلمة الواحدة، لا على السلسلة كلها: «أحمد» لا
 * تصبح «قريبة» من «محمد سامي» بسبب تشابه بقية السلسلة.
 */
export function entityNameMatchTier(
  query: string,
  name: string,
): 'exact' | 'near' | 'none' {
  const q = normalizeArabicText(query)
  const n = normalizeArabicText(name)
  if (!q || !n) return 'none'
  const qTokens = similarityTokens(q)
  const nTokens = similarityTokens(n)
  if (qTokens.length === 0 || nTokens.length === 0) return 'none'
  if (qTokens.every((qt) => nTokens.some((nt) => nt === qt))) return 'exact'
  // (عيب المالك 2026-12-11 — «محمد» كان بيرجّع أحمد ومحمود وحمدي)
  // التشابه الضبابي على الرموز القصيرة (أقل من ٥ حروف) خطر: فرق حرف
  // واحد بين اسمين حقيقيين («محمد»/«أحمد»/«محمود»/«حمدي») هو نفس حجم
  // خطأ الكتابة، فالمطابقة الضبابية بتحوّل البحث لنتائج غلط. القاعدة:
  // الرمز القصير لازم يطابق بالحرف، والضبابي للرموز ٥ حروف أو أكثر.
  if (
    qTokens.every((qt) =>
      nTokens.some(
        (nt) =>
          nt === qt ||
          (qt.length >= MIN_FUZZY_TOKEN_LENGTH &&
            nt.length >= MIN_FUZZY_TOKEN_LENGTH &&
            richTokenSimilarity(qt, nt) >= RICH_TOKEN_FLOOR),
      ),
    )
  ) {
    return 'near'
  }
  return 'none'
}

/**
 * تقييم قواعد التنبيه على بيانات حية (جولة التطوير الثانية): لكل
 * قاعدة نشطة، الطلاب المتجاوزون حدّها الآن بنفس حساب الغياب — تقييم
 * قراءة لحظي عند الطلب، لا إرسال ولا جدولة.
 */
export function evaluateAlertRules(
  rules: AlertRuleRow[],
  attendance: AttendanceRow[],
  students: StudentRow[],
): {
  id: string
  kind: 'absence'
  min_absences: number
  triggered_count: number
  triggered: { student_id: string; name: string; absences: number }[]
}[] {
  return rules
    .filter((r) => r.active)
    .map((rule) => {
      const absence = computeAbsence(attendance, students, rule.min_absences)
      return {
        id: rule.id,
        kind: rule.kind,
        min_absences: rule.min_absences,
        triggered_count: absence.students.length,
        triggered: absence.students.map((s) => ({
          student_id: s.student_id,
          name: s.name,
          absences: s.absences,
        })),
      }
    })
}

/** تضييق الطلاب على اسم واحد عند وجوده في وسائط القراءة */
function scopeStudentsToName(students: StudentRow[], args: Record<string, unknown>): StudentRow[] {
  const raw = typeof args.student_name === 'string' ? args.student_name.trim() : ''
  if (!raw) return students
  const target = normalizeArabicText(raw).replace(/\s+/g, ' ').trim()
  const filtered = students.filter((s) => {
    const name = normalizeArabicText(s.name).replace(/\s+/g, ' ').trim()
    return name === target || name.includes(target) || target.includes(name)
  })
  return filtered.length > 0 ? filtered : students
}

async function runReadTool(
  tool: string,
  args: Record<string, unknown>,
  teacherId: string,
  deps: AssistantDeps,
): Promise<{ ok: true; data: unknown } | { ok: false; error: string }> {
  if (tool === 'unpaid_students') {
    const [balances, allStudents] = await Promise.all([
      deps.fetchBalances(teacherId),
      deps.fetchStudents(teacherId),
    ])
    // سؤال باسم طالب: النتيجة تخصّه هو — لا قايمة المركز (عيب 2026-12-11)
    const students = scopeStudentsToName(allStudents, args)
    const currentMonth = new Date(deps.now()).toISOString().slice(0, 7) + '-01'
    return { ok: true, data: computeUnpaid(balances, students, currentMonth) }
  }
  if (tool === 'absence_summary') {
    const min = typeof args.min_absences === 'number' ? args.min_absences : 3
    const from = typeof args.from === 'string' && isIsoDate(args.from) ? args.from : null
    const to = typeof args.to === 'string' && isIsoDate(args.to) ? args.to : null
    const range = from && to && from <= to ? { from, to } : null
    const [attendance, allStudents] = await Promise.all([
      deps.fetchAttendance(teacherId),
      deps.fetchStudents(teacherId),
    ])
    const students = scopeStudentsToName(allStudents, args)
    return {
      ok: true,
      data: { ...computeAbsence(attendance, students, min, range ?? undefined), ...(range ? { range } : {}) },
    }
  }
  if (tool === 'collection_summary') {
    const from = typeof args.from === 'string' ? args.from : ''
    const to = typeof args.to === 'string' ? args.to : ''
    if (!isIsoDate(from) || !isIsoDate(to) || from > to) {
      return { ok: false, error: 'collection needs a valid from/to date range' }
    }
    const payments = await deps.fetchPayments(teacherId, from, to)
    return { ok: true, data: { from, to, ...computeCollection(payments) } }
  }
  if (tool === 'homework_summary') {
    const groupId = typeof args.group_id === 'string' ? args.group_id : ''
    if (!groupId) return { ok: false, error: 'homework needs a group_id' }
    // «آخر حصة» = آخر حصة **فاتت** لا آخر حصة في الجدول (عيب QA
    // 2026-12-11): حصة مستقبلية حضورها صفر بطبيعتها، ففتحها كان يعرض
    // 0 من 0. نقرأ دفعة كافية ونختار الأحدث بتاريعها ≤ النهاردة.
    const sessions = await deps.fetchGroupSessions(teacherId, groupId, 10)
    const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo' }).format(
      new Date(deps.now()),
    )
    const latest = sessions.find((s) => s.session_date <= today) ?? null
    const [marks, students] = await Promise.all([
      latest ? deps.fetchHomeworkMarks(teacherId, [latest.id]) : Promise.resolve([]),
      deps.fetchStudents(teacherId),
    ])
    return {
      ok: true,
      data: { group_id: groupId, ...computeHomeworkSummary(latest, marks, students) },
    }
  }
  if (tool === 'sessions_overview') {
    const groupId = typeof args.group_id === 'string' ? args.group_id : ''
    const month = typeof args.month === 'string' ? args.month : ''
    if (!groupId || !/^\d{4}-\d{2}$/.test(month)) {
      return { ok: false, error: 'sessions overview needs group_id and month (YYYY-MM)' }
    }
    const rows = await deps.fetchSessionsInMonth(teacherId, groupId, month)
    return {
      ok: true,
      data: {
        group_id: groupId,
        month,
        count: rows.length,
        sessions: rows.map((s) => ({
          id: s.id,
          session_date: s.session_date,
          start_time: s.start_time,
          kind: s.kind,
          status: s.status,
        })),
      },
    }
  }
  if (tool === 'daily_brief') {
    // ملخص اليوم مركّب من نفس جالبيات الأدوات المفردة: حصص اليوم لكل
    // مجموعات السنتر (يبنيها المخطط في الوسائط من سياقه) + تحصيل
    // اليوم + إجماليات المتأخرات — بلا أي مصدر بيانات جديد.
    const date = typeof args.date === 'string' ? args.date : ''
    const rawGroups = Array.isArray(args.groups) ? args.groups : []
    const groups: { id: string; name: string }[] = []
    for (const g of rawGroups.slice(0, 100)) {
      if (isRecord(g) && typeof g.id === 'string' && typeof g.name === 'string') {
        groups.push({ id: g.id, name: g.name })
      }
    }
    if (!isIsoDate(date) || groups.length === 0) {
      return { ok: false, error: 'daily brief needs a date and the centre groups' }
    }
    const month = date.slice(0, 7)
    const sessions: {
      group_id: string
      group_name: string
      start_time: string
      kind: string
      status: string
    }[] = []
    for (const g of groups) {
      const rows = await deps.fetchSessionsInMonth(teacherId, g.id, month)
      for (const s of rows) {
        if (s.session_date !== date) continue
        sessions.push({
          group_id: g.id,
          group_name: g.name,
          start_time: s.start_time,
          kind: s.kind,
          status: s.status,
        })
      }
    }
    sessions.sort((a, b) => a.start_time.localeCompare(b.start_time))
    const [payments, balances, students] = await Promise.all([
      deps.fetchPayments(teacherId, date, date),
      deps.fetchBalances(teacherId),
      deps.fetchStudents(teacherId),
    ])
    const collection = computeCollection(payments)
    const currentMonth = new Date(deps.now()).toISOString().slice(0, 7) + '-01'
    const unpaid = computeUnpaid(balances, students, currentMonth)
    // أقسام التنبيهات والتذكيرات (جولة التطوير الثانية): تُرفق فقط
    // حين توجد اعتماديات التخزين وتوجد نتائج فعلية — فالملخص بلا
    // تنبيهات مستحقة يبقى كما هو حرفياً. التقييم فوق بيانات القراءة
    // نفسها (الحضور يُجلب مرة إضافية هنا فقط حين توجد قواعد).
    let alerts: ReturnType<typeof evaluateAlertRules> | undefined
    if (deps.listAlertRules) {
      const rules = await deps.listAlertRules(teacherId)
      if (rules.length > 0) {
        const attendance = await deps.fetchAttendance(teacherId)
        const triggered = evaluateAlertRules(rules, attendance, students).filter(
          (r) => r.triggered_count > 0,
        )
        if (triggered.length > 0) alerts = triggered
      }
    }
    let reminders: ReminderRow[] | undefined
    if (deps.listDueReminders) {
      const due = await deps.listDueReminders(teacherId, date)
      if (due.length > 0) reminders = due
    }
    return {
      ok: true,
      data: {
        date,
        sessions_count: sessions.length,
        sessions,
        collection: { total: collection.total, count: collection.count },
        unpaid: {
          count: unpaid.count,
          total_balance: unpaid.total_balance,
          overdue_total: unpaid.overdue_total,
        },
        ...(alerts ? { alerts } : {}),
        ...(reminders ? { reminders } : {}),
      },
    }
  }
  if (tool === 'group_report') {
    // تقرير مركّب لمجموعة: حصص الشهر + واجب آخر حصة + متأخرات
    // المجموعة وحدها (صفوف الأرصدة تحمل group_id فتُصفّى بها) —
    // تركيب فوق compute* القائمة، بلا حسابات جديدة.
    const groupId = typeof args.group_id === 'string' ? args.group_id : ''
    const month = typeof args.month === 'string' ? args.month : ''
    if (!groupId || !/^\d{4}-\d{2}$/.test(month)) {
      return { ok: false, error: 'group report needs group_id and month (YYYY-MM)' }
    }
    const group = await deps.fetchGroup(teacherId, groupId)
    if (!group) return { ok: false, error: 'group not found' }
    const monthRows = await deps.fetchSessionsInMonth(teacherId, groupId, month)
    const latestList = await deps.fetchGroupSessions(teacherId, groupId, 1)
    const latest = latestList[0] ?? null
    const [marks, students, balances] = await Promise.all([
      latest ? deps.fetchHomeworkMarks(teacherId, [latest.id]) : Promise.resolve([]),
      deps.fetchStudents(teacherId),
      deps.fetchBalances(teacherId),
    ])
    const currentMonth = new Date(deps.now()).toISOString().slice(0, 7) + '-01'
    return {
      ok: true,
      data: {
        group_id: groupId,
        group_name: group.name,
        month,
        sessions_count: monthRows.length,
        homework: computeHomeworkSummary(latest, marks, students),
        unpaid: computeUnpaid(
          balances.filter((b) => b.group_id === groupId),
          students,
          currentMonth,
        ),
      },
    }
  }
  if (tool === 'compare_groups') {
    const groupIdA = typeof args.group_id_a === 'string' ? args.group_id_a : ''
    const groupIdB = typeof args.group_id_b === 'string' ? args.group_id_b : ''
    const month = typeof args.month === 'string' ? args.month : ''
    if (!groupIdA || !groupIdB || groupIdA === groupIdB || !/^\d{4}-\d{2}$/.test(month)) {
      return { ok: false, error: 'compare needs two distinct group ids and month (YYYY-MM)' }
    }
    const students = await deps.fetchStudents(teacherId)
    const standing = async (groupId: string) => {
      const group = await deps.fetchGroup(teacherId, groupId)
      if (!group) return null
      const monthRows = await deps.fetchSessionsInMonth(teacherId, groupId, month)
      const latestList = await deps.fetchGroupSessions(teacherId, groupId, 1)
      const latest = latestList[0] ?? null
      const marks = latest
        ? await deps.fetchHomeworkMarks(teacherId, [latest.id])
        : []
      const hw = computeHomeworkSummary(latest, marks, students)
      return {
        group_id: groupId,
        name: group.name,
        sessions_count: monthRows.length,
        homework: {
          session_date: hw.session?.session_date ?? null,
          attended: hw.attended,
          submitted: hw.submitted,
          pending: hw.pending,
          rate: hw.rate,
        },
      }
    }
    const a = await standing(groupIdA)
    const b = await standing(groupIdB)
    if (!a || !b) return { ok: false, error: 'group not found' }
    return { ok: true, data: { month, groups: [a, b] } }
  }
  if (tool === 'entity_search') {
    // بحث موحّد (جولة التطوير الثانية): طلاب ومجموعات بالاسم الضبابي
    // + أقرب حصة لكل مجموعة مطابقة — فوق نفس الجالبيات، بلا مصدر جديد.
    const query = typeof args.query === 'string' ? args.query.trim() : ''
    if (!query) return { ok: false, error: 'entity search needs a query' }
    const rawGroups = Array.isArray(args.groups) ? args.groups : []
    const groups: { id: string; name: string }[] = []
    for (const g of rawGroups.slice(0, 100)) {
      if (isRecord(g) && typeof g.id === 'string' && typeof g.name === 'string') {
        groups.push({ id: g.id, name: g.name })
      }
    }
    const students = await deps.fetchStudents(teacherId)
    // الدقيق الأول، والتقريبي احتياطي بس (إصلاح ١١ ديسمبر): لو فيه أي
    // مطابقة دقيقة، القائمة كلها دقيقة — مفيش خلط تقريبي جواها. ولو مفيش
    // ولا مطابقة دقيقة، بنرجع أقرب النتائج ومعاها علم match_quality='near'
    // عشان الإجابة تقول «نتائج قريبة» صراحةً بدل ما تقدّمها كأنها مطابقة.
    const scoreEntities = <T extends { name: string }>(rows: T[]) => {
      const exact: T[] = []
      const near: T[] = []
      for (const row of rows) {
        const tier = entityNameMatchTier(query, row.name)
        if (tier === 'exact') exact.push(row)
        else if (tier === 'near') near.push(row)
      }
      return exact.length > 0
        ? { rows: exact, quality: 'exact' as const }
        : { rows: near, quality: 'near' as const }
    }
    const studentHits = scoreEntities(students)
    const groupHits = scoreEntities(groups)
    const matchQuality =
      studentHits.quality === 'exact' || groupHits.quality === 'exact'
        ? 'exact'
        : 'near'
    const matchedStudents = studentHits.rows
      .slice(0, 5)
      .map((s) => ({ id: s.id, name: s.name }))
    const matchedGroups = groupHits.rows
      .slice(0, 5)
    const nowIso = new Date(deps.now()).toISOString()
    const month = nowIso.slice(0, 7)
    const today = nowIso.slice(0, 10)
    const sessions: {
      group_id: string
      group_name: string
      session_date: string
      start_time: string
    }[] = []
    for (const g of matchedGroups) {
      const rows = await deps.fetchSessionsInMonth(teacherId, g.id, month)
      const next =
        rows.find((s) => s.session_date >= today) ?? rows[rows.length - 1] ?? null
      if (next) {
        sessions.push({
          group_id: g.id,
          group_name: g.name,
          session_date: next.session_date,
          start_time: next.start_time,
        })
      }
    }
    return {
      ok: true,
      data: {
        query,
        students: matchedStudents,
        groups: matchedGroups,
        sessions,
        match_quality: matchQuality,
        // علم صريح للواجهة/الإجابة: النتائج دي قريبة مش مطابقة
        note: matchQuality === 'near' ? 'نتائج قريبة' : null,
      },
    }
  }
  if (tool === 'alert_status') {
    // حالة التنبيهات: القواعد المحفوظة + تقييمها الحي الآن. غياب
    // اعتماد التخزين (نشر أقدم) = قائمة فارغة بعلم storage_available
    // حتى يصرّح نص الإجابة بذلك بدل ادعاء «مفيش قواعد» كذباً.
    const rules = deps.listAlertRules
      ? await deps.listAlertRules(teacherId)
      : []
    const [attendance, students] = await Promise.all([
      deps.fetchAttendance(teacherId),
      deps.fetchStudents(teacherId),
    ])
    return {
      ok: true,
      data: {
        storage_available: Boolean(deps.listAlertRules),
        rules: evaluateAlertRules(rules, attendance, students),
      },
    }
  }
  if (tool === 'memory_list') {
    // ذاكرة المدرّس الدائمة (0131): البنود كما هي من المخزن (الأحدث
    // أولاً، حدّ 20) — وغياب اعتماد التخزين بعلم صريح كنظيره فوق.
    const items = deps.listTeacherMemory
      ? await deps.listTeacherMemory(teacherId)
      : []
    return {
      ok: true,
      data: {
        storage_available: Boolean(deps.listTeacherMemory),
        items,
      },
    }
  }
  return { ok: false, error: `unknown read tool: ${tool}` }
}

async function handleConfirm(
  body: Record<string, unknown>,
  teacherId: string,
  deps: AssistantDeps,
  log: (msg: string) => void,
): Promise<Response> {
  const runId = typeof body.run_id === 'string' ? body.run_id : ''
  const payloadHash = typeof body.payload_hash === 'string' ? body.payload_hash : ''
  if (!runId || !payloadHash) return jsonError(400, 'run_id and payload_hash are required')

  const confirmed = await deps.confirmProposal(runId, payloadHash)
  if (!confirmed.ok) return jsonError(409, confirmed.error)
  if (confirmed.teacher_id !== teacherId) {
    return jsonError(400, 'teacher_id does not match the proposal')
  }
  const spec = ASSISTANT_TOOLS[confirmed.tool]
  if (!spec || spec.kind !== 'action') {
    await deps.completeRun(runId, false, null, `unknown action tool: ${confirmed.tool}`)
    return jsonError(422, `unknown action tool: ${confirmed.tool}`)
  }

  // الحزمة لها مسارها الجزئي (جولة التطوير الثانية): كل خطوة تُعاد
  // تصديقها وحدها — خطوة مات كيانها بين الاقتراح والتأكيد تُتخطّى
  // مُعلنةً في النتيجة ويُنفَّذ الباقي؛ وإن ماتت كلها يُقفل القيد
  // فاشلاً بالأسباب نفسها (لا إسقاط صامت للكل ولا نجاح جزئي صامت).
  if (confirmed.tool === 'batch_actions') {
    let outcome: BatchExecution
    try {
      outcome = await executeBatchPartial(confirmed.payload, teacherId, deps)
    } catch (e) {
      const message = e instanceof Error ? e.message : 'execution failed'
      await deps.completeRun(runId, false, null, message)
      return jsonError(500, message)
    }
    if (!outcome.ok) {
      await deps.completeRun(runId, false, null, outcome.error)
      return jsonError(422, outcome.error)
    }
    await deps.completeRun(runId, true, outcome.result, null)
    log(`assistant run executed: run=${runId} tool=${confirmed.tool}`)
    return json(200, { status: 'executed', run_id: runId, result: outcome.result })
  }

  // إعادة التحقق من الحمولة المخزّنة ضد البيانات الحالية قبل أي كتابة
  const reverifyError = await reverifyPayload(confirmed.tool, confirmed.payload, teacherId, deps)
  if (reverifyError) {
    await deps.completeRun(runId, false, null, reverifyError)
    return jsonError(422, reverifyError)
  }

  try {
    const outcome = await executeAction(confirmed.tool, confirmed.payload, teacherId, deps)
    await deps.completeRun(runId, true, outcome, null)
    log(`assistant run executed: run=${runId} tool=${confirmed.tool}`)
    // حفظ بند ذاكرة (0131): الرد يحمل زر «انسَ ده» — تراجع فوري
    // بضغطة يبعت أمر النسيان نفسه في نفس المحادثة (حقل إضافي
    // يتجاهله العملاء الأقدم بأمان كنظائره).
    const memoryUndo =
      confirmed.tool === 'memory_remember' &&
      isRecord(outcome) &&
      typeof outcome.mem_key === 'string'
        ? {
            options: [
              {
                id: 'memory_forget_last',
                label: 'انسَ ده',
                message: `انسَ ${outcome.mem_key}`,
              },
            ],
          }
        : {}
    return json(200, { status: 'executed', run_id: runId, result: outcome, ...memoryUndo })
  } catch (e) {
    // مصير واضح للخطأ: يُسجَّل في قيد التشغيل ويُعاد للمستدعي — لا ابتلاع
    const message = e instanceof Error ? e.message : 'execution failed'
    await deps.completeRun(runId, false, null, message)
    return jsonError(500, message)
  }
}

async function reverifyPayload(
  tool: string,
  payload: Record<string, unknown>,
  teacherId: string,
  deps: AssistantDeps,
): Promise<string | null> {
  if (tool === 'add_student') {
    const valid = validateAddStudentPayload(payload)
    if (!valid) return 'stored payload no longer validates'
    const group = await deps.fetchGroup(teacherId, valid.group_id)
    if (!group) return 'group no longer exists'
    return null
  }
  if (tool === 'set_homework') {
    const valid = validateSetHomeworkPayload(payload)
    if (!valid) return 'stored payload no longer validates'
    const session = await deps.fetchSession(teacherId, valid.session_id)
    if (!session) return 'session no longer exists'
    const student = await deps.fetchStudentById(teacherId, valid.student_id)
    if (!student) return 'student no longer exists'
    return null
  }
  if (tool === 'generate_sessions') {
    const valid = validateGenerateSessionsPayload(payload)
    if (!valid) return 'stored payload no longer validates'
    const group = await deps.fetchGroup(teacherId, valid.group_id)
    if (!group) return 'group no longer exists'
    return null
  }
  if (tool === 'create_alert_rule') {
    // القاعدة تُحفظ في مخزنها الخاص — لا كيان أعمال تُعاد تصديقه،
    // فإعادة التحقق شكلية (المخزن نفسه يُفحص عند التنفيذ).
    return validateCreateAlertRulePayload(payload)
      ? null
      : 'stored payload no longer validates'
  }
  if (tool === 'delete_alert_rule') {
    return validateDeleteAlertRulePayload(payload)
      ? null
      : 'stored payload no longer validates'
  }
  if (tool === 'create_reminder') {
    return validateCreateReminderPayload(payload)
      ? null
      : 'stored payload no longer validates'
  }
  if (tool === 'memory_remember') {
    // البند يُحفظ في مخزن الذاكرة نفسه — لا كيان أعمال تُعاد تصديقه،
    // فإعادة التحقق شكلية كبنود التنبيه (المخزن يُفحص عند التنفيذ).
    return validateRememberMemoryPayload(payload)
      ? null
      : 'stored payload no longer validates'
  }
  if (tool === 'memory_forget') {
    return validateForgetMemoryPayload(payload)
      ? null
      : 'stored payload no longer validates'
  }
  // batch_actions لا تمر هنا: تأكيدها له مسار executeBatchPartial
  // الجزئي في handleConfirm (كل خطوة تُعاد تصديقها بهذه الدالة نفسها).
  return `no re-verifier for tool: ${tool}`
}

/** سبب تخطٍّ عربي معلن لخطوة حزمة مات كيانها قبل التأكيد */
function batchSkipReasonFor(tool: string, reverifyError: string): string {
  if (reverifyError.includes('group no longer exists')) return 'المجموعة ما بقتش موجودة'
  if (reverifyError.includes('session no longer exists')) return 'الحصة ما بقتش موجودة'
  if (reverifyError.includes('student no longer exists')) return 'الطالب ما بقاش موجود'
  if (reverifyError.includes('no longer validates')) return 'بيانات الخطوة ما بقتش سليمة'
  return `الكيان المطلوب مش متاح دلوقتي (${tool})`
}

export type BatchExecution =
  | {
      ok: true
      result: {
        steps: { tool: string; result: unknown }[]
        skipped: BatchSkip[]
        partial: boolean
      }
    }
  | { ok: false; error: string }

/**
 * تنفيذ حزمة جزئي آمن (جولة التطوير الثانية — سدّ فجوة #315): كل
 * خطوة تُعاد تصديقها بمحقّق أداتها قبل أي كتابة؛ خطوة فشل تصديقها
 * تُتخطّى بسبب عربي معلن (يُضاف لإعلانات التخطيط إن وُجدت) ويُنفَّذ
 * الباقي بالترتيب. فشل خطوة أثناء التنفيذ نفسه يوقف الباقي ويرمي
 * بخطأ يسمّي المكتمل والمُتخطّى معاً — والقيد يُقفل failed في
 * handleConfirm (لا نجاح جزئي صامت في أي مسار).
 */
async function executeBatchPartial(
  payload: Record<string, unknown>,
  teacherId: string,
  deps: AssistantDeps,
): Promise<BatchExecution> {
  const subs = batchStepsOf(payload)
  if (!subs) return { ok: false, error: 'stored payload no longer validates' }
  const skipped: BatchSkip[] = [...(batchSkippedOf(payload) ?? [])]
  const executable: BatchStep[] = []
  for (const sub of subs) {
    const err = await reverifyPayload(sub.tool, sub.payload, teacherId, deps)
    if (err) {
      skipped.push({ tool: sub.tool, reason: batchSkipReasonFor(sub.tool, err) })
    } else {
      executable.push(sub)
    }
  }
  if (executable.length === 0) {
    const declared = skipped.map((s) => `${s.tool}: ${s.reason}`).join('؛ ')
    return { ok: false, error: `batch has no executable steps left — ${declared}` }
  }
  const outcomes: { tool: string; result: unknown }[] = []
  for (const sub of executable) {
    try {
      outcomes.push({
        tool: sub.tool,
        result: await executeAction(sub.tool, sub.payload, teacherId, deps),
      })
    } catch (e) {
      const message = e instanceof Error ? e.message : 'execution failed'
      const skippedNote =
        skipped.length > 0
          ? `; skipped declared: ${skipped.map((s) => s.tool).join(', ')}`
          : ''
      throw new Error(
        `batch step ${sub.tool} failed after ${outcomes.length} completed step(s): ${message}${skippedNote}`,
      )
    }
  }
  return {
    ok: true,
    result: { steps: outcomes, skipped, partial: skipped.length > 0 },
  }
}

async function executeAction(
  tool: string,
  payload: Record<string, unknown>,
  teacherId: string,
  deps: AssistantDeps,
): Promise<unknown> {
  if (tool === 'add_student') {
    const valid = validateAddStudentPayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    // حارس التكرار الأخير (طلب المالك 2026-12-11): لا إضافة تطابق
    // طالباً موجوداً بلا موافقة صريحة — يشمل أي مخطط (حتمي أو مزوّد)
    // وأي خطوة داخل حزمة. الإضافة المكررة كانت تحدث صامتة.
    if (!valid.allow_duplicate) {
      const dup = findDuplicateStudent(
        await deps.fetchStudents(teacherId),
        valid.name,
        valid.phone ?? null,
      )
      if (dup) {
        throw new Error(
          `فيه طالب بالفعل ${dup.samePhone ? 'بنفس الموبايل' : 'بنفس الاسم'} (${dup.name}) — الإضافة اتوقفت. لو متأكد قول «ضيفه برضه».`,
        )
      }
    }
    return deps.insertStudent(teacherId, valid)
  }
  if (tool === 'set_homework') {
    const valid = validateSetHomeworkPayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    await deps.setHomeworkMark(teacherId, valid.session_id, valid.student_id, valid.done)
    return {
      session_id: valid.session_id,
      student_id: valid.student_id,
      homework_done: valid.done,
    }
  }
  if (tool === 'generate_sessions') {
    const valid = validateGenerateSessionsPayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    const created = await deps.generateGroupSessions(
      teacherId,
      valid.group_id,
      `${valid.month}-01`,
    )
    return { group_id: valid.group_id, month: valid.month, created }
  }
  if (tool === 'create_alert_rule') {
    const valid = validateCreateAlertRulePayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    if (!deps.insertAlertRule) {
      throw new Error('alert rule storage is not available yet')
    }
    const row = await deps.insertAlertRule(teacherId, valid.min_absences)
    if (!row) throw new Error('alert rule could not be saved')
    return { rule_id: row.id, kind: valid.kind, min_absences: valid.min_absences }
  }
  if (tool === 'delete_alert_rule') {
    const valid = validateDeleteAlertRulePayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    if (!deps.deleteAlertRules) {
      throw new Error('alert rule storage is not available yet')
    }
    const deleted = await deps.deleteAlertRules(teacherId, valid.min_absences)
    return { deleted, min_absences: valid.min_absences }
  }
  if (tool === 'create_reminder') {
    const valid = validateCreateReminderPayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    if (!deps.insertReminder) {
      throw new Error('reminder storage is not available yet')
    }
    const row = await deps.insertReminder(teacherId, valid.note, valid.due_date)
    if (!row) throw new Error('reminder could not be saved')
    return { reminder_id: row.id, note: valid.note, due_date: valid.due_date }
  }
  if (tool === 'memory_remember') {
    const valid = validateRememberMemoryPayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    if (!deps.upsertTeacherMemory) {
      throw new Error('teacher memory storage is not available yet')
    }
    const row = await deps.upsertTeacherMemory(
      teacherId,
      valid.mem_key,
      valid.mem_value,
      'explicit',
    )
    if (!row) throw new Error('teacher memory could not be saved')
    return { memory_id: row.id, mem_key: valid.mem_key, mem_value: valid.mem_value }
  }
  if (tool === 'memory_forget') {
    const valid = validateForgetMemoryPayload(payload)
    if (!valid) throw new Error('stored payload no longer validates')
    if (!deps.deleteTeacherMemory) {
      throw new Error('teacher memory storage is not available yet')
    }
    const deleted = await deps.deleteTeacherMemory(teacherId, valid.mem_key)
    return { deleted, mem_key: valid.mem_key }
  }
  // batch_actions لا تُنفَّذ من هنا: مسارها executeBatchPartial.
  throw new Error(`no executor for tool: ${tool}`)
}
