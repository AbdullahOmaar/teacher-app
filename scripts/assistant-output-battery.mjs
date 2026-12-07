// ============================================================================
// بطارية مخرجات المساعد — جولة التطوير السادسة (جودة العربي + تنظيم
// الاقتراحات + ردود أذكى ومنظّمة)
// ----------------------------------------------------------------------------
// تثبيت حتمي لثلاثة عقود لا تختبرها بطاريات التوجيه:
//  (١) لغة الردود: صياغات مصحّحة حرفياً لأهم النيّات + قواعد العدد
//      العربي (مثنى/جمع قلة) + أرقام غربية موحّدة + شهور وتواريخ
//      مقروءة بدل مفاتيح خام (2026-11).
//  (٢) ترتيب الاقتراحات: تسلسل شبكة القدرات بترتيب الأولوية، وترتيب
//      خيارات التعادل (درجة ثم أولوية، وبحدّ أقصى)، وترتيب اقتراحات
//      المتابعة الواعية بالبيانات أولاً وبلا تكرار.
//  (٣) شكل الردود: الإجمالي قبل التفاصيل، أكبر وسيلة تحصيل أولاً،
//      حكم المقارنة آخر سطر، وسقف الأسطر في البحث.
//
// التشغيل: node scripts/assistant-output-battery.mjs
// ============================================================================
import {
  DeterministicPlanner,
  buildReadAnswerText,
  countWordAr,
  deterministicCapabilitiesText,
  deterministicCapabilityOptions,
  deterministicFallbackText,
  followUpOptionsFor,
  formatDateAr,
  formatMonthKeyAr,
} from '../supabase/functions/assistant-chat/core.ts'

const TEACHER = '33333333-3333-4333-8333-333333333333'
const GROUP = '44444444-4444-4444-8444-444444444444'
const NOW = Date.parse('2026-11-25T10:00:00Z')

let pass = 0
const misses = []
function check(name, ok, detail = '') {
  if (ok) pass++
  else misses.push(`  ✗ ${name}${detail ? ` — ${detail}` : ''}`)
}
function eq(name, actual, expected) {
  check(name, actual === expected, `توقّع ${JSON.stringify(expected)}، فعلي ${JSON.stringify(actual)}`)
}

// ---------------------------------------------------------------------------
// (١) قواعد العدد والتنسيق
// ---------------------------------------------------------------------------
eq('عدد: 1 طالب', countWordAr(1, 'طالب', 'طالبين', 'طلاب', 'طالب'), '1 طالب')
eq('عدد: 2 طالبين (مثنى)', countWordAr(2, 'طالب', 'طالبين', 'طلاب', 'طالب'), '2 طالبين')
eq('عدد: 3 طلاب', countWordAr(3, 'طالب', 'طالبين', 'طلاب', 'طالب'), '3 طلاب')
eq('عدد: 7 طلاب', countWordAr(7, 'طالب', 'طالبين', 'طلاب', 'طالب'), '7 طلاب')
eq('عدد: 10 طلاب', countWordAr(10, 'طالب', 'طالبين', 'طلاب', 'طالب'), '10 طلاب')
eq('عدد: 11 طالب', countWordAr(11, 'طالب', 'طالبين', 'طلاب', 'طالب'), '11 طالب')
eq('عدد: 25 طالب', countWordAr(25, 'طالب', 'طالبين', 'طلاب', 'طالب'), '25 طالب')
eq('عدد: 0 طالب', countWordAr(0, 'طالب', 'طالبين', 'طلاب', 'طالب'), '0 طالب')
eq('عدد: مرتين', countWordAr(2, 'مرة', 'مرتين', 'مرات', 'مرة'), '2 مرتين')
eq('عدد: 4 مرات', countWordAr(4, 'مرة', 'مرتين', 'مرات', 'مرة'), '4 مرات')
eq('عدد: 12 مرة', countWordAr(12, 'مرة', 'مرتين', 'مرات', 'مرة'), '12 مرة')
eq('عدد: دفعتين', countWordAr(2, 'دفعة', 'دفعتين', 'دفعات', 'دفعة'), '2 دفعتين')
eq('عدد: 5 دفعات', countWordAr(5, 'دفعة', 'دفعتين', 'دفعات', 'دفعة'), '5 دفعات')
eq('شهر مقروء', formatMonthKeyAr('2026-11'), 'نوفمبر 2026')
eq('شهر غير متوقع كما هو', formatMonthKeyAr('الشهر ده'), 'الشهر ده')
eq('تاريخ مقروء', formatDateAr('2026-11-25'), '25 نوفمبر 2026')
eq('تاريخ غير متوقع كما هو', formatDateAr('بكرة'), 'بكرة')

