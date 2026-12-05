// ============================================================================
// بطارية فرانكو (نقحرة) للبوتات — قياس فهم الأسئلة بحروف لاتينية
// ----------------------------------------------------------------------------
// أسئلة مصرية فرانكو كما يكتبها المستخدمون فعليًا على واتساب/تليجرام.
// النجاح = نية الرد تساوي المتوقعة. منفصلة عن بطارية الصياغات العربية
// وعن الخصومية — تُقاس قبل/بعد طبقة النقحرة (core/franco.ts).
//
// التشغيل: node tools/franco-battery.mjs
// ============================================================================
import { MisterBot } from '../mister/bot.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { AudienceGuide } from '../mister/audience.ts';

const data = new DemoMisterData();
const mister = new MisterBot({ data, today: DEMO_TODAY });
const audience = new AudienceGuide({ data, today: DEMO_TODAY });

// [النص، النية المتوقعة]
const MISTER_CASES = [
  ['meen mota2akher fel daf3?', 'late_payers'],
  ['meen elly ma dafa3sh?', 'late_payers'],
  ['meen lessa ma dafa3sh?', 'late_payers'],
  ['meen gheeb kteer?', 'repeated_absence'],
  ['meen ghaab aktar men 5 marat?', 'repeated_absence'],
  ['hasalt kam elshahr da?', 'collection_summary'],
  ['hasalna kam elshahr elly fat?', 'collection_summary'],
  ['eh hesas enaharda?', 'schedule_today'],
  ['meen masallemsh el wageb?', 'homework_summary'],
  ['salam 3aleikom', 'greet'],
  ['eh akhbar el taqs enaharda?', 'fallback'],
];

const STUDENT_CASES = [
  ['eh hesas bokra?', 'upcoming'],
];

let pass = 0;
let total = 0;
const failures = [];
function run(section, text, expect, actual) {
  total++;
  if (actual === expect) pass++;
  else failures.push(`[${section}] «${text}» متوقع ${expect} — فعلي ${actual}`);
}

for (const [text, expect] of MISTER_CASES) {
  run('مدرس', text, expect, mister.reply(text, undefined).intent);
}
for (const [text, expect] of STUDENT_CASES) {
  run('طالب', text, expect, audience.handleStudentText('s1', text).intent);
}

console.log(`\nنتيجة بطارية فرانكو البوتات: ${pass}/${total} = ${((pass / total) * 100).toFixed(1)}%`);
if (failures.length > 0) {
  console.log('الإخفاقات:');
  for (const f of failures) console.log('  ✗ ' + f);
}
