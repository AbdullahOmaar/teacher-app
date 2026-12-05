// ============================================================================
// البطارية الخصومية لبوت مستر — هجوم ذاتي التوليد على طبقة الفهم
// ----------------------------------------------------------------------------
// فكرة مختلفة عن بطارية الصياغات (tools/phrasing-battery.mjs): هنا لا نكتب
// صياغات يدويًا، بل نأخذ حالات أساسية معروفة النية ونولّد منها نسخًا
// مشوّهة آليًا (حذف/تكرار/قلب حروف، دمج/فصل كلمات، إحاطة عامية، صياغات
// غير مباشرة...) وكل توليد حتمي (deterministic) فالنتائج قابلة لإعادة
// الإنتاج بايت-ب-بايت.
//
// دفعتان:
// - wave1: تشويش مفرد (تشويش واحد في الحالة).
// - wave2: تشويش مركّب (تشويشان معًا) + كتابة فرانكو (لاتينية) — الفرانكو
//   خارج نطاق المحرك الحالي بوعي، ويُقاس ويُوثّق منفصلًا ولا يُحتسب في
//   نسبة الاستقرار.
//
// كل فشل يُصنّف بفئة خطأ معلنة من تعريف التشويش نفسه (morphology /
// noise / tokenization / dialect / script) — ده مدخل تحليل الأخطاء المصنف.
//
// التشغيل: node tools/adversarial-battery.mjs [wave1|wave2|all]
// ============================================================================
import { MisterBot } from '../mister/bot.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';

const bot = new MisterBot({ data: new DemoMisterData(), today: DEMO_TODAY });

// حالات أساسية: نية واحدة واضحة لكل حالة (من بطارية الصياغات الأساسية).
const BASE = [
  ['مين متأخر في الدفع؟', 'late_payers'],
  ['مين لسه مدفعش؟', 'late_payers'],
  ['وريني المديونين', 'late_payers'],
  ['أحمد سمير دفع كام؟', 'student_balance'],
  ['باقي كام على مريم خالد؟', 'student_balance'],
  ['مين غاب النهارده؟', 'absent_today'],
  ['مين محضرش النهارده؟', 'absent_today'],
  ['مين اتأخر عن حصة النهارده؟', 'late_today'],
  ['حضور أحمد سمير', 'student_attendance'],
  ['مين بيغيب كتير؟', 'repeated_absence'],
  ['مين مجاش الحصص على طول؟', 'repeated_absence'],
  ['مين مسلمش الواجب؟', 'homework_summary'],
  ['حصلت كام الشهر ده؟', 'collection_summary'],
  ['تحصيل الشهر ده كام؟', 'collection_summary'],
  ['ملخص اليوم', 'daily_summary'],
  ['عندي تنبيهات؟', 'alerts'],
  ['حصص النهارده', 'schedule_today'],
  ['الجدول كله', 'schedule'],
  ['كام طالب عندي؟', 'count'],
  ['فاضل كام مكان؟', 'capacity'],
  ['قارن بين تالتة ثانوي وتانية ثانوي', 'compare_groups'],
];

// ---------- أدوات تشويش حتمية ----------

/** أطول كلمة (٤+ حروف) — غالبًا كلمة المفهوم. */
function targetWord(text) {
  const words = text.replace(/[؟?]/g, '').split(' ').filter(Boolean);
  let best = null;
  for (const w of words) if (w.length >= 4 && (!best || w.length > best.length)) best = w;
  return best;
}

function replaceWord(text, word, next) {
  return text.replace(word, next);
}

/** حذف حرف أوسط من أطول كلمة. */
function typoDelete(text) {
  const w = targetWord(text);
  if (!w) return null;
  const i = Math.floor(w.length / 2);
  return replaceWord(text, w, w.slice(0, i) + w.slice(i + 1));
}

