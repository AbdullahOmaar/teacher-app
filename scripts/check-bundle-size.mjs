#!/usr/bin/env node
/**
 * حارس حجم الحزمة (فجوة 7 — Phase 2 T8 / 3A-712).
 *
 * يقيس بناء dist الفعلي ويقارنه بميزانيات موثقة — لا أرقام من الذاكرة:
 * خط الأساس قيس من بناء main ‏(4f99130) بتاريخ 2026-11-25، والميزانية =
 * خط الأساس + هامش نمو مقصود (~١٠٪) حتى لا يرنّ الحارس مع كل ميزة
 * صغيرة، لكن أي قفزة حقيقية (اعتمادية ثقيلة تتسلل للدفعة الأولى، أو
 * فقدان تقسيم كسول لشاشة ثقيلة) تكسره بصوت عالٍ في CI.
 * أُعيد خط الأساس 2026-11-27 بعد دفعة أدمن المنصة (#50–#54: إعلانات/
 * تذاكر/تدقيق/2FA/أجهزة — كلها في chunk ‏/admin الكسول، بلا اعتمادية
 * جديدة): الأولي 294,315 والكلي 799,519؛ الميزانية = الأساس + ~10%
 * كما قبل — رفع موثق لا إسكات، راجع docs/PHASE2-T8-PERF-A11Y.md §١.
 * رُفعت ميزانية JS الكلي 2026-11-29: 880,000 ← 885,000 بقرار مدير
 * موثق في docs/PHASE2-T8-PERF-A11Y.md §1.2 — إضافة لوحة الأدمن
 * والتفعيل في #130 + نمو main بعد #129 (قياس الرانر 880,310).
 * رُفعت ميزانية JS الكلي 2026-11-30: 885,000 ← 890,000 بقرار موثق
 * في docs/PHASE2-T8-PERF-A11Y.md §1.2 — صفحة «الخطط والفيتشرز»
 * الجديدة /admin/plans (0100 — مسار ب): chunk كسول جديد 2,249 gzip +
 * نمو مشترك (تسميات/خطافات/ترجمات) بإجمالي +4,313 عن main ‏(b0b4d123:
 * 883,611)، والقياس المحلي بعد الإضافة 887,924 — بلا اعتمادية جديدة
 * وبلا فقدان تقسيم كسول، والأولي داخل ميزانيته (323,598/325,000).
 * رُفعت الميزانيتان 2026-11-30 بقرار مدير موثق في §1.2 نفسه:
 * الأولي 325,000 ← 326,000 والكلي 885,000 ← 890,000 — توصيلات
 * حالات الفيتشرز في #162 (سجل 0100 + حارس المسار + التنقّل ثلاثي
 * الحالة؛ قياس الرانر قبل التقليم 325,083/886,260 وبعده
 * 323,966/885,708)؛ والكلي 890,000 هو الثابت نفسه الموثق في #161
 * حتى يتقارب الثابتان على قيمة واحدة عند الدمج.
 * رُفعت ميزانية JS الكلي 2026-11-30 بقرار مدير موثق في §1.2 نفسه
 * (قرار #160): 890,000 ← 891,000 — قياس الرانر على رأس #161 ‏(b0bfdfaf):
 * 890,487 (تجاوز 487 بايت، 0.05%) بعد دمج #162؛ والتقليم مرفوض
 * بقرار مدير (التكلفة أعلى من الفايدة — سابقة #130/#162).
 * رُفعت الميزانيتان 2026-11-30 بقرار مدير موثق في §1.2 نفسه
 * (قرار مدير — دلتا QA ‏CR على #172 ‏7268324235): الأولي 326,000 ← 327,000
 * والكلي 891,000 ← 952,000 — قياس الرانر على رأس #172 ‏(73f011d4):
 * الأولي 326,572 والكلي 951,934؛ التجاوز الكلي ≈ chunk الإنجليزية الكسول
 * حرفيًا (61.33KB gzip) — قاموس ثانٍ كامل لا يدخل ميزانية قاموس واحد؛
 * والتقليم مرفوض بقرار مدير (التكلفة أعلى من الفايدة — سابقة #130/#162/#160).
 * رُفعت ميزانية JS الكلي 2026-11-30 بقرار مدير موثق في §1.2 نفسه
 * (قرار مدير #173 — دلتا QA ‏CR على #174 ‏7269194878): الكلي
 * 952,000 ← 953,000 — قياس الرانر على رأس #174 ‏(f2fb1219):
 * الكلي 952,310 (تجاوز 310 بايت) والثانية 952,152؛ الأولي داخل
 * ميزانيته في التشغيلتين؛ والتقليم مرفوض بقرار مدير (سابقة #130/#162/#160/#170).
 * رُفعت ميزانية JS الكلي 2026-11-30 بقرار مدير #173 موثق في §1.2 نفسه
 * (دلتا QA ‏CR على #169 ‏7269157631): 952,000 ← 953,000 — قياس الرانر
 * على رأس الريباز ‏(f0d9e4ba): الكلي 952,638 (تجاوز 638 بايت، 0.07%)؛
 * الأولي 326,591 داخل 327,000 ✓. السبب: اتحاد إعادة تصميم المساعد
 * مع القاموس الإنجليزي الكسول؛ والتقليم مرفوض بقرار مدير (التكلفة
 * أعلى من الفايدة — سابقة #130/#162/#160/#170).
 *
 * المقاييس:
 * - JS الأولي: كل ملفات JS المشار إليها من dist/index.html ‏(script +
 *   modulepreload) — ما يُنزَّل فعلاً قبل أول رسم تفاعلي.
 * - JS الكلي: كل chunks ‏(بما فيها الكسولة) — سقف ضد تضخم عام.
 * - أكبر chunk منفرد: يمنع شاشة/مكتبة واحدة من الابتلاع الصامت.
 * - CSS الكلي: ملف واحد حالياً.
 * الأوزان تُقاس gzip (ما يمرّ على الشبكة فعلياً) والخام يُطبع للسياق.
 *
 * التشغيل: بعد `npm run build` — ‏`npm run test:bundle`.
 * في CI: خطوة حاجبة داخل وظيفة check-and-test (قرار التوثيق في
 * docs/PHASE2-T8-PERF-A11Y.md §١).
 */
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const DIST = path.join(ROOT, 'dist');
const ASSETS = path.join(DIST, 'assets');