// ---------------------------------------------------------------------------
// (١) صياغات مصحّحة مثبّتة — نصوص ثابتة
// ---------------------------------------------------------------------------
eq(
  'نص القدرات المصحّح (طلبك لا طلبه)',
  deterministicCapabilitiesText(),
  'اختار إجراء من الأزرار دي أو اكتب طلبك زي أمثلتها — القراءات بتظهر فورًا، وأي تعديل بيظهر لك بطاقة تأكيد قبل التنفيذ.',
)
eq(
  'نص السقوط المصمّم',
  deterministicFallbackText(),
  'اختار إجراء من الأزرار دي، أو اكتب طلبك بصياغة زي أمثلتها:',
)

// ---------------------------------------------------------------------------
// (١+٣) المتأخرات: إجمالي أولاً + عدد سليم
// ---------------------------------------------------------------------------
{
  const seven = buildReadAnswerText('unpaid_students', {
    count: 7,
    total_balance: 700,
    students: Array.from({ length: 7 }, (_, i) => ({
      student_id: `x${i + 1}`, name: `طالب ${i + 1}`, balance: 100, overdue_balance: 0,
    })),
  })
  const lines = seven.split('\n')
  eq('متأخرات: سطر الإجمالي بعد العنوان مباشرة', lines[1], 'الإجمالي: 700 ج — على 7 طلاب')
  check('متأخرات: الإجمالي قبل أي سطر تفصيلي', lines.findIndex((l) => l.startsWith('الإجمالي')) < lines.findIndex((l) => l.startsWith('•')))
  const two = buildReadAnswerText('unpaid_students', {
    count: 2,
    total_balance: 200,
    students: [
      { student_id: 'a', name: 'أ', balance: 100, overdue_balance: 0 },
      { student_id: 'b', name: 'ب', balance: 100, overdue_balance: 0 },
    ],
  })
  check('متأخرات: مثنى «طالبين»', two.includes('على 2 طالبين'), String(two))
}

// ---------------------------------------------------------------------------
// (١+٣) الغياب: «مرتين/مرات/مرة» حسب العدد
// ---------------------------------------------------------------------------
{
  const txt = buildReadAnswerText('absence_summary', {
    total_absences: 19,
    students: [
      { student_id: 'a', name: 'أ', absences: 12 },
      { student_id: 'b', name: 'ب', absences: 5 },
      { student_id: 'c', name: 'ج', absences: 2 },
    ],
  })
  check('غياب: 12 مرة', txt.includes('• أ: غاب 12 مرة'), txt)
  check('غياب: 5 مرات', txt.includes('• ب: غاب 5 مرات'), txt)
  check('غياب: 2 مرتين', txt.includes('• ج: غاب 2 مرتين'), txt)
  check('غياب: إجمالي 19 مرة', txt.includes('إجمالي الغياب: 19 مرة'), txt)
}

// ---------------------------------------------------------------------------
// (١+٣) التحصيل: أكبر وسيلة أولاً + «أخرى» مدمجة أخيراً + مثنى الدفعات
// ---------------------------------------------------------------------------
{
  const txt = buildReadAnswerText('collection_summary', {
    total: 500, count: 2,
    by_method: { wallet: 50, cheque: 40, cash: 300, instapay: 100, voucher: 10 },
  })
  const lines = txt.split('\n')
  eq('تحصيل: الإجمالي بمثنى «دفعتين»', lines[1], 'الإجمالي: 500 ج من 2 دفعتين')
  eq('تحصيل: الأكبر أولاً (كاش)', lines[2], '• كاش: 300 ج')
  eq('تحصيل: ثم إنستاباي', lines[3], '• إنستاباي: 100 ج')
  eq('تحصيل: ثم محفظة', lines[4], '• محفظة: 50 ج')
  eq('تحصيل: المجهول مدمج في «أخرى» أخيراً', lines[5], '• أخرى: 50 ج')
  check('تحصيل: لا سطر «أخرى» مكرر', lines.filter((l) => l.includes('أخرى')).length === 1, txt)
}