/** تكرار حرف أوسط. */
function typoDup(text) {
  const w = targetWord(text);
  if (!w) return null;
  const i = Math.floor(w.length / 2);
  return replaceWord(text, w, w.slice(0, i) + w[i] + w.slice(i));
}

/** قلب حرفين متجاورين في الوسط. */
function typoSwap(text) {
  const w = targetWord(text);
  if (!w || w.length < 4) return null;
  const i = Math.floor(w.length / 2) - 1;
  return replaceWord(text, w, w.slice(0, i) + w[i + 1] + w[i] + w.slice(i + 2));
}

/** دمج أول كلمتين في كلمة واحدة. */
function spaceMerge(text) {
  const parts = text.split(' ');
  if (parts.length < 3) return null;
  return [parts[0] + parts[1], ...parts.slice(2)].join(' ');
}

/** فصل أطول كلمة إلى نصفين بمسافة. */
function spaceSplit(text) {
  const w = targetWord(text);
  if (!w || w.length < 5) return null;
  const i = Math.floor(w.length / 2);
  return replaceWord(text, w, w.slice(0, i) + ' ' + w.slice(i));
}

/** إحاطة مناداة/رجاء عامية. */
function dialectWrap(text) {
  return 'يا مستر ' + text.replace(/[؟?]$/, '') + ' ضروري';
}

/** صياغة غير مباشرة: طلب معرفة بدل سؤال مباشر. */
function indirect(text) {
  return 'عايز أعرف ' + text.replace(/[؟?]$/, '');
}

/** رجاء مهذب قبل السؤال. */
function politeWrap(text) {
  return 'لو سمحت ' + text;
}

/** عامية ثقيلة: إضافات حشو + إسقاط الهمزات كتابةً. */
function heavyDialect(text) {
  return ('بقولك ' + text.replace(/[؟?]$/, '') + ' خالص').replace(/أ/g, 'ا').replace(/إ/g, 'ا');
}

// --- دفعة ثالثة (أصعب): تشويش ثلاثي وبنيوي ---

/** حذف حرف من كلمة + مضاعفة حرف من كلمة أخرى + إحاطة عامية. */
function tripleNoise(text) {
  const a = typoDelete(text);
  if (!a) return null;
  const b = typoDup(a);
  if (!b) return null;
  return dialectWrap(b);
}

/** حذف أداة الاستفهام الافتتاحية: عبارة موضوع بدل سؤال. */
function barePhrase(text) {
  const stripped = text.replace(/^(مين|من)\s+/, '').replace(/[؟?]$/, '');
  return stripped === text ? null : stripped;
}

/** تكرار السؤال كاملًا مرتين (سلوك مستخدم حقيقي). */
function repeatTwice(text) {
  const q = text.replace(/[؟?]$/, '');
  return q + '؟ ' + q + '؟';
}

/** إدخال حشو في منتصف الجملة. */
function midInsert(text) {
  const words = text.split(' ');
  if (words.length < 3) return null;
  return [words[0], 'بجد', ...words.slice(1)].join(' ');
}

/** خلط ترتيب كلمتين متجاورتين في الوسط. */
function wordShuffle(text) {
  const words = text.split(' ');
  if (words.length < 4) return null;
  const out = [...words];
  [out[1], out[2]] = [out[2], out[1]];
  const joined = out.join(' ');
  return joined === text ? null : joined;
}

// فرانكو (أرابيزي) — خارج النطاق الحالي بوعي: تُقاس وتُوثّق ولا تُحتسب.
const FRANCO = [
  ['meen ghab elnaharda?', 'absent_today'],
  ['meen met2a5ar fel daf3?', 'late_payers'],
  ['7asalt kam elshahr da?', 'collection_summary'],
];

