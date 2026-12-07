// ============================================================================
// بطارية صياغات البوتات — قياس نسبة نجاح توجيه النوايا قبل/بعد تطوير العقل
// ----------------------------------------------------------------------------
// صياغات متنوعة لكل قدرة ولكل دور (مدرس/طالب/ولي أمر/عميل متجر): عامية
// مصرية، فصحى، أخطاء إملائية، صياغات غير مباشرة، أسئلة مركّبة، متابعات
// سياقية، وحالات توضيح وسقوط مصمم.
//
// النجاح = نية الرد تساوي المتوقعة. للمركّبة: النية 'compound:a+b' بأي
// ترتيب. للتوضيح: النية 'clarify'. للسقوط: 'fallback'.
//
// التشغيل: node tools/phrasing-battery.mjs
// ============================================================================
import { MisterBot } from '../mister/bot.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { MisterGuide } from '../mister/guide.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { StoreBot } from '../store/bot.ts';
import { DemoStoreData } from '../store/data.ts';
import { AudienceGuide } from '../mister/audience.ts';

const data = new DemoMisterData();
const mister = new MisterBot({ data, today: DEMO_TODAY });
const audience = new AudienceGuide({ data, today: DEMO_TODAY });

// كل حالة: [النص، المتوقع] أو { text, expect, ctx } للمتابعات السياقية.
// المتوقع: اسم نية، أو مصفوفة أسماء مقبولة، أو 'compound:a+b'، أو 'clarify'.
const MISTER_CASES = [
  // --- تحية وشكر ---
  ['سلام عليكم', 'greet'],
  ['السلام عليكم ورحمة الله', 'greet'],
  ['ازيك يا بوت', 'greet'],
  ['صباح الخير', 'greet'],
  ['شكرا ليك', 'thanks'],
  ['متشكر جدا', 'thanks'],
  // --- طلبات كتابة (تُرفض بأدب — البوت المباشر قراءة فقط) ---
  ['سجل حضور أحمد سمير', 'write_request'],
  ['امسح الطالب ده', 'write_request'],
  // --- المتأخرون في الدفع ---
  ['مين متأخر في الدفع؟', 'late_payers'],
  ['مين لسه مدفعش؟', 'late_payers'],
  ['المتاخرين في الدفع مين', 'late_payers'],
  ['مين عليه فلوس؟', 'late_payers'],
  ['مين مدفعش الشهر ده؟', 'late_payers'],
  ['وريني المديونين', 'late_payers'],
  ['المستحقات المتأخرة عند مين؟', 'late_payers'],
  ['مين متاخر في الدفعع؟', 'late_payers'],
  ['من هم المتأخرون في السداد؟', 'late_payers'],
  ['الطلاب اللي مدفعوش لحد دلوقتي', 'late_payers'],
  // --- رصيد طالب بعينه ---
  ['أحمد سمير دفع كام؟', 'student_balance'],
  ['باقي كام على مريم خالد؟', 'student_balance'],
  ['حساب يوسف عادل ايه؟', 'student_balance'],
  ['مصاريف عمر محمود كام؟', 'student_balance'],
  ['احمد سمير دفع كاام؟', 'student_balance'],
  // --- غياب النهارده ---
  ['مين غاب النهارده؟', 'absent_today'],
  ['غيابات النهارده', 'absent_today'],
  ['مين غايب النهارده؟', 'absent_today'],
  ['مين محضرش النهارده؟', 'absent_today'],
  ['مين مجاش النهارده؟', 'absent_today'],
  ['مين اتأخر عن حصة النهارده؟', 'late_today'],
  // --- حضور طالب بعينه ---
  ['حضور أحمد سمير', 'student_attendance'],
  ['أحمد سمير غاب كام مرة؟', 'student_attendance'],
  ['حضور مريم خالد ايه؟', 'student_attendance'],
  // --- الغياب المتكرر (قدرة جديدة) ---
  ['مين بيغيب كتير؟', 'repeated_absence'],
  ['مين غاب أكتر من مرة؟', 'repeated_absence'],
  ['الغياب المتكرر عند مين؟', 'repeated_absence'],
  ['مين مجاش الحصص على طول؟', 'repeated_absence'],
  ['مين بيغيب على طول؟', 'repeated_absence'],
  ['من يتغيب كثيرا؟', 'repeated_absence'],
  ['مين غاب مرتين؟', 'repeated_absence'],
  // --- الواجبات (قدرة جديدة) ---
  ['واجبات تالتة ثانوي', 'homework_summary'],
  ['مين مسلمش الواجب؟', 'homework_summary'],
  ['مين لسه مسلمش واجباته؟', 'homework_summary'],
  ['تسليمات الواجب عند مين ناقصة؟', 'homework_summary'],
  // --- التحصيل (قدرة جديدة) ---
  ['حصلت كام الشهر ده؟', 'collection_summary'],
  ['تحصيل الشهر ده كام؟', 'collection_summary'],
  ['لميت كام من الطلاب؟', 'collection_summary'],
  ['ايرادات الشهر ايه؟', 'collection_summary'],
  // --- ملخص اليوم والتنبيهات (قدرات جديدة) ---
  ['ملخص اليوم', 'daily_summary'],
  ['وريني ملخص النهارده', 'daily_summary'],
  ['أخبار النهارده ايه؟', 'daily_summary'],
  ['عندي تنبيهات؟', 'alerts'],
  ['فيه تنبيهات مهمة؟', 'alerts'],
  // --- جدول وحصص ---
  ['حصص النهارده', 'schedule_today'],
  ['عندي ايه النهارده؟', 'schedule_today'],
  ['جدول النهارده', 'schedule_today'],
  ['الجدول كله', 'schedule'],
  ['مواعيد المجموعات', 'schedule'],
  ['جدول تالتة ثانوي', 'schedule'],
  // --- عدد وسعة ---
  ['كام طالب عندي؟', 'count'],
  ['عدد الطلاب', 'count'],
  ['كام طالب في تالتة ثانوي؟', 'count'],
  ['فاضل كام مكان؟', 'capacity'],
  ['فيه أماكن فاضية؟', 'capacity'],
  // --- توضيح مصمم (صياغة قريبة من نيتين) ---
  ['مين اتأخر؟', 'clarify'],
  ['الفلوس', 'clarify'],
  // --- مركّبة (سؤالان في رسالة) ---
  ['مين غاب النهارده وكام طالب عندي؟', 'compound:absent_today+count'],
  ['مين متأخر في الدفع وجدول النهارده ايه؟', 'compound:late_payers+schedule_today'],
  ['حصلت كام ومين غاب النهارده؟', 'compound:collection_summary+absent_today'],
  // --- متابعات سياقية ---
  { text: 'وكام عددهم؟', ctx: { lastIntent: 'late_payers' }, expect: 'count' },
  { text: 'ومين اتأخر؟', ctx: { lastIntent: 'absent_today' }, expect: 'late_today' },
  // --- مقارنة مجموعتين (قدرة جديدة — جولة ٢) ---
  ['قارن بين تالتة ثانوي وتانية ثانوي', 'compare_groups'],
  ['قارن الحضور بين تالتة ثانوي وتانية ثانوي', 'compare_groups'],
  ['الفرق بين تالتة ثانوي وأولى ثانوي ايه؟', 'compare_groups'],
  ['مقارنة بين أولى ثانوي وتالتة ثانوي', 'compare_groups'],
  ['قارنلي بين تانية ثانوي وتالتة ثانوي في الواجبات', 'compare_groups'],
  // --- تحصيل بنطاقات (جولة ٢ — النية واحدة والنطاق في النص) ---
  ['حصلت كام الأسبوع ده؟', 'collection_summary'],
  ['تحصيل الشهر اللي فات كام؟', 'collection_summary'],
  ['ايرادات الأسبوع ده ايه؟', 'collection_summary'],
  // --- واجبات بنطاق أسبوعي (جولة ٢) ---
  ['واجبات الأسبوع ده', 'homework_summary'],
  ['واجبات الأسبوع الجاي ايه؟', 'homework_summary'],
  // --- جولة ٣: تواريخ نسبية تُحل لنطاقات ---
  ['مين غاب امبارح؟', 'absent_today'],
  ['مين غاب يوم السبت؟', 'absent_today'],
  ['مين اتأخر امبارح؟', 'late_today'],
  ['حصص بكره ايه؟', 'schedule_today'],
  ['حصص يوم السبت', 'schedule_today'],
  ['واجبات يوم السبت', 'homework_summary'],
  ['حصلت كام امبارح؟', 'collection_summary'],
  ['تحصيل الاسبوع اللي فات كام؟', 'collection_summary'],
  // --- جولة ٣: حضور ونفي واستثناء ---
  ['مين حضر النهارده؟', 'present_today'],
  ['مين حاضر النهارده؟', 'present_today'],
  ['مش الغايبين — الحاضرين', 'present_today'],
  ['مين مش غايب النهارده؟', 'present_today'],
  ['مين متأخر في الدفع إلا أحمد سمير؟', 'late_payers'],
  ['لا قصدي مين غاب النهارده', 'absent_today'],
  // --- سقوط مصمم ---
  ['الطقس النهارده عامل ايه؟', 'fallback'],
  ['عايز ألعب كورة', 'fallback'],
];