/* الميزانيات (بايتات gzip ما لم يُذكر) — خط الأساس 2026-11-27 بين قوسين (أُعيد بعد دفعة أدمن المنصة) */
const BUDGETS = {
  initialJsGzip: 327_000, // (294,315 عند إعادة القياس — رُفعت 2026-11-30 بقرار مدير موثق في §1.2؛ ورُفعت 326,000 ← 327,000 بقرار مدير في §1.2 نفسه)
  totalJsGzip: 953_000, // (799,519 — أُعيدت 2026-11-29 ثم رُفعت 2026-11-30 بقرار مدير موثق في §1.2؛ ورُفعت 890,000 ← 891,000 بقرار #160 في §1.2 نفسه؛ ورُفعت 891,000 ← 952,000 بقرار مدير في §1.2 نفسه؛ ورُفعت 952,000 ← 953,000 بقرار مدير #173 في §1.2 نفسه)
  largestChunkRaw: 560_000, // (477,300 — chunk مكتبة الجداول الكسول)
  totalCssGzip: 24_000, // (19,960)
};

function gzipSize(buf) {
  return zlib.gzipSync(buf).length;
}

function fail(msg) {
  console.error(`✗ ${msg}`);
  process.exitCode = 1;
}

if (!fs.existsSync(path.join(DIST, 'index.html'))) {
  console.error('dist/index.html غير موجود — شغّل `npm run build` أولاً.');
  process.exit(1);
}

const html = fs.readFileSync(path.join(DIST, 'index.html'), 'utf8');
const initialRefs = new Set(
  [...html.matchAll(/(?:src|href)="(?:\/)?(assets\/[^"]+\.js)"/g)].map((m) => m[1]),
);
if (initialRefs.size === 0) fail('لم يُعثر على أي JS مرجعي في index.html — شكل البناء تغيّر؟');

let initialRaw = 0;
let initialGzip = 0;
let totalJsRaw = 0;
let totalJsGzip = 0;
let totalCssRaw = 0;
let totalCssGzip = 0;
let largest = { name: '', raw: 0 };

for (const f of fs.readdirSync(ASSETS)) {
  const p = path.join(ASSETS, f);
  const buf = fs.readFileSync(p);
  if (f.endsWith('.js')) {
    const gz = gzipSize(buf);
    totalJsRaw += buf.length;
    totalJsGzip += gz;
    if (buf.length > largest.raw) largest = { name: f, raw: buf.length };
    if (initialRefs.has(`assets/${f}`)) {
      initialRaw += buf.length;
      initialGzip += gz;
    }
  } else if (f.endsWith('.css')) {
    totalCssRaw += buf.length;
    totalCssGzip += gzipSize(buf);
  }
}

const fmt = (n) => n.toLocaleString('en-US');
const row = (label, value, budget) => {
  const ok = value <= budget;
  console.log(
    `${ok ? '✓' : '✗'} ${label}: ${fmt(value)} / ميزانية ${fmt(budget)}${ok ? '' : ' — تجاوز!'}`,
  );
  if (!ok) process.exitCode = 1;
};

console.log('— حارس حجم الحزمة (فجوة 7) —');
console.log(
  `JS الأولي: ${initialRefs.size} ملفاً مرجعياً من index.html (خام ${fmt(initialRaw)})`,
);
row('JS الأولي (gzip)', initialGzip, BUDGETS.initialJsGzip);
console.log(`JS الكلي: خام ${fmt(totalJsRaw)}`);
row('JS الكلي (gzip)', totalJsGzip, BUDGETS.totalJsGzip);
row(`أكبر chunk منفرد (خام) — ${largest.name}`, largest.raw, BUDGETS.largestChunkRaw);
console.log(`CSS الكلي: خام ${fmt(totalCssRaw)}`);
row('CSS الكلي (gzip)', totalCssGzip, BUDGETS.totalCssGzip);

if (process.exitCode) {
  console.error(
    'كُسرت ميزانية الحزمة: راجع docs/PHASE2-T8-PERF-A11Y.md §١ قبل رفع أي ميزانية — الرفع قرار موثق لا إسكات.',
  );
} else {
  console.log('كل الميزانيات سليمة.');
}