const WAVE1 = [
  { name: 'typoDelete', cat: 'morphology', fn: typoDelete },
  { name: 'typoDup', cat: 'morphology', fn: typoDup },
  { name: 'typoSwap', cat: 'morphology', fn: typoSwap },
  { name: 'dialectWrap', cat: 'noise', fn: dialectWrap },
  { name: 'indirect', cat: 'noise', fn: indirect },
  { name: 'politeWrap', cat: 'noise', fn: politeWrap },
];

const WAVE2 = [
  { name: 'typoDelete+dialectWrap', cat: 'morphology', fn: (t) => { const a = typoDelete(t); return a && dialectWrap(a); } },
  { name: 'typoSwap+indirect', cat: 'morphology', fn: (t) => { const a = typoSwap(t); return a && indirect(a); } },
  { name: 'typoDelete+typoDup(2nd)', cat: 'morphology', fn: (t) => { const a = typoDelete(t); if (!a) return null; const b = typoDup(a); return b; } },
  { name: 'spaceMerge', cat: 'tokenization', fn: spaceMerge },
  { name: 'spaceSplit', cat: 'tokenization', fn: spaceSplit },
  { name: 'heavyDialect', cat: 'dialect', fn: heavyDialect },
];

function runWave(label, mutations, countInStability = true) {
  let pass = 0;
  let total = 0;
  const failures = [];
  for (const [text, expect] of BASE) {
    for (const m of mutations) {
      const mutated = m.fn(text);
      if (!mutated || mutated === text) continue;
      total++;
      const actual = bot.reply(mutated).intent;
      if (actual === expect) pass++;
      else failures.push({ cat: m.cat, mutation: m.name, base: text, mutated, expect, actual });
    }
  }
  console.log(`\n=== ${label}: ${pass}/${total} = ${total ? ((pass / total) * 100).toFixed(1) : '—'}% ===`);
  if (failures.length) {
    console.log('--- فشل مصنّف ---');
    for (const f of failures) console.log(`✗ [${f.cat}/${f.mutation}] «${f.mutated}» (من «${f.base}») متوقع ${f.expect} — فعلي ${f.actual}`);
  }
  return { pass, total, failures, countInStability };
}

const WAVE3 = [
  { name: 'tripleNoise', cat: 'morphology', fn: tripleNoise },
  { name: 'barePhrase', cat: 'scope', fn: barePhrase },
  { name: 'repeatTwice', cat: 'noise', fn: repeatTwice },
  { name: 'midInsert', cat: 'noise', fn: midInsert },
  { name: 'wordShuffle', cat: 'noise', fn: wordShuffle },
];

const which = process.argv[2] ?? 'all';
const results = [];
if (which === 'wave1' || which === 'all') results.push(runWave('الدفعة الأولى — تشويش مفرد', WAVE1));
if (which === 'wave3' || which === 'all') results.push(runWave('الدفعة الثالثة — تشويش ثلاثي وبنيوي', WAVE3));
if (which === 'wave2' || which === 'all') {
  results.push(runWave('الدفعة الثانية — تشويش مركّب', WAVE2));
  // الفرانكو: قياس منفصل موثّق، لا يدخل نسبة الاستقرار.
  let fPass = 0;
  console.log('\n--- فرانكو (خارج النطاق — توثيق فقط) ---');
  for (const [text, expect] of FRANCO) {
    const actual = bot.reply(text).intent;
    if (actual === expect) fPass++;
    console.log(`${actual === expect ? '✓' : '✗'} [script/franco] «${text}» متوقع ${expect} — فعلي ${actual}`);
  }
  console.log(`فرانكو: ${fPass}/${FRANCO.length} (لا يُحتسب في الاستقرار)`);
}
const counted = results.filter((r) => r.countInStability);
const p = counted.reduce((a, r) => a + r.pass, 0);
const t = counted.reduce((a, r) => a + r.total, 0);
console.log(`\nإجمالي الاستقرار الخصومي (بدون فرانكو): ${p}/${t} = ${t ? ((p / t) * 100).toFixed(1) : '—'}%`);