const STORE_CASES = [
  ['سلام عليكم', 'greet'],
  ['شكرا', 'thanks'],
  ['عايز أكلم موظف', 'human'],
  ['عايز حد من خدمة العملاء', 'human'],
  ['الغي الأوردر', 'cancel'],
  ['كنسل الطلب بتاعي', 'cancel'],
  ['فين الأوردر بتاعي؟', 'order_status'],
  ['حالة الطلب ايه؟', 'order_status'],
  ['عايز أطلب سماعة بلوتوث', 'new_order'],
  ['عاوز أشتري كفر موبايل', 'new_order'],
  ['بكام السماعة البلوتوث؟', 'price'],
  ['سعر الشاحن السريع كام؟', 'price'],
  ['السماعة البلوتوث متوفرة؟', 'stock'],
  ['عندكم ايه؟', 'list'],
  ['وريني الكتالوج', 'list'],
];

const STUDENT_CASES = [
  // [النص، المتوقع] — الطالب s1 (أحمد سمير)
  ['حضوري ايه؟', 'attendance'],
  ['أنا غبت كام مرة؟', 'attendance'],
  ['درجاتي كام؟', 'grades'],
  ['عليا كام؟', 'balance'],
  ['مصاريفي لسه كام؟', 'balance'],
  ['واجباتي ايه؟', 'homework'],
  ['مجموعتي امتى؟', 'groups'],
  ['حصصي الجاية امتى؟', 'upcoming'],
  ['ملخصي اليوم', 'daily'],
  ['الطقس عامل ايه؟', 'fallback'],
];

