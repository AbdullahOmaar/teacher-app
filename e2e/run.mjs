#!/usr/bin/env node
/**
 * اختبارات E2E دخانية للتدفقات الحرجة (R1 — بند 3A-311).
 *
 * شبكة أمان آلية: سبعة تدفقات دخانية (دخول تجريبي، رئيسية+جرس، طلاب،
 * حضور، فواتير، بوابتان، دخول البوابات بالحساب) تعمل بـ Puppeteer على بناء معاينة محلي
 * (vite preview من نفس الكود) ضد Supabase الحي بحساب الديمو العام
 * (بيانات اعتماده عامة عمداً بقرار المالك — لا أسرار أخرى هنا).
 *
 * التشغيل: npm run test:e2e  (يبني أولاً ثم يشغّل هذا الملف)
 *
 * وضع الريلاي (E2E_RELAY): عندما توجد متغيرات بروكسي في البيئة
 * (HTTPS_PROXY) يُفعَّل تلقائياً — تُعترض طلبات المتصفح الخارجية
 * وتُمرَّر عبر Node fetch (يحترم بروكسي البيئة ومخزن شهادات النظام)،
 * لأن Chromium المجمّع لا يقرأ مخزن شهادات النظام في بيئات البروكسي
 * الموقّعة بشهادة وسيطة. في CI (لا بروكسي) يعمل المتصفح مباشرة.
 * فرض صريح: E2E_RELAY=1 / E2E_RELAY=0.
 *
 * سياسة الأخطاء: أخطاء الصفحة (pageerror) وأخطاء الكونسول الفادحة
 * (Uncaught/TypeError/ReferenceError) تُسقط الاختبار؛ فشل تحميل
 * الموارد يُسجَّل تحذيراً (في وضع الريلاي مصدره الريلاي نفسه غالباً).
 * عند أي فشل: لقطة شاشة في e2e/artifacts/<test-id>.png.
 */
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer';

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const PORT = Number(process.env.E2E_PORT || 4173);
const BASE = `http://127.0.0.1:${PORT}`;
const ARTIFACTS = path.join(ROOT, 'e2e', 'artifacts');
const RELAY =
  process.env.E2E_RELAY != null
    ? process.env.E2E_RELAY === '1'
    : Boolean(process.env.HTTPS_PROXY || process.env.https_proxy);
const NAV_TIMEOUT = 60_000;
const WAIT_TIMEOUT = 45_000;
// تسامح 04-attendance المسمّى: سلسلة (مجموعات ← توليد RPC ← قراءة حصص
// اليوم) قد تتعثر بردّ مقطوع في المنتصف (MR-D57) فلا تستقر القائمة ولا
// حالة الفراغ داخل 25ث. التطبيق صار يعيد محاولة التوليد (3 محاولات)،
// وهذا الانتظار يغطي أسوأ حالة استقرار — دون أي تخفيف للفحص نفسه:
// السيناريو ما زال يشترط ظهور قائمة الحصة أو حالة الفراغ المصممة.
const ATTENDANCE_WAIT_TIMEOUT = 90_000;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
}

/* ------------------------- بيانات الاختبار (OS-9969) -------------------------
 * كل سيناريو بيملك طالبه: بيتعمل قبل السيناريو وبيتشال بعد التشغيل، والحذف
 * بيتم من نفس الواجهة البرمجية اللي التطبيق بيستخدمها (PostgREST بجلسة
 * المالك التجريبي) — مش بمفتاح service-role، فبيشتغل في CI وبيحترم نفس RLS.
 *
 * ليه: سيناريو البوابتين كان بيشتغل على طلاب الديمو الثابتين، وكل طالب عنده
 * كلمة سر بيقفل مسار التوليد، فالتشغيل بيستهلك بياناته ويورّث فشله للتشغيل
 * اللي بعده. وأي فشل كان بيسيب أثر — والتشغيل اللي بعده بيقع لسبب مختلف.
 */
const TEST_PREFIX = 'zz-e2e-';
const RUN_ID = Math.random().toString(36).slice(2, 6);
const TEST_STUDENTS = {
  portals: { name: `${TEST_PREFIX}portals-${RUN_ID}`, guardian: `${TEST_PREFIX}guardian-portals-${RUN_ID}` },
  login: { name: `${TEST_PREFIX}login-${RUN_ID}`, guardian: `${TEST_PREFIX}guardian-login-${RUN_ID}` },
};
const TESTDATA = { url: null, anon: null, token: null, teacherId: null };