// ---------------------------------------------------------------------------
// (١+٣) الواجب والحصص: عناوين مقروءة وعدّ مُسمّى
// ---------------------------------------------------------------------------
{
  const hw = buildReadAnswerText('homework_summary', {
    session: { session_date: '2026-11-24' },
    attended: 10, submitted: 7, pending: 3,
    pending_students: [{ student_id: 'a', name: 'أ' }],
  })
  const hwLines = hw.split('\n')
  eq('واجب: عنوان بتاريخ مقروء', hwLines[0], 'واجب آخر حصة (24 نوفمبر 2026)')
  eq('واجب: عدّ مُسمّى', hwLines[1], 'الحضور: 10 — سلّم الواجب: 7 — لسه ما سلّم: 3')

  const sess = buildReadAnswerText('sessions_overview', {
    month: '2026-11', count: 1,
    sessions: [{ session_date: '2026-11-01', start_time: '17:00:00' }],
  })
  eq('حصص: عنوان بشهر مقروء لا مفتاح خام', sess.split('\n')[0], 'حصص نوفمبر 2026')
}

// ---------------------------------------------------------------------------
// (١+٣) ملخص اليوم وتقرير المجموعة والمقارنة والتنبيهات والبحث
// ---------------------------------------------------------------------------
{
  const brief = buildReadAnswerText('daily_brief', {
    date: '2026-11-25', sessions_count: 1,
    sessions: [{ start_time: '16:00:00', group_name: 'مجموعة السبت' }],
    collection: { total: 300, count: 2 },
    unpaid: { total_balance: 200, count: 2 },
    alerts: [{ triggered_count: 5, min_absences: 2, triggered: [{ name: 'أ', student_id: 'a' }] }],
    reminders: [],
  })
  const bLines = brief.split('\n')
  eq('ملخص اليوم: تاريخ مقروء', bLines[0], 'ملخص اليوم (25 نوفمبر 2026)')
  check('ملخص اليوم: تحصيل بمثنى', brief.includes('من 2 دفعتين'), brief)
  check('ملخص اليوم: متأخرات بمثنى', brief.includes('على 2 طالبين'), brief)
  check('ملخص اليوم: تنبيه بصياغة سليمة', brief.includes('تنبيه غياب (2 مرتين فأكثر): 5 طلاب'), brief)
  check(
    'ملخص اليوم: الإجماليات بعد أسطر الحصص',
    brief.indexOf('تحصيل النهاردة') > brief.indexOf('• 16:00'),
    brief,
  )

  const report = buildReadAnswerText('group_report', {
    group_name: 'مجموعة السبت', month: '2026-11', sessions_count: 2,
    homework: { session: { session_date: '2026-11-24' }, attended: 2, submitted: 1, pending: 1 },
    unpaid: { total_balance: 100, count: 1, students: [{ student_id: 'a', name: 'أ', balance: 100 }] },
  })
  check('تقرير مجموعة: شهر مقروء', report.startsWith('تقرير مجموعة السبت — نوفمبر 2026'), report)
  check('تقرير مجموعة: «2 حصتين»', report.includes('الحصص: 2 حصتين في الشهر'), report)
  check('تقرير مجموعة: واجب بتاريخ مقروء وعدّ مُسمّى',
    report.includes('واجب آخر حصة (24 نوفمبر 2026): الحضور: 2 — سلّم الواجب: 1 — لسه ما سلّم: 1'), report)

  const cmp = buildReadAnswerText('compare_groups', {
    month: '2026-11',
    groups: [
      { name: 'مجموعة السبت', sessions_count: 3, homework: { rate: 50, submitted: 1, attended: 2 } },
      { name: 'مجموعة الاثنين', sessions_count: 1, homework: { rate: 100, submitted: 2, attended: 2 } },
    ],
  })
  const cmpLines = cmp.split('\n')
  eq('مقارنة: شهر مقروء', cmpLines[0], 'مقارنة المجموعتين — نوفمبر 2026')
  eq('مقارنة: الحكم آخر سطر', cmpLines[cmpLines.length - 1], 'الأعلى في تسليم الواجب: مجموعة الاثنين')

  const alerts = buildReadAnswerText('alert_status', {
    storage_available: true,
    rules: [{ min_absences: 2, triggered_count: 3, triggered: [{ name: 'أ', student_id: 'a', absences: 4 }] }],
  })
  check('تنبيهات: «أكتر من 2 مرتين» و«3 طلاب»',
    alerts.includes('• غياب أكتر من 2 مرتين: 3 طلاب دلوقتي — أ (4)'), alerts)

  const search = buildReadAnswerText('entity_search', {
    query: 'كريم',
    students: Array.from({ length: 8 }, (_, i) => ({ student_id: `s${i}`, name: `طالب ${i + 1}` })),
    groups: [], sessions: [],
  })
  const sLines = search.split('\n')
  check('بحث: سقف 5 أسطر + سطر بقية', sLines.length === 7 && sLines[6] === '…و3 كمان', search)
}