const GUARDIAN_CASES = [
  // ولي أمر بأبناء [s5, s6] والابن المختار s5 (عمر محمود)
  ['حضور ابني ايه؟', 'attendance'],
  ['درجات ابني كام؟', 'grades'],
  ['ابني عليه فلوس كام؟', 'balance'],
  ['واجبات ابني ايه؟', 'homework'],
  ['مجموعة ابني امتى؟', 'groups'],
  ['فيه تنبيهات غياب لابني؟', 'absence_alerts'],
  ['ملخص ابني اليوم', 'daily'],
  ['الطقس عامل ايه؟', 'fallback'],
];

function ok(actual, expect) {
  if (Array.isArray(expect)) return expect.includes(actual);
  if (expect.startsWith('compound:')) {
    if (!actual.startsWith('compound:')) return false;
    const want = expect.slice('compound:'.length).split('+').sort();
    const got = actual.slice('compound:'.length).split('+').sort();
    return JSON.stringify(want) === JSON.stringify(got);
  }
  return actual === expect;
}

let pass = 0;
let total = 0;
const failures = [];
function run(section, text, expect, actual) {
  total++;
  if (ok(actual, expect)) pass++;
  else failures.push(`[${section}] «${text}» متوقع ${JSON.stringify(expect)} — فعلي ${actual}`);
}

for (const c of MISTER_CASES) {
  const kase = Array.isArray(c) ? { text: c[0], expect: c[1] } : c;
  const r = mister.reply(kase.text, kase.ctx);
  run('مدرس', kase.text, kase.expect, r.intent);
}
for (const [text, expect] of STORE_CASES) {
  const bot = new StoreBot(new DemoStoreData());
  run('متجر', text, expect, bot.reply(text, {}).intent);
}
for (const [text, expect] of STUDENT_CASES) {
  run('طالب', text, expect, audience.handleStudentText('s1', text).intent);
}
for (const [text, expect] of GUARDIAN_CASES) {
  const session = { childId: 's5' };
  run('ولي أمر', text, expect, audience.handleGuardianText(session, ['s5', 's6'], text).intent);
}

// --- جولة ٣: تعلّم التصحيحات — سيناريوهات «صحّح → اسأل تاني» عبر الدليل ---
// كل خطوة: { text } رسالة، أو { tap } زر، ومتوقع نية الرد. الجلسة جديدة
// لكل سيناريو. التعلم داخل الجلسة (learned) وبين الجلسات عبر إشارات
// الجلسة المحفوظة للهوية (picks) — السيناريو ج يزرع picks كأنها محفوظة
// من محادثات سابقة لنفس الهوية الموثقة.
const GUIDE_CASES = [
  {
    name: 'تعلّم: متأخر حضور',
    steps: [
      { text: 'مين اتأخر؟', expect: 'clarify' },
      { tap: 'clar:late_today', expect: 'late_today' },
      { text: 'مين اتأخر؟', expect: 'late_today' },
    ],
  },
  {
    name: 'تعلّم: متأخر دفع',
    steps: [
      { text: 'مين اتأخر؟', expect: 'clarify' },
      { tap: 'clar:late_payers', expect: 'late_payers' },
      { text: 'مين اتأخر؟', expect: 'late_payers' },
    ],
  },
  {
    name: 'إشارات محفوظة بين الجلسات',
    seed: { picks: { late_payers: 3 } },
    steps: [
      { text: 'مين اتأخر؟', expect: 'late_payers' },
    ],
  },
];

for (const gc of GUIDE_CASES) {
  const guide = new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY });
  const session = { ...(gc.seed ?? {}) };
  for (const step of gc.steps) {
    const r = step.tap ? guide.handleCallback(session, step.tap) : guide.handleText(session, step.text);
    run('تعلّم', `${gc.name}: ${step.tap ?? step.text}`, step.expect, r.intent);
  }
}

console.log(`بطارية صياغات البوتات: ${pass}/${total} = ${((pass / total) * 100).toFixed(1)}%`);
if (failures.length) {
  console.log('--- الفاشلة ---');
  for (const f of failures) console.log('✗ ' + f);
}