/** قيمة من البيئة (CI) أو من .env.local/.env (تشغيل محلي) */
function envValue(name) {
  if (process.env[name]) return process.env[name];
  for (const file of ['.env.local', '.env']) {
    const p = path.join(ROOT, file);
    if (!fs.existsSync(p)) continue;
    for (const line of fs.readFileSync(p, 'utf8').split('\n')) {
      const m = line.match(/^\s*([A-Za-z0-9_]+)\s*=\s*(.*?)\s*$/);
      if (m && m[1] === name) return m[2].replace(/^["']|["']$/g, '');
    }
  }
  return null;
}

function randomMobile() {
  let n = '010';
  for (let i = 0; i < 8; i++) n += Math.floor(Math.random() * 10);
  return n;
}

/** طلب واحد على PostgREST بجلسة المالك التجريبي */
async function sb(pathAndQuery, { method = 'GET', body, prefer } = {}) {
  const res = await fetch(`${TESTDATA.url}/rest/v1/${pathAndQuery}`, {
    method,
    headers: {
      apikey: TESTDATA.anon,
      Authorization: `Bearer ${TESTDATA.token}`,
      'Content-Type': 'application/json',
      ...(prefer ? { Prefer: prefer } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const txt = await res.text();
  if (!res.ok) throw new Error(`${method} ${pathAndQuery} → ${res.status} ${txt.slice(0, 200)}`);
  return txt ? JSON.parse(txt) : null;
}

/** يفتح جلسة الديمو في صفحة منفصلة ويقرأ توكنها (صفحة السيناريوهات تفضل نظيفة) */
async function initTestData(page) {
  TESTDATA.url = envValue('VITE_SUPABASE_URL');
  TESTDATA.anon = envValue('VITE_SUPABASE_ANON_KEY');
  assert(
    TESTDATA.url && TESTDATA.anon,
    'VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY مش موجودين في البيئة ولا في .env.local — مش هقدر أدير بيانات الاختبار',
  );
  await demoLogin(page);
  TESTDATA.token = await page.evaluate(() => {
    for (const k of Object.keys(localStorage)) {
      if (!k.startsWith('sb-') || !k.includes('auth-token')) continue;
      try {
        const v = JSON.parse(localStorage.getItem(k));
        return v?.access_token || v?.currentSession?.access_token || null;
      } catch {
        return null;
      }
    }
    return null;
  });
  assert(TESTDATA.token, 'مفيش جلسة Supabase في localStorage بعد الدخول التجريبي');
  const teachers = await sb('teachers?select=id&limit=1');
  assert(teachers && teachers.length, 'جلسة الديمو بلا مدرّس — مش هقدر أنشئ بيانات اختبار');
  TESTDATA.teacherId = teachers[0].id;
}

/** طالب اختبار جديد بعنوانه وولي أمره — بمعرّف فريد لكل تشغيل */
async function createTestStudent(kind) {
  const spec = TEST_STUDENTS[kind];
  const rows = await sb('students', {
    method: 'POST',
    prefer: 'return=representation',
    body: {
      teacher_id: TESTDATA.teacherId,
      name: spec.name,
      guardian_name: spec.guardian,
      guardian_phone: randomMobile(),
    },
  });
  assert(rows && rows[0] && rows[0].id, `فشل إنشاء طالب الاختبار ${spec.name}`);
  return rows[0];
}

/**
 * مسح بيانات الاختبار ثم التحقق بالقراءة إن صفر فاضل.
 *
 * وضعان، والفرق بينهم مقصود (تداخل التشغيلات):
 * - `scope: 'this-run'` (بعد التشغيل): بيمسح صفوف التشغيل الحالي بس —
 *   اسمها فيه RUN_ID — فالكنس ما بيلمسش تشغيل تاني شغال في نفس اللحظة.
 * - `scope: 'stale'` (قبل التشغيل): بيمسح البقايا الأقدم من
 *   STALE_MINUTES. تشغيل متوازي (CI + محلي، أو وكيلين) بيسيب صفوفه
 *   الجديدة في حالها؛ الكنس الأعمى كان بيمسح بيانات التشغيل التاني في
 *   نصّه (شوف OS-9969).
 */
const STALE_MINUTES = 10;

async function sweepTestData(label, { scope = 'stale' } = {}) {
  const thisRun = scope === 'this-run';
  const nameLike = encodeURIComponent(thisRun ? `${TEST_PREFIX}*${RUN_ID}*` : `${TEST_PREFIX}*`);
  const staleCut = encodeURIComponent(new Date(Date.now() - STALE_MINUTES * 60_000).toISOString());
  const createdFilter = thisRun ? '' : `&created_at=lt.${staleCut}`;
  const out = { students: 0, guardians: 0, remainingStudents: [], remainingGuardians: [] };
  const students =
    (await sb(`students?name=like.${nameLike}&select=id,name${createdFilter}`)) ?? [];
  for (const s of students) {
    try {
      await sb(`students?id=eq.${s.id}`, { method: 'DELETE' });
      out.students += 1;
    } catch (e) {
      console.error(`  ! فشل حذف طالب ${s.name}: ${e.message}`);
    }
  }
  const guardians =
    (await sb(`guardians?display_name=like.${nameLike}&select=id,display_name${createdFilter}`)) ?? [];
  for (const g of guardians) {
    try {
      await sb(`guardians?id=eq.${g.id}`, { method: 'DELETE' });
      out.guardians += 1;
    } catch (e) {
      console.error(`  ! فشل حذف ولي أمر ${g.display_name}: ${e.message}`);
    }
  }
  out.remainingStudents = (await sb(`students?name=like.${nameLike}&select=id,name`)) ?? [];
  out.remainingGuardians = (await sb(`guardians?display_name=like.${nameLike}&select=id,display_name`)) ?? [];
  console.log(
    `تنضيف (${label}): اتحذف ${out.students} طالب و${out.guardians} ولي أمر · فاضل ` +
      `${out.remainingStudents.length} طالب و${out.remainingGuardians.length} ولي أمر`,
  );
  return out;
}

/** فشل مُحقَن عمدًا — لإثبات إن التشغيل الساقط ما بيسيبش أثر (اختبار التنضيف نفسه) */
function injectFailure(testId) {
  if (process.env.E2E_INJECT_FAIL === testId)
    throw new Error(`فشل مُحقَن عمدًا (E2E_INJECT_FAIL=${testId}) — إثبات إن التنضيف بيمسح أثر التشغيل الساقط`);
}

/* ---------------------------------- ريلاي الطلبات ---------------------------------- */

async function enableRelay(page, stats) {
  await page.setRequestInterception(true);
  page.on('request', async (req) => {
    const url = req.url();
    if (
      url.startsWith(BASE) ||
      url.startsWith('data:') ||
      url.startsWith('blob:') ||
      url.startsWith('about:')
    ) {
      req.continue().catch(() => {});
      return;
    }
    const method = req.method();
    const attempt = async () => {
      const headers = { ...req.headers() };
      delete headers.host;
      const init = { method, headers, redirect: 'follow' };
      const pd = req.postData();
      if (pd && method !== 'GET' && method !== 'HEAD') init.body = pd;
      const res = await fetch(url, init);
      const buf = Buffer.from(await res.arrayBuffer());
      const out = {};
      res.headers.forEach((v, k) => {
        if (
          !['content-encoding', 'content-length', 'transfer-encoding', 'connection'].includes(
            k.toLowerCase(),
          )
        )
          out[k] = v;
      });
      await req.respond({ status: res.status, headers: out, body: buf });
    };
    try {
      await attempt();
    } catch {
      // إعادة واحدة للطلبات الآمنة (قراءة) ضد هزّات البروكسي العابرة
      if (method === 'GET' || method === 'HEAD') {
        await sleep(300);
        try {
          await attempt();
          return;
        } catch {
          /* fallthrough للإجهاض */
        }
      }
      stats.aborted += 1;
      req.abort().catch(() => {});
    }
  });
}

/* ---------------------------------- أدوات صفحات ---------------------------------- */

function watchPage(page) {
  const w = { pageErrors: [], consoleErrors: [] };
  page.on('pageerror', (e) => w.pageErrors.push(e.message));
  page.on('console', (m) => {
    if (m.type() === 'error') w.consoleErrors.push(m.text());
  });
  page.on('dialog', async (d) => {
    await d.accept().catch(() => {});
  });
  return w;
}

const FATAL_CONSOLE = /uncaught|TypeError|ReferenceError|SyntaxError/i;

function fatalErrors(w, from) {
  const errs = [];
  errs.push(...w.pageErrors.slice(from.pe).map((m) => `pageerror: ${m}`));
  errs.push(
    ...w.consoleErrors
      .slice(from.ce)
      .filter((t) => FATAL_CONSOLE.test(t))
      .map((t) => `console: ${t.slice(0, 200)}`),
  );
  return errs;
}

async function waitBodyText(page, text, timeout = WAIT_TIMEOUT) {
  await page.waitForFunction((t) => document.body && document.body.innerText.includes(t), {
    timeout,
  }, text);
}

async function bodyText(page) {
  return page.evaluate(() => (document.body ? document.body.innerText : ''));
}

/** ينقر أول عنصر (زر/رابط) يحتوي نصه على النص المعطى — نقرة حقيقية عبر Puppeteer. */
async function clickByText(page, text, { timeout = WAIT_TIMEOUT, selector = 'button, a' } = {}) {
  const handle = await page.waitForFunction(
    (t, sel) => {
      const els = [...document.querySelectorAll(sel)];
      return els.find((el) => el.innerText && el.innerText.includes(t) && !el.disabled) || null;
    },
    { timeout },
    text,
    selector,
  );
  const el = handle.asElement();
  assert(el, `لم يُعثر على عنصر قابل للنقر يحتوي: ${text}`);
  await el.scrollIntoView().catch(() => {});
  await waitElementStable(page, el);
  await el.click();
  return el;
}

/**
 * انتظار استقرار موضع العنصر قبل النقر: حركات الدخول (شيتات 3A-384
 * تنزلق 340ms) تجعل نقطة النقر متحركة فيفشل نقر Puppeteer الآلي
 * («not clickable») وإن كان العنصر سليماً للمستخدم البشري. ننتظر
 * ثبات المستطيل عبر قياسين متتاليين (بسقف ~ثانيتين ثم نتابع).
 */
async function waitElementStable(page, el) {
  await page
    .evaluate(async (target) => {
      let prev = target.getBoundingClientRect();
      for (let i = 0; i < 40; i++) {
        await new Promise((r) => setTimeout(r, 50));
        const cur = target.getBoundingClientRect();
        if (
          Math.abs(cur.top - prev.top) < 0.5 &&
          Math.abs(cur.left - prev.left) < 0.5 &&
          cur.width > 0
        )
          return;
        prev = cur;
      }
    }, el)
    .catch(() => {});
}

async function waitPathname(page, expected, timeout = WAIT_TIMEOUT) {
  await page.waitForFunction((p) => location.pathname === p, { timeout }, expected);
}

/* ---------------------------------- جلسة الديمو ---------------------------------- */

async function demoLogin(page) {
  await page.goto(BASE + '/login', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
  await clickByText(page, 'دخول تجريبي');
  await waitPathname(page, '/');
  await waitBodyText(page, 'طالب جديد');
  await sleep(1500);
}

async function ensureSession(page) {
  if (page.url().includes('/login') || page.url() === 'about:blank') {
    await demoLogin(page);
    return;
  }
  // إن طُردنا لصفحة الدخول بعد تنقّل، سجّل من جديد
  const onLogin = await page.evaluate(() => location.pathname === '/login').catch(() => false);
  if (onLogin) await demoLogin(page);
}

/* ---------------------------------- الاختبارات ---------------------------------- */

const shared = { studentHref: null, studentName: null };

const tests = [
  {
    id: '01-login-demo',
    title: 'الدخول التجريبي والوصول للرئيسية',
    async run(page) {
      await page.goto(BASE + '/login', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'دخول تجريبي');
      await clickByText(page, 'دخول تجريبي');
      await waitPathname(page, '/');
      await waitBodyText(page, 'طالب جديد');
      // مؤشرات الأداء تُجلب باستعلام لاحق للإجراءات السريعة — انتظار لا فحص فوري
      await waitBodyText(page, 'طالب نشط');
    },
  },
  {
    id: '02-home-notifications',
    title: 'بطاقات الرئيسية + فتح الجرس/الإشعارات',
    async run(page) {
      await ensureSession(page);
      await page.goto(BASE + '/', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'طالب نشط');
      const txt = await bodyText(page);
      for (const label of ['طالب جديد', 'المجموعات', 'الحضور', 'الفواتير'])
        assert(txt.includes(label), `إجراء سريع مفقود في الرئيسية: ${label}`);
      const bell = await page.$('button[aria-label="الإشعارات"]');
      assert(bell, 'زر الجرس (aria-label=الإشعارات) غير موجود');
      await bell.click();
      await waitPathname(page, '/notifications');
      await waitBodyText(page, 'الإشعارات');
    },
  },
  {
    id: '03-students',
    title: 'قائمة الطلاب + فتح ملف طالب',
    async run(page) {
      await ensureSession(page);
      await page.goto(BASE + '/students', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await page.waitForFunction(
        () => document.querySelectorAll('a[href^="/students/"]').length > 0,
        { timeout: WAIT_TIMEOUT },
      );
      const first = await page.evaluate(() => {
        const a = document.querySelector('a[href^="/students/"]');
        return { href: a.getAttribute('href'), name: (a.innerText || '').split('\n')[0].trim() };
      });
      assert(first.href, 'أول صف طالب بلا رابط');
      shared.studentHref = first.href;
      shared.studentName = first.name;
      await page.click(`a[href="${first.href}"]`);
      await waitPathname(page, first.href);
      if (first.name) await waitBodyText(page, first.name);
      await waitBodyText(page, 'رابط ولي الأمر');
    },
  },
  {
    id: '04-attendance',
    title: 'الحضور: اختيار جلسة/مجموعة وعرض قائمتها',
    async run(page) {
      await ensureSession(page);
      await page.goto(BASE + '/attendance', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      // قد لا توجد حصص اليوم: تقدّم يوماً بيوم (حتى ٧ أيام) عبر مدخل التاريخ
      // الحالة الصحيحة الوحيدة للفحص: جلسة مجموعتها فيها طلاب فعلًا.
      // أي جلسة بصفر طلاب نمرّ عليها لازم تتحقق: كارت الجلسة + عدّاد 0/0 + حالة فراغ مفهومة.
      const EMPTY_GROUP_TEXT = 'لا يوجد طلاب نشطون مسجلون';
      let found = false;
      let emptyGroupsVerified = 0;
      for (let offset = 0; offset <= 7 && !found; offset++) {
        if (offset > 0) {
          const d = new Date();
          d.setDate(d.getDate() + offset);
          const iso = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
          await page.evaluate((v) => {
            const input = document.querySelector('input[type="date"]');
            if (!input) return;
            const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
            setter.call(input, v);
            input.dispatchEvent(new Event('input', { bubbles: true }));
            input.dispatchEvent(new Event('change', { bubbles: true }));
          }, iso);
        }
        try {
          await page.waitForFunction(
            (emptyText) => {
              const chips = document.querySelectorAll('.chip-row-fade button').length;
              const body = document.body ? document.body.innerText : '';
              return chips > 0 || body.includes('لا توجد حصص في اليوم ده') || body.includes(emptyText);
            },
            { timeout: ATTENDANCE_WAIT_TIMEOUT },
            EMPTY_GROUP_TEXT,
          );
        } catch {
          /* جرّب اليوم التالي */
        }
        const chipCount = await page.evaluate(() => document.querySelectorAll('.chip-row-fade button').length);
        for (let c = 0; c < chipCount && !found; c++) {
          await page.evaluate((i) => {
            const b = document.querySelectorAll('.chip-row-fade button')[i];
            if (b) b.click();
          }, c);
          await sleep(1800);
          const st = await page.evaluate((emptyText) => ({
            roster: [...document.querySelectorAll('button')].filter((b) => b.innerText.trim() === 'حاضر').length,
            progress: /\d+\s*\/\s*\d+/.test(document.body.innerText),
            emptyGroup: document.body.innerText.includes(emptyText),
          }), EMPTY_GROUP_TEXT);
          if (st.roster > 0) {
            found = true;
            break;
          }
          if (st.emptyGroup) {
            assert(st.progress, 'جلسة بصفر طلاب بلا عدّاد تقدّم (0/0) — الحالة غير مفهومة');
            emptyGroupsVerified++;
          }
        }
      }
      assert(found, 'الداتا ناقصة — مفيش جلسة بمجموعة فيها طلاب في ٧ أيام');
      if (emptyGroupsVerified > 0) {
        console.log(`  ↳ اتحققت ${emptyGroupsVerified} جلسة بصفر طلاب: كارت الجلسة + عدّاد 0/0 + حالة فراغ مفهومة`);
      }
      // الفحص الحقيقي على الجلسة اللي فيها طلاب
      const check = await page.evaluate(() => ({
        roster: [...document.querySelectorAll('button')].filter((b) => b.innerText.trim() === 'حاضر').length,
        progress: /\d+\s*\/\s*\d+/.test(document.body.innerText),
      }));
      assert(check.roster > 0, 'قائمة الجلسة المختارة فارغة (لا أزرار حضور)');
      assert(check.progress, 'عدّاد تقدّم الجلسة (done/total) غير ظاهر');
    },
  },
  {
    id: '05-invoices',
    title: 'قائمة الفواتير + فتح تفاصيل فاتورة',
    async run(page) {
      await ensureSession(page);
      await page.goto(BASE + '/invoices', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await page.waitForFunction(
        () => document.querySelectorAll('a[href^="/invoices/"]').length > 0,
        { timeout: WAIT_TIMEOUT },
      );
      const href = await page.evaluate(
        () => document.querySelector('a[href^="/invoices/"]').getAttribute('href'),
      );
      await page.click(`a[href="${href}"]`);
      await waitPathname(page, href);
      await page.waitForFunction(
        () =>
          document.body &&
          (document.body.innerText.includes('إيصال') || /20\d\d-\d+/.test(document.body.innerText)),
        { timeout: WAIT_TIMEOUT },
      );
    },
  },
  {
    id: '06-portals',
    title: 'بوابة ولي الأمر + بوابة الطالب (توليد/زيارة/إبطال)',
    async run(page, ctx) {
      await ensureSession(page);
      // (OS-9969) طالب السيناريو ملكه هو: بيتعمل هنا، وبيتشال في تنضيف
      // التشغيل — مش طالب من بيانات الديمو الثابتة.
      const student = await createTestStudent('portals');
      injectFailure('06-portals');
      await page.goto(BASE + `/students/${student.id}`, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'رابط ولي الأمر');

      const parentRes = await portalFlow(page, ctx, {
        tile: 'رابط ولي الأمر',
        generateTexts: ['توليد رابط ولي الأمر', 'توليد رابط جديد إضافي'],
        linkRe: /https?:\/\/\S+\/portal\?\S+/i,
        studentName: student.name,
        allowDisabled: false,
      });
      assert(parentRes === 'done', `بوابة ولي الأمر ما كملتش (${parentRes})`);

      await page.goto(BASE + `/students/${student.id}`, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'رابط بوابة الطالب');
      const studentRes = await portalFlow(page, ctx, {
        tile: 'رابط بوابة الطالب',
        generateTexts: ['توليد رابط بوابة الطالب', 'توليد رابط جديد إضافي'],
        linkRe: /https?:\/\/\S+\/student-portal\?\S+/i,
        studentName: student.name,
        allowDisabled: false,
      });
      assert(studentRes === 'done', `بوابة الطالب ما كملتش (${studentRes})`);
    },
  },
  {
    id: '07-portal-login',
    title: 'دخول البوابات بالحساب (تعيين كلمة سر + دخول حقيقي) — 3A-385',
    async run(page, ctx) {
      await ensureSession(page);
      // (OS-9969) طالبه هو — مستقل تماماً عن 06 وعن بيانات الديمو.
      const student = await createTestStudent('login');
      injectFailure('07-portal-login');
      // كلمة سر عشوائية لكل تشغيل — لا تُطبع ولا تُحفظ في أي مكان
      const pw = 'E2e-' + Math.random().toString(36).slice(2, 10) + '9';
      await page.goto(BASE + `/students/${student.id}`, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'رابط ولي الأمر');

      // (OS-9969) اللي بيفتح حقل «كلمة السر» هو وجود ولي أمر مربوط بالطالب
      // — مش الترتيب النصي في الشيت. على طالب جديد كتلة الحساب بتقول «ولّد
      // رابط البوابة الأول»، وأول ما رابط ولي الأمر يتولّد (وهو اللي بيربط
      // الولي) نفس الشيت المفتوح بيرسم الحقل. مقاس بالنقر على طالب اختبار
      // نضيف: ظهر خلال ~٢ ثانية من التوليد، وبلا إعادة فتح للشيت.
      await openPortalSheet(page, 'رابط ولي الأمر');
      if (!(await passwordFieldReady(page))) {
        await clickByText(page, 'توليد رابط ولي الأمر');
        await waitPasswordField(page, 'شيت ولي الأمر بعد توليد الرابط');
      }
      const guardianUsername = await fillPortalPassword(page, pw, 'ولي الأمر');

      // بوابة الطالب: الحقل موجود من أول فتح (الهدف هو الطالب نفسه)
      await openPortalSheet(page, 'رابط بوابة الطالب');
      const studentUsername = await fillPortalPassword(page, pw, 'بوابة الطالب');

      // الدخول الحقيقي بالحسابين في سياق مجهول (بلا جلسة مدرّس)
      const anon = await ctx.browser.createBrowserContext();
      try {
        const p2 = await anon.newPage();
        await p2.setViewport({ width: 390, height: 844, hasTouch: true, isMobile: true });
        if (RELAY) await enableRelay(p2, ctx.relayStats);
        const w2 = watchPage(p2);
        await portalLoginVisit(p2, '/portal', guardianUsername, pw, student.name);
        await portalLoginVisit(p2, '/student-portal', studentUsername, pw, student.name);
        assert(w2.pageErrors.length === 0, `أخطاء صفحة أثناء دخول البوابات: ${w2.pageErrors[0]}`);
      } finally {
        await anon.close().catch(() => {});
      }
    },
  },
  {
    id: '08-assistant',
    title: 'المساعد الذكي: الصفحة تفتح وتعرض حالتها الصادقة — T6',
    async run(page) {
      await ensureSession(page);
      await page.goto(BASE + '/assistant', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'المساعد الذكي');
      // الحالة الصادقة واحدة من المعروفة (حسب علم المنصة ومفتاح الديمو
      // وقت التشغيل): مطفأ من المنصة / بلا مفتاح / الوضع الحتمي المفعّل
      // (3A-924 — يعمل بلا مفتاح) / جاهز بإدخال مفتوح /
      // خطأ اتصال صريح — أيٌّ منها يثبت أن السلسلة تعمل طرفاً لطرف
      // بلا شاشة فارغة صامتة.
      await page.waitForFunction(
        () =>
          document.body.innerText.includes('المساعد مطفأ حالياً') ||
          document.body.innerText.includes('لسه ما أضفتش مفتاح مزوّد') ||
          document.body.innerText.includes('الوضع الحتمي') ||
          document.body.innerText.includes('اكتب طلبك هنا') ||
          document.body.innerText.includes('حصلت مشكلة'),
        { timeout: WAIT_TIMEOUT },
      );
    },
  },
];

/**
 * تدفق بوابة كامل: فتح الشيت ← توليد الرابط ← زيارته في سياق مجهول
 * والتحقق من الهوية ← إبطال الرابط من الشيت (تنظيف).
 * يرجع 'done' أو 'disabled' (زر التوليد معطّل — مسموح لولي الأمر فقط).
 */
async function portalFlow(page, ctx, { tile, generateTexts, linkRe, studentName, allowDisabled }) {
  await clickByText(page, tile);
  // (D2) حساب بوابة قائم بكلمة سر بيستبدل منطقة التوليد بشرح مصمم. الشيت
  // بيرسم التوليد الأول ثم يستبدله بعد ما بيانات الحسابات توصل، فالنقر على
  // العقدة القديمة بيفشل بـ «Node is detached from document». بنقرا حالة
  // الحوار نفسه (مش الصفحة كلها) ونستنى ثباتها قبل ما نلمس أي عقدة.
  const pwSrc = '(ولي الأمر|الطالب) عنده كلمة سر دخول';
  const readState = () =>
    page
      .evaluate((pwS) => {
        const dlg = document.querySelector('[role="dialog"]');
        if (!dlg) return 'none';
        if (new RegExp(pwS).test(dlg.innerText || '')) return 'password';
        const gen = [...dlg.querySelectorAll('button')].find((b) =>
          /توليد رابط|إعادة توليد رابط/.test(b.innerText || ''),
        );
        return gen ? 'generate' : 'loading';
      }, pwSrc)
      .catch(() => 'none');
  let state = 'none';
  for (let i = 0; i < 10; i++) {
    state = await readState();
    if (state === 'password') break;
    if (state === 'generate') {
      // ثبات: نفس الحالة بعد مهلة = الشيت استقر (الحسابات وصلت أو فشلت)
      await sleep(1200);
      const again = await readState();
      if (again === 'generate') break;
      state = again;
      if (state === 'password') break;
      continue;
    }
    await sleep(400);
  }
  assert(state !== 'none', `شيت ${tile} لم يُفتح`);
  assert(state !== 'loading', `شيت ${tile} لم يستقر (لا زر توليد ولا كتلة كلمة سر)`);
  if (state === 'password') {
    await page.keyboard.press('Escape');
    await sleep(600);
    return 'password';
  }
  const genBtn = await page
    .evaluateHandle(() => {
      const dlg = document.querySelector('[role="dialog"]');
      const gen = dlg
        ? [...dlg.querySelectorAll('button')].find((b) => /توليد رابط|إعادة توليد رابط/.test(b.innerText || ''))
        : null;
      return gen || null;
    })
    .then((h) => h.asElement());
  assert(genBtn, `زر توليد الرابط لم يظهر في شيت: ${tile}`);
  const disabled = await page.evaluate((el) => el.disabled, genBtn).catch(() => null);
  if (disabled === null) {
    await page.keyboard.press('Escape');
    await sleep(600);
    return (await readState()) === 'password' ? 'password' : 'disabled';
  }
  if (disabled) {
    await page.keyboard.press('Escape');
    await sleep(600);
    if (allowDisabled) return 'disabled';
    throw new Error(`زر توليد الرابط معطّل في: ${tile}`);
  }
  await waitElementStable(page, genBtn);
  try {
    await genBtn.click();
  } catch (e) {
    await page.keyboard.press('Escape');
    await sleep(600);
    const now = await readState();
    if (now === 'password') return 'password';
    throw e;
  }
  // الرابط الجديد يظهر نصاً داخل الشيت
  const marker = linkRe.source.includes('student-portal') ? '/student-portal?' : '/portal?';
  const link = await page
    .waitForFunction(
      (mk) => {
        // textContent الخام لا فواصل بصرية فيه (عكس innerText الذي يلتف
        // مع التفاف السطر) — خلية الرابط تحتوي الرابط وحده نصاً كاملاً
        const divs = [...document.querySelectorAll('div')];
        for (const d of divs) {
          const t = (d.textContent || '').trim();
          if (t.length < 300 && /^https?:\/\//.test(t) && t.includes(mk)) return t;
        }
        return null;
      },
      { timeout: WAIT_TIMEOUT },
      marker,
    )
    .then((h) => h.jsonValue());
  assert(link && linkRe.test(link), `الرابط المولّد لا يطابق النمط المتوقع: ${link}`);
  const url = link.startsWith('http') ? link : BASE + link;
  // زيارة البوابة في سياق مجهول (بلا جلسة مدرّس)
  const anon = await ctx.browser.createBrowserContext();
  try {
    const p2 = await anon.newPage();
    await p2.setViewport({ width: 390, height: 844, hasTouch: true, isMobile: true });
    if (RELAY) await enableRelay(p2, ctx.relayStats);
    const w2 = watchPage(p2);
    await p2.goto(url, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
    await p2.waitForFunction(
      (name) =>
        document.body &&
        document.body.innerText.length > 80 &&
        (document.body.innerText.includes(name) || document.body.innerText.includes('مدرس تجريبي')),
      { timeout: WAIT_TIMEOUT },
      studentName || '',
    );
    const ptxt = await p2.evaluate(() => document.body.innerText);
    // نص الصفحة داخل رسالة الفشل: الرسالة القديمة كانت بتقول «خطأ رابط غير
    // صالح» وخلاص، والحقيقة إن أي خطأ غير معروف (شبكة/5xx) بيرسم نفس العنوان
    // (portalErrorInfo في src/features/portal/api.ts) — فالنص هو اللي يفرّق
    // بين رابط ميت فعلًا وفشل عابر. التوكن نفسه مايتطبعش.
    assert(
      !/غير صالح|انتهت صلاحية الرابط|رابط غير صحيح/.test(ptxt),
      `البوابة عرضت خطأ رابط غير صالح — نص الصفحة: ${JSON.stringify(ptxt.slice(0, 400))}`,
    );
    assert(w2.pageErrors.length === 0, `أخطاء صفحة داخل البوابة: ${w2.pageErrors[0]}`);
  } finally {
    await anon.close().catch(() => {});
  }
  // التنظيف: إبطال الرابط النشط من نفس الشيت (حوار التأكيد يُقبل تلقائياً)
  await clickByText(page, 'إلغاء الرابط');
  await page
    .waitForFunction(() => document.body.innerText.includes('ملغي'), { timeout: 20_000 })
    .catch(() => {});
  const after = await bodyText(page);
  assert(after.includes('ملغي'), 'لم يظهر تأكيد إبطال الرابط (حالة «ملغي») في الشيت');
  await page.keyboard.press('Escape');
  await sleep(600);
  return 'done';
}

/** زيارة بوابة بلا أي اعتماد ثم الدخول بالحساب والتحقق من فتح العرض */
async function portalLoginVisit(p2, path, username, pw, studentName) {
  await p2.goto(BASE + path, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
  await p2
    .waitForFunction(() => document.body && document.body.innerText.includes('الدخول بحسابك'), {
      timeout: WAIT_TIMEOUT,
    })
    .catch(async () => {
      throw new Error(
        `صفحة ${path} ما عرضتش نموذج «الدخول بحسابك» — نص الصفحة: ${JSON.stringify((await bodyText(p2)).slice(0, 300))}`,
      );
    });
  await p2.type('input[autocomplete="username"]', username);
  await p2.type('input[autocomplete="current-password"]', pw);
  await clickByText(p2, 'دخول');
  await p2
    .waitForFunction(
      (name) =>
        document.body &&
        document.body.innerText.includes(name) &&
        document.body.innerText.includes('حسابك'),
      { timeout: WAIT_TIMEOUT },
      studentName || '',
    )
    .catch(async () => {
      throw new Error(
        `الدخول بالحساب في ${path} ما فتحش العرض — نص الصفحة: ${JSON.stringify((await bodyText(p2)).slice(0, 400))}`,
      );
    });
}

/** فتح شيت البوابة من ملف الطالب (يقفل أي شيت مفتوح قبله) */
async function openPortalSheet(page, tile) {
  const open = await page.evaluate(() => Boolean(document.querySelector('[role="dialog"]'))).catch(() => false);
  if (open) {
    await page.keyboard.press('Escape');
    await sleep(600);
  }
  await clickByText(page, tile);
  await waitBodyText(page, 'حساب الدخول');
}

/** حقل «كلمة السر» جوه كتلة «حساب الدخول» — موجود ومتصل فعلاً */
function passwordFieldReady(page) {
  return page.evaluate(() => {
    const labels = [...document.querySelectorAll('[role="dialog"] label')];
    const lab = labels.find((l) => (l.textContent || '').includes('كلمة السر'));
    return Boolean(lab && lab.querySelector('input'));
  });
}

/**
 * انتظار حقل «كلمة السر» في الشيت المفتوح. الرسالة عند الفشل بتحمل نص
 * الشيت — علشان لو الحقل ما ظهرش يبان السبب (شرح «ولّد رابط البوابة
 * الأول» أو شيت لسه بيحمّل) بدل رسالة عامة.
 */
async function waitPasswordField(page, where, timeout = WAIT_TIMEOUT) {
  try {
    await page.waitForFunction(
      () => {
        const labels = [...document.querySelectorAll('[role="dialog"] label')];
        const lab = labels.find((l) => (l.textContent || '').includes('كلمة السر'));
        return Boolean(lab && lab.querySelector('input'));
      },
      { timeout },
    );
  } catch {
    const txt = await page
      .evaluate(() => {
        const d = document.querySelector('[role="dialog"]');
        return d ? (d.innerText || '').slice(0, 400) : '(مفيش شيت مفتوح)';
      })
      .catch(() => '(تعذّر قراءة الشيت)');
    throw new Error(`حقل «كلمة السر» ما ظهرش في ${where} — نص الشيت: ${JSON.stringify(txt)}`);
  }
}

/**
 * تعيين كلمة سر حساب بوابة في الشيت المفتوح (3A-385): يكتب كلمة السر في
 * حقلها، يحفظ، ويقرأ اسم الدخول المشتق خادمياً من صندوق «كلمة السر جاهزة».
 */
async function fillPortalPassword(page, pw, who) {
  await waitPasswordField(page, `شيت ${who}`);
  // تركيز الحقل ثم الكتابة بلوحة المفاتيح — نقر Puppeteer المباشر على عقدة
  // قد تُستبدل بإعادة رسم الشيت يفشل بـ «not clickable».
  const focused = await page.evaluate(() => {
    const labels = [...document.querySelectorAll('[role="dialog"] label')];
    const lab = labels.find((l) => (l.textContent || '').includes('كلمة السر'));
    const inp = lab ? lab.querySelector('input') : null;
    if (!inp) return false;
    inp.scrollIntoView({ block: 'center' });
    inp.focus();
    return true;
  });
  assert(focused, `حقل كلمة السر مش موجود في شيت ${who}`);
  await page.keyboard.type(pw);
  await clickByText(page, 'تعيين كلمة السر').catch(() => clickByText(page, 'إعادة تعيين كلمة السر'));
  await waitBodyText(page, 'كلمة السر جاهزة');
  // اسم الدخول من عنصر العرض نفسه (span dir="ltr") — قراءة textContent الخام
  // بتربط الكود بالنص اللي بعده (زرار واتساب) فترجع «E5DND2A4ابعت» بدل الكود
  const username = await page.evaluate(() => {
    const dlg = document.querySelector('[role="dialog"]');
    if (!dlg) return null;
    // لازم نبدأ بالنص «اسم الدخول» نفسه: شرح الكتلة فيه «باسم الدخول
    // وكلمة السر» — وده كان بيرجّع سطر الشرح (بلا span) بدل سطر الاسم
    const line = [...dlg.querySelectorAll('p')].find(
      (el) => (el.textContent || '').trim().startsWith('اسم الدخول') && el.querySelector('span[dir="ltr"]'),
    );
    const span = line ? line.querySelector('span[dir="ltr"]') : null;
    const v = (span ? span.textContent || '' : '').trim();
    return v || null;
  });
  if (!username && process.env.E2E_DEBUG) {
    const dbg = await page.evaluate(() => {
      const dlg = document.querySelector('[role="dialog"]');
      return {
        dialogs: document.querySelectorAll('[role="dialog"]').length,
        ps: dlg ? [...dlg.querySelectorAll('p')].map((el) => (el.textContent || '').slice(0, 60)) : null,
        tail: dlg ? (dlg.innerText || '').slice(-300) : null,
      };
    });
    console.log('DEBUG username', JSON.stringify(dbg));
  }
  assert(username, `اسم الدخول ما ظهرش بعد الحفظ في شيت ${who}`);
  await page.keyboard.press('Escape');
  await sleep(600);
  return username;
}

/* ---------------------------------- التشغيل ---------------------------------- */

async function startPreview() {
  const child = spawn(
    process.execPath,
    [path.join(ROOT, 'node_modules', 'vite', 'bin', 'vite.js'), 'preview', '--port', String(PORT), '--strictPort', '--host', '127.0.0.1'],
    { cwd: ROOT, stdio: 'pipe' },
  );
  let out = '';
  child.stdout.on('data', (d) => (out += d));
  child.stderr.on('data', (d) => (out += d));
  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline) {
    if (child.exitCode != null) throw new Error(`خادم المعاينة خرج مبكراً:\n${out}`);
    try {
      const r = await fetch(BASE + '/');
      if (r.ok) return child;
    } catch {
      /* لم يجهز بعد */
    }
    await sleep(500);
  }
  child.kill('SIGTERM');
  throw new Error('خادم المعاينة لم يجهز خلال ٣٠ ثانية');
}

async function main() {
  fs.mkdirSync(ARTIFACTS, { recursive: true });
  console.log(`E2E smoke — base=${BASE} relay=${RELAY ? 'on' : 'off'}`);
  const preview = await startPreview();
  const relayStats = { aborted: 0 };
  let browser;
  const results = [];
  let cleanupFailed = false;
  try {
    browser = await puppeteer.launch({
      headless: 'new',
      args: ['--no-sandbox', '--disable-setuid-sandbox'],
    });
    // جلسة بيانات الاختبار في سياق متصفح منفصل: localStorage مشترك بين
    // صفحات نفس السياق، فلو دخلنا الديمو في سياق السيناريوهات هنسيبها
    // مسجّلة الدخول وتبدأ من '/' بدل /login
    const dataCtx = await browser.createBrowserContext();
    const dataPage = await dataCtx.newPage();
    try {
      await initTestData(dataPage);
    } finally {
      await dataCtx.close().catch(() => {});
    }
    // قبل أي سيناريو: بقايا تشغيل سابق (تغطية الحالة اللي العملية اتقتلت فيها)
    await sweepTestData('قبل التشغيل — بقايا أقدم من ١٠ دقايق');

    const page = await browser.newPage();
    await page.setViewport({ width: 390, height: 844, hasTouch: true, isMobile: true });
    const watcher = watchPage(page);
    if (RELAY) await enableRelay(page, relayStats);
    const ctx = { browser, relayStats };
    // تشغيل مجموعة جزئية محلياً: E2E_ONLY=06-portals,07-portal-login (فارغ = الكل)
    const ONLY = (process.env.E2E_ONLY || '')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
    for (const t of tests.filter((x) => !ONLY.length || ONLY.includes(x.id))) {
      const from = { pe: watcher.pageErrors.length, ce: watcher.consoleErrors.length };
      const started = Date.now();
      try {
        await t.run(page, ctx);
        const fatal = fatalErrors(watcher, from);
        assert(fatal.length === 0, `أخطاء فادحة أثناء الاختبار: ${fatal[0]}`);
        results.push({ id: t.id, title: t.title, ok: true, ms: Date.now() - started });
        console.log(`✓ ${t.id} — ${t.title} (${Math.round((Date.now() - started) / 1000)}s)`);
      } catch (e) {
        const shot = path.join(ARTIFACTS, `${t.id}.png`);
        await page.screenshot({ path: shot, fullPage: false }).catch(() => {});
        results.push({ id: t.id, title: t.title, ok: false, ms: Date.now() - started, error: e.message });
        console.log(`✗ ${t.id} — ${t.title}: ${e.message} [لقطة: e2e/artifacts/${t.id}.png]`);
        if (process.env.E2E_DEBUG) console.log('STACK', e.stack, 'URL', page.url());
      }
    }
  } finally {
    if (browser) await browser.close().catch(() => {});
    preview.kill('SIGTERM');
    // التنضيف بعد التشغيل بلا متصفح — بيكمل حتى لو المتصفح وقع أو اتقتل
    try {
      const after = await sweepTestData('بعد التشغيل — صفوف التشغيل ده', { scope: 'this-run' });
      const left = [...after.remainingStudents, ...after.remainingGuardians];
      if (left.length) {
        cleanupFailed = true;
        console.error(`✗ التنضيف فشل — بيانات اختبار لسه على الديمو: ${JSON.stringify(left)}`);
      }
    } catch (e) {
      cleanupFailed = true;
      console.error(`✗ التنضيف فشل: ${e.message}`);
    }
  }
  const failed = results.filter((r) => !r.ok);
  console.log(
    `\nالنتيجة: ${results.length - failed.length}/${results.length} ناجح` +
      (relayStats.aborted ? ` — طلبات ريلاي مُجهضة بعد إعادة المحاولة: ${relayStats.aborted} (تحذير)` : '') +
      (cleanupFailed ? ' — وبيانات اختبار لسه على الديمو' : ''),
  );
  if (failed.length) process.exit(1);
  if (cleanupFailed) process.exit(2);
}

main().catch((e) => {
  console.error('E2E runner failed:', e.message);
  process.exit(1);
});