// ---------------------------------------------------------------------------
// (٢) ترتيب الاقتراحات — شبكة القدرات
// ---------------------------------------------------------------------------
{
  const grid = deterministicCapabilityOptions()
  eq(
    'شبكة القدرات: التسلسل الكامل بترتيب الأولوية',
    JSON.stringify(grid.map((o) => o.id)),
    JSON.stringify([
      'daily_brief', 'unpaid_students', 'absence_summary', 'collection_summary',
      'homework_summary', 'sessions_overview', 'group_report', 'compare_groups',
      'entity_search', 'alert_status', 'add_student', 'generate_sessions',
      'set_homework', 'create_alert_rule', 'create_reminder',
      // (تحديث توقّع 2026-12-07) خيارا ذاكرة المساعد (0131) بقوا جزءاً
      // فعلياً من شبكة القدرات بعد ما اتضافوا في deterministicCapabilityOptions —
      // ده تغيير كابابيليتي شرعي، مش إخفاق: التوقّع القديم كان مكتوب قبل
      // إضافتهم فكان بيفشل من غير أي عيب في الكود.
      'memory_list', 'memory_remember',
      'soon_set_homework_free', 'soon_attendance_mark', 'soon_reminders',
    ]),
  )
  const absence = grid.find((o) => o.id === 'absence_summary')
  eq('شبكة: مثال الغياب برقم غربي موحّد', absence.message, 'مين غاب أكتر من 3 مرات؟')
  eq('شبكة: اسم المتأخرات قصير', grid.find((o) => o.id === 'unpaid_students').label, 'المتأخرات')
  eq('شبكة: لا «تنبيه شرطي»', grid.find((o) => o.id === 'create_alert_rule').label, 'تنبيه غياب متكرر')
  check('شبكة: المعطّلة في الآخر دائماً',
    grid.slice(-3).every((o) => o.disabled === true) && grid.slice(0, -3).every((o) => !o.disabled))
}

// ---------------------------------------------------------------------------
// (٢) ترتيب الاقتراحات — تعادل ومتابعات
// ---------------------------------------------------------------------------
{
  const det = new DeterministicPlanner({
    loadGroups: async () => [{ id: GROUP, name: 'مجموعة السبت' }],
    now: () => NOW,
  })
  const tie = await det.plan({ message: 'ديون وتغيب الطلاب', teacherId: TEACHER, history: [] })
  check('تعادل: خطوة توضيح بخيارات', tie.type === 'answer' && Array.isArray(tie.options), JSON.stringify(tie).slice(0, 160))
  eq(
    'تعادل: المتأخرات قبل الغياب (أولوية عند تساوي الدرجة)',
    JSON.stringify((tie.options ?? []).map((o) => o.id)),
    JSON.stringify(['unpaid_students', 'absence_summary']),
  )

  const fu = followUpOptionsFor('unpaid_students', { count: 3, total_balance: 300 })
  eq('متابعة متأخرات: التذكير الواعي بالبيانات أولاً',
    JSON.stringify(fu.map((o) => o.id)),
    JSON.stringify(['remind_unpaid', 'absence_summary', 'collection_summary', 'daily_brief']))
  const fuAbs = followUpOptionsFor('absence_summary', {
    students: [{ student_id: 'a', name: 'أ', absences: 4 }],
  })
  eq('متابعة غياب: تنبيه ثم تذكير ثم نوايا',
    JSON.stringify(fuAbs.map((o) => o.id)),
    JSON.stringify(['alert_rule', 'remind_absence', 'unpaid_students', 'homework_summary']))
  check('متابعة: بلا تكرار معرّفات وبحدّ 5',
    new Set(fu.map((o) => o.id)).size === fu.length && fu.length <= 5)
}

const total = pass + misses.length
console.log(`\nنتيجة بطارية المخرجات: ${pass}/${total} = ${((pass / total) * 100).toFixed(1)}%`)
if (misses.length > 0) {
  console.log('الإخفاقات:')
  for (const m of misses) console.log(m)
  process.exitCode = 1
}
