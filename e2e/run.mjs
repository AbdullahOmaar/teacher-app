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
 *
 * أكواد الخروج (عقد ثابت — يتقرأ في CI وفي أي سكربت بيغلّف التشغيل):
 *   0  نجاح: كل السيناريوهات عدّت، والتنضيف تحقق إن مفيش أثر متبقي.
 *   1  سيناريو سقط (أو الهارنس نفسه سقط قبل/خارج السيناريوهات — رسالة
 *      «E2E runner failed» بتفرّق الحالة دي).
 *   2  التنضيف نفسه فشل أو التحقق بعد التنضيف لقى أثر متبقي.
 * الأولوية عند تحقق الشرطين معاً: 2 قبل 1 — فشل التنضيف أخطر وأخص،
 * والسيناريو الساقط بيبان في السجل على أي حال.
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
// (OS-9969) سقف كلي لبحث الحضور عن يوم فيه جلسة فيها طلاب: ٦٠٠ ثانية.
// الرقم المرجعي المسجَّل: ٢٧٢ ثانية (تشغيل CI الأحمر 2026-12-11) و٢٧٣
// ثانية محلياً — يعني كنا على حد المهلة. السقف هنا **كلي** عن قصد: رفع
// مهلة اليوم الواحد لـ٦٠٠ كان هيخلي يوم واحد معلّق ياكل الميزانية كلها.
// لو السقف خلص: خطأ صريح بيقول الأيام اللي اتجربت، مش مهلة صامتة.
const ATTENDANCE_BUDGET_MS = 600_000;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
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

const shared = { studentHref: null, studentName: null, portalTest: null, loginTest: null };

/* ------------------- طالب اختبار البوابات — بيانات الاختبار ملكه -------------------
   (OS-9969) 06-portals كان بيسحب طالب من بركة الديمو، و07-portal-login بيعيّن له
   كلمة سر بوابة فيقفل عليه التوليد نهائياً — فالبركة فضلت ٦ طلاب وخلصت وبقى
   الـsmoke أحمر على main. من هنا الاختبار بيملك بياناته: طالب واحد بمعرّف ثابت
   يتعمل في أول التشغيل ويتمسح في الآخر. ولو المسح فشل، التشغيل اللي بعده بينضّف
   وينشئ من جديد — يعني مستحيل يعلّق. */
// (OS-9969) المعرّف والموبايل فريدين لكل تشغيل: تشغيلان متوازيان (CI على
// الفرع + تشغيل محلي، أو وكيلين) كانوا بيتشاركوا نفس الاسم ونفس موبايل
// ولي الأمر — فكنس أحدهما بيمسح بيانات التاني في نصّه (طالب/ولي أمر
// يختفي فيسقط دخول البوابة بـ«بيانات الدخول غير صحيحة»، وحساب البوابة
// الواحد بيتعارك عليه الاتنين لأن اسم الدخول هو الموبايل).
const RUN_STAMP = Date.now();
const RUN_ID = RUN_STAMP.toString(36);
/** بقايا أقدم من كده بتتكنس قبل التشغيل — الأحدث ممكن تكون لتشغيل شغّال */
const STALE_MS = 10 * 60_000;
const PORTAL_TEST_NAME = `zz-e2e-${RUN_ID}-portals`;
const PORTAL_TEST_GUARDIAN = `010${String(RUN_STAMP % 100000000).padStart(8, '0')}`;
const LOGIN_TEST_NAME = `zz-e2e-${RUN_ID}-login`;
const LOGIN_TEST_GUARDIAN = `010${String((RUN_STAMP + 7) % 100000000).padStart(8, '0')}`;

async function listStudentRows(page) {
  await page.goto(BASE + '/students', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
  await page.waitForFunction(() => document.querySelectorAll('a[href^="/students/"]').length > 0, {
    timeout: WAIT_TIMEOUT,
  });
  return page.evaluate(() =>
    [...document.querySelectorAll('a[href^="/students/"]')].map((a) => ({
      href: a.getAttribute('href'),
      name: (a.innerText || '').split('\n')[0].trim(),
    })),
  );
}

/** حذف طالب من صفحته — بيرجع false لو الحذف مش متاح (عليه فواتير/دفعات). */
async function deleteStudentAtHref(page, href) {
  await page.goto(BASE + href, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
  // (OS-9969) صفحة الطالب بترسم بعد ما بياناتها توصل — الاستعلام الفوري
  // كان بيلاقي صفحة بلا أزرار خالص، فالحذف كان بيرجع false دايماً.
  await page
    .waitForFunction(
      () =>
        [...document.querySelectorAll('button')].some((b) =>
          (b.innerText || '').includes('حذف الطالب نهائياً'),
        ),
      { timeout: 30_000 },
    )
    .catch(() => {});
  // زرار الحذف في «منطقة الخطر» أسفل الصفحة — نقر DOM على الظاهر بس،
  // لأن نقر الإحداثيات على عنصر تحت الطيّة بيفشل بـ«not clickable»
  const clickedDelete = await page.evaluate(() => {
    const b = [...document.querySelectorAll('button')].find(
      (x) => (x.innerText || '').includes('حذف الطالب نهائياً') && x.offsetParent !== null && !x.disabled,
    );
    if (!b) return false;
    b.scrollIntoView({ block: 'center' });
    b.click();
    return true;
  });
  if (!clickedDelete) {
    return false;
  }
  const confirmed = await page
    .waitForFunction(
      () =>
        [...document.querySelectorAll('button')].find(
          (x) => (x.innerText || '').includes('نعم، احذف نهائياً') && x.offsetParent !== null,
        ) || null,
      { timeout: 20_000 },
    )
    .then(async (h) => {
      const el = h.asElement();
      await el.evaluate((b) => b.click());
      return true;
    })
    .catch(() => false);
  if (!confirmed) {
    return false;
  }
  // تأكيد فعلي: الطالب اختفى من القائمة (مش بس «النقرة رجعت»)
  const gone = await page
    .waitForFunction(
      () => !location.pathname.startsWith('/students/') || document.body.innerText.includes('تم الحذف'),
      { timeout: 20_000 },
    )
    .then(() => true)
    .catch(() => false);
  return gone;
}

async function cleanupTestStudents(page, baseName) {
  const rows = await listStudentRows(page).catch(() => []);
  const mine = rows.filter((r) => r.name.startsWith(baseName));
  for (const r of mine) {
    const ok = await deleteStudentAtHref(page, r.href).catch(() => false);
  }
  return mine.length;
}

/**
 * (OS-9969) شكل اسم الـfixture اللي الهارنس بيملكه — وبس:
 *   zz-e2e-<طابع base36>-<حاجة>
 * أي اسم تاني (حتى لو بيبدأ بـzz-e2e-) مش بتاعنا: بيتساب وما بيتمسحش.
 * الكنس بالبادئة كان بيمسح `zz-e2e-demo` مثلاً — مش من الهارنس.
 */
const FIXTURE_RE = /^zz-e2e-([0-9a-z]{6,12})-[a-z0-9-]+$/;
function runStampOf(name) {
  const m = FIXTURE_RE.exec(name || '');
  if (!m) return null;
  const t = parseInt(m[1], 36);
  return Number.isFinite(t) && t > 0 ? t : null;
}

/**
 * كنس البقايا القديمة بس (أقدم من STALE_MS) — التشغيل الشغّال دلوقتي مش
 * بيتبهدل. الأسماء القديمة بلا طابع (zz-e2e-portals / zz-e2e-login من
 * النسخة الأولى) بتتحسب بقايا هي كمان.
 */
async function sweepStaleTestStudents(page) {
  const cutoff = Date.now() - STALE_MS;
  const isStale = (name) => {
    const t = runStampOf(name);
    return t !== null && t < cutoff;
  };
  const rows = await listStudentRows(page).catch(() => []);
  // كل اللي شبه اسم الهارنس — والباقي بيتبلّغ صريح إنه اتساب
  const ours = rows.filter((r) => (r.name || '').startsWith('zz-e2e-'));
  const skipped = ours.filter((r) => runStampOf(r.name) === null);
  if (skipped.length) {
    console.log(
      `اتساب (اسمه مش من شكل الهارنس zz-e2e-<طابع>-<حاجة>، مش بنمسحه): ${skipped.map((r) => r.name).join(' | ')}`,
    );
  }
  const stale = ours.filter((r) => isStale(r.name));
  let deleted = 0;
  for (const r of stale) {
    if (await deleteStudentAtHref(page, r.href).catch(() => false)) deleted += 1;
  }
  const after = await listStudentRows(page).catch(() => []);
  const left = after.filter((r) => isStale(r.name));
  console.log(
    `تنضيف (بقايا أقدم من ١٠ دقايق): اتحذف ${deleted} من ${stale.length} · فاضل ${left.length}` +
      (left.length ? ` — ${left.map((r) => r.name).join(' | ')}` : ''),
  );
  return { deleted, left };
}

/** فشل مُحقَن عمدًا — إثبات إن التشغيل الساقط ما بيسيبش أثر */
function injectFailure(testId) {
  if (process.env.E2E_INJECT_FAIL === testId)
    throw new Error(
      `فشل مُحقَن عمدًا (E2E_INJECT_FAIL=${testId}) — إثبات إن التنضيف بيمسح أثر التشغيل الساقط`,
    );
}

async function createPortalTestStudent(page, name, guardian = PORTAL_TEST_GUARDIAN) {
  await page.goto(BASE + '/students', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
  // الفاب أيقونة عايمة (fixed) والنص بينكمش — ندوّر عليه بـaria-label
  const fab = await page.waitForFunction(
    () =>
      [...document.querySelectorAll('button')].find(
        (b) => (b.getAttribute('aria-label') || '').includes('إضافة طالب جديد'),
      ) || null,
    { timeout: WAIT_TIMEOUT },
  );
  const fabEl = fab.asElement();
  assert(fabEl, 'زر إضافة طالب غير موجود');
  await fabEl.scrollIntoView().catch(() => {});
  await waitElementStable(page, fabEl);
  // الفاب عنصر عايم (fixed) — ممكن نقرة الإحداثيات تتصادم مع عنصر فوقه،
  // فنقع لاحقًا على نقر DOM مباشر بدل ما الاختبار يعلّق على تفصيلة تخطيط
  await fabEl.click().catch(() => {});
  const opened = await page
    .waitForFunction(() => document.body.innerText.includes('موبايل ولي الأمر'), { timeout: 6000 })
    .then(() => true)
    .catch(() => false);
  if (!opened) {
    await page.evaluate(() => {
      const b = [...document.querySelectorAll('button')].find((x) =>
        (x.getAttribute('aria-label') || '').includes('إضافة طالب جديد'),
      );
      if (b) b.click();
    });
    await waitBodyText(page, 'موبايل ولي الأمر');
  }
  const fillByLabel = async (labelText, value) => {
    const ok = await page.evaluate(
      (label, val) => {
        const lab = [...document.querySelectorAll('label')].find((l) =>
          (l.innerText || '').trim().startsWith(label),
        );
        // HTMLLabelElement.control supports both wrapped inputs and explicit htmlFor/id labels.
        const input = lab?.control;
        if (!(input instanceof HTMLInputElement)) return false;
        const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
        setter.call(input, val);
        input.dispatchEvent(new Event('input', { bubbles: true }));
        input.dispatchEvent(new Event('change', { bubbles: true }));
        return true;
      },
      labelText,
      value,
    );
    assert(ok, `حقل النموذج غير موجود: ${labelText}`);
  };
  await fillByLabel('الاسم', name);
  await fillByLabel('موبايل ولي الأمر', guardian);
  // زر الحفظ جوه الشيت — ندوّر على الظاهر بس (فيه أزرار «حفظ» مخفية في شيتات مقفولة)
  const saved = await page.evaluate(() => {
    const btns = [...document.querySelectorAll('button')].filter(
      (b) => (b.innerText || '').trim() === 'حفظ' && b.offsetParent !== null && !b.disabled,
    );
    if (!btns.length) return false;
    btns[btns.length - 1].click();
    return true;
  });
  assert(saved, 'زر حفظ الشيت مش ظاهر');
  await page.waitForFunction((n) => document.body.innerText.includes(n), { timeout: WAIT_TIMEOUT }, name);
  const rows = await listStudentRows(page);
  const row = rows.find((r) => r.name.startsWith(name));
  assert(row, `الطالب «${name}» مش ظاهر في القائمة بعد الحفظ`);
  return row;
}

/** ينشئ (أو ينضّف وينشئ) طالب البوابات المخصّص ويرجّعه. */
async function ensureTestStudent(page, baseName) {
  await cleanupTestStudents(page, baseName);
  let name = baseName;
  const guardian = baseName === LOGIN_TEST_NAME ? LOGIN_TEST_GUARDIAN : PORTAL_TEST_GUARDIAN;
  let row = await createPortalTestStudent(page, name, guardian).catch(() => null);
  if (!row) {
    // المعرّف الثابت لسه محجوز بحساب بوابة مش بيتحذف — معرّف بديل بدل ما نعلّق
    name = `${baseName}-${Date.now().toString(36).slice(-4)}`;
    row = await createPortalTestStudent(page, name, guardian);
  }
  return { name, href: row.href };
}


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
      const budgetStart = Date.now();
      const daysTried = [];
      for (let offset = 0; offset <= 7 && !found; offset++) {
        if (Date.now() - budgetStart > ATTENDANCE_BUDGET_MS) {
          assert(
            false,
            `الحضور: استنفدنا ${ATTENDANCE_BUDGET_MS / 1000}ث على ${daysTried.length} يوم (${daysTried.join(', ')}) وما لقيناش جلسة فيها طلاب`,
          );
        }
        daysTried.push(offset === 0 ? 'اليوم' : `+${offset}`);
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
              // (OS-9969) يوم فيه **حصة واحدة** مش بيرسم رقاقات (الرقاقات
              // بتظهر لما الحصص > ١) — فشرط «رقاقات أو نص فراغ» كان مستحيل
              // يتحقق، والانتظار بيخلص ٩٠ ثانية على يوم سليم تمامًا. الحالة
              // الثالثة: القائمة نفسها مرسومة (أزرار حاضر) = جلسة واحدة مفتوحة.
              const rosterDrawn = [...document.querySelectorAll('button')].some(
                (b) => b.innerText.trim() === 'حاضر',
              );
              return (
                chips > 0 ||
                rosterDrawn ||
                body.includes('لا توجد حصص في اليوم ده') ||
                body.includes(emptyText)
              );
            },
            { timeout: ATTENDANCE_WAIT_TIMEOUT },
            EMPTY_GROUP_TEXT,
          );
        } catch {
          /* جرّب اليوم التالي */
        }
        const chipCount = await page.evaluate(() => document.querySelectorAll('.chip-row-fade button').length);
        // (OS-9969) حصة واحدة = مفيش رقاقات، والجلسة مفتوحة أصلًا في القائمة.
        if (chipCount === 0) {
          const single = await page.evaluate(() => ({
            roster: [...document.querySelectorAll('button')].filter((b) => b.innerText.trim() === 'حاضر').length,
            progress: /\d+\s*\/\s*\d+/.test(document.body.innerText),
          }));
          if (single.roster > 0) {
            assert(single.progress, 'جلسة واحدة بلا عدّاد تقدّم — الحالة غير مفهومة');
            found = true;
            break;
          }
        }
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
      // طالب مخصّص للاختبار — مش من بركة الديمو (OS-9969)
      const s = await ensureTestStudent(page, PORTAL_TEST_NAME);
      // التسجيل قبل الفشل المُحقَن: لو رمى هنا لازم finally يعرف ينضّف
      shared.portalTest = s;
      injectFailure('06-portals');
      await page.goto(BASE + s.href, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'رابط ولي الأمر');
      const res = await portalFlow(page, ctx, {
        tile: 'رابط ولي الأمر',
        generateTexts: ['توليد رابط ولي الأمر', 'إعادة توليد رابط جديد (يبطل القديم)'],
        linkRe: /https?:\/\/\S+\/portal\?\S+/i,
        studentName: s.name,
        allowDisabled: true,
      });
      assert(res === 'done', `تدفق بوابة ولي الأمر ما اكتملش للطالب المخصّص «${s.name}»: ${res}`);
      // بوابة الطالب لنفس الطالب
      await page.goto(BASE + s.href, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await waitBodyText(page, 'رابط بوابة الطالب');
      const res2 = await portalFlow(page, ctx, {
        tile: 'رابط بوابة الطالب',
        generateTexts: ['توليد رابط بوابة الطالب', 'إعادة توليد رابط جديد (يبطل القديم)'],
        linkRe: /https?:\/\/\S+\/student-portal\?\S+/i,
        studentName: s.name,
        allowDisabled: false,
      });
      assert(res2 === 'done', `تدفق بوابة الطالب ما اكتملش للطالب المخصّص «${s.name}»: ${res2}`);
      shared.studentHref = s.href;
      shared.studentName = s.name;
    },
  },
  {
    id: '07-portal-login',
    title: 'دخول البوابات بالحساب (تعيين كلمة سر + دخول حقيقي) — 3A-385',
    async run(page, ctx) {
      await ensureSession(page);
      // (OS-9969) طالب خاص بـ07 — مش أثر سايبه 06: 06 بينتهي بإبطال الرابط،
      // فلو 07 اشتغل على نفس الطالب بياخد حالة اتغيّرت مش حالة ابتدائية.
      const s = await ensureTestStudent(page, LOGIN_TEST_NAME);
      shared.loginTest = s;
      injectFailure('07-portal-login');
      shared.studentHref = s.href;
      shared.studentName = s.name;
      assert(shared.studentHref, 'لا طالب معروف للاختبار');
      // كلمة سر عشوائية لكل تشغيل — لا تُطبع ولا تُحفظ في أي مكان
      const pw = 'E2e-' + Math.random().toString(36).slice(2, 10) + '9';
      await page.goto(BASE + shared.studentHref, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });

      const guardianUsername = await setPortalAccountPassword(page, 'رابط ولي الأمر', pw);
      const studentUsername = await setPortalAccountPassword(page, 'رابط بوابة الطالب', pw);

      const anon = await ctx.browser.createBrowserContext();
      try {
        const p2 = await anon.newPage();
        await p2.setViewport({ width: 390, height: 844, hasTouch: true, isMobile: true });
        if (RELAY) await enableRelay(p2, ctx.relayStats);
        const w2 = watchPage(p2);
        await portalLoginVisit(p2, '/portal', guardianUsername, pw, shared.studentName);
        await portalLoginVisit(p2, '/student-portal', studentUsername, pw, shared.studentName);
        assert(w2.pageErrors.length === 0, `أخطاء صفحة أثناء دخول البوابات: ${w2.pageErrors[0]}`);
      } finally {
        await anon.close().catch(() => {});
      }

      // التنظيف: إيقاف الحسابين من الشيتين (يبقيان موقوفين بكلمة السر
      // العشوائية المجهولة بعد التشغيل)
      await page.goto(BASE + shared.studentHref, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      await disablePortalAccount(page, 'رابط ولي الأمر');
      await disablePortalAccount(page, 'رابط بوابة الطالب');
    },
  },
  {
    id: '08-assistant',
    title: 'المساعد الذكي: الصفحة تفتح وتعرض حالتها الصادقة — T6',
    async run(page) {
      await ensureSession(page);
      await page.goto(BASE + '/assistant', { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
      // (OS-9969) انتظارين منفصلين برسالتين مختلفتين: «الصفحة ما فتحتش» و
      // «الصفحة فتحت بحالة مش معروفة» سببان مختلفان — رسالة واحدة للاتنين
      // بتخلي اللي يقرا الأحمر يعرف إن فيه مشكلة ومش يعرف هي فين.
      const stateNow = () =>
        page.evaluate(() => (document.body ? document.body.innerText : '').replace(/\s+/g, ' '));
      try {
        await waitBodyText(page, 'المساعد الذكي');
      } catch {
        const txt = await stateNow().catch(() => '<تعذّرت قراءة الصفحة>');
        assert(
          false,
          `الصفحة ما فتحتش: «المساعد الذكي» مش موجود في الصفحة بعد ${WAIT_TIMEOUT / 1000}ث — الحالة المرصودة: ${txt.slice(0, 300)}`,
        );
      }
      // الحالة الصادقة واحدة من المعروفة (حسب علم المنصة ومفتاح الديمو
      // وقت التشغيل): مطفأ من المنصة / بلا مفتاح / الوضع الحتمي المفعّل
      // (3A-924 — يعمل بلا مفتاح) / جاهز بإدخال مفتوح /
      // خطأ اتصال صريح — أيٌّ منها يثبت أن السلسلة تعمل طرفاً لطرف
      // بلا شاشة فارغة صامتة.
      const STATE_LABELS = [
        'المساعد مطفأ حالياً',
        'لسه ما أضفتش مفتاح مزوّد',
        'الوضع الحتمي',
        'اكتب طلبك هنا',
        'حصلت مشكلة',
      ];
      const stateOf = (txt) => STATE_LABELS.find((l) => txt.includes(l)) || null;
      try {
        await page.waitForFunction(
          (labels) => {
            const t = document.body ? document.body.innerText : '';
            return labels.some((l) => t.includes(l));
          },
          { timeout: WAIT_TIMEOUT },
          STATE_LABELS,
        );
      } catch {
        // (OS-9969) الحالة مش بتيجي: نطبع اللي على الصفحة فعلاً بدل «مهلتها خلصت»
        const txt = await stateNow().catch(() => '<تعذّرت قراءة الصفحة>');
        const seen = stateOf(txt);
        assert(
          false,
          `الحالة الصادقة ما ظهرتش بعد ${WAIT_TIMEOUT / 1000}ث — الصفحة فتحت، واللي عليها: «${txt.slice(0, 300)}»` +
            (seen ? ` (طابقت: ${seen})` : ' (مفيش ولا واحدة من الخمسة)'),
        );
      }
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

/**
 * تعيين كلمة سر حساب بوابة من شيته (3A-385): يفتح الشيت، يكتب كلمة
 * السر في حقل «كلمة السر» داخل كتلة «حساب الدخول»، يحفظ، ويقرأ اسم
 * الدخول المشتق خادمياً كما يُعرض في صندوق «كلمة السر جاهزة».
 */
async function setPortalAccountPassword(page, tile, pw) {
  // نفس درس الفاب: نقر الإحداثيات على عناصر عايمة/متحركة ممكن يتصادم،
  // فنقع لنقر DOM مباشر لو الشيت مفتحش (OS-9969)
  const dialogOpen = () =>
    page.evaluate(() => Boolean(document.querySelector('[role="dialog"]')));
  await clickByText(page, tile).catch(() => {});
  let opened = await page
    .waitForFunction(() => Boolean(document.querySelector('[role="dialog"]')), { timeout: 8000 })
    .then(() => true)
    .catch(() => false);
  if (!opened) {
    await page.evaluate((label) => {
      const b = [...document.querySelectorAll('button')].find(
        (x) => (x.innerText || '').includes(label) && x.offsetParent !== null,
      );
      if (b) b.click();
    }, tile);
    opened = await page
      .waitForFunction(() => Boolean(document.querySelector('[role="dialog"]')), { timeout: 20_000 })
      .then(() => true)
      .catch(() => false);
  }
  assert(opened, `شيت «${tile}» ما فتحش`);
  await waitBodyText(page, 'حساب الدخول');
  // (OS-9969) قسم «حساب الدخول» بيظهر بالنص الشرحي بس قبل ما يتعمل رابط —
  // والحقل بيفتح بعد توليد الرابط. فالخطوة دي جزء من التهيئة، مش من التطبيق.
  const hasPwField = () =>
    page.evaluate(() => {
      const labels = [...document.querySelectorAll('[role="dialog"] label')];
      return labels.some(
        (l) => (l.textContent || '').includes('كلمة السر') && l.querySelector('input'),
      );
    });
  if (!(await hasPwField())) {
    const genLabel =
      tile === 'رابط ولي الأمر' ? 'توليد رابط ولي الأمر' : 'توليد رابط بوابة الطالب';
    await page
      .evaluate((label) => {
        const b = [...document.querySelectorAll('button')].find(
          (x) => (x.innerText || '').includes(label) && x.offsetParent !== null && !x.disabled,
        );
        if (b) b.click();
      }, genLabel)
      .catch(() => {});
    await page
      .waitForFunction(
        () => {
          const labels = [...document.querySelectorAll('[role="dialog"] label')];
          return labels.some(
            (l) => (l.textContent || '').includes('كلمة السر') && l.querySelector('input'),
          );
        },
        { timeout: 25_000 },
      )
      .catch(() => {});
  }
  // انتظار تركيب حقل كلمة السر فعلياً (كتلة الحساب تظهر بعد تحميل
  // بيانات الربط/الحسابات — العنوان وحده يظهر قبلها)
  await page.waitForFunction(
    () => {
      const labels = [...document.querySelectorAll('[role="dialog"] label')];
      const lab = labels.find((l) => (l.textContent || '').includes('كلمة السر'));
      return Boolean(lab && lab.querySelector('input'));
    },
    { timeout: WAIT_TIMEOUT },
  );
  // تركيز الحقل ثم الكتابة بلوحة المفاتيح — نقر Puppeteer المباشر
  // على عقدة قد تُستبدل بإعادة رسم الشيت يفشل بـ «not clickable».
  const focused = await page.evaluate(() => {
    const labels = [...document.querySelectorAll('[role="dialog"] label')];
    const lab = labels.find((l) => (l.textContent || '').includes('كلمة السر'));
    const inp = lab ? lab.querySelector('input') : null;
    if (!inp) return false;
    inp.scrollIntoView({ block: 'center' });
    inp.focus();
    return true;
  });
  assert(focused, `حقل كلمة السر غير موجود في شيت: ${tile}`);
  await page.keyboard.type(pw);
  // (OS-9969) اسم الدخول الحقيقي من رد الخادم نفسه (portal_account_upsert
  // بيرجّعه) — قراءة الشيت بالنص بتلزق اللي بعده، وقراءة أي span لاتيني
  // ممكن تلتقط رقم تاني في الشيت. الرد هو الحَكَم.
  const upsertResp = page
    .waitForResponse((r) => r.url().includes('/rpc/portal_account_upsert'), { timeout: 30_000 })
    .catch(() => null);
  await clickByText(page, 'تعيين كلمة السر').catch(() =>
    clickByText(page, 'إعادة تعيين كلمة السر'),
  );
  const upRes = await upsertResp;
  let serverUsername = null;
  if (upRes) {
    try {
      const body = JSON.parse(await upRes.text());
      serverUsername = typeof body?.username === 'string' ? body.username : null;
    } catch {
      serverUsername = null;
    }
  }
  await sleep(2500);
  await waitBodyText(page, 'كلمة السر جاهزة');
  // (OS-9969) اسم الدخول يتقري من العنصر نفسه مش بنص الشيت: textContent
  // بيلزق اللي بعده من غير مسافة، فـ«اسم الدخول: R25JRX7K» كانت بترجع
  // «R25JRX7Kلسه» — ودخول ولي الأمر كان بينجح بالغلط لأن تطبيع الهاتف
  // بيرمي الحروف، ودخول الطالب بيسقط. الأسماء هنا لاتينية/أرقام بس.
  const domUsername = await page.evaluate(() => {
    const dlg = document.querySelector('[role="dialog"]');
    if (!dlg) return null;
    const ps = [...dlg.querySelectorAll('p')].filter((x) =>
      (x.textContent || '').trim().startsWith('اسم الدخول'),
    );
    const last = ps[ps.length - 1];
    const sp = last ? last.querySelector('span[dir="ltr"]') : null;
    return sp ? (sp.textContent || '').trim() : null;
  });
  const username = serverUsername || domUsername;
  assert(username, `اسم الدخول لم يظهر بعد الحفظ في شيت: ${tile}`);
  await page.keyboard.press('Escape');
  await sleep(600);
  return username;
}

/** زيارة بوابة بلا أي اعتماد ثم الدخول بالحساب والتحقق من فتح العرض */
async function portalLoginVisit(p2, path, username, pw, studentName) {
  await p2.goto(BASE + path, { waitUntil: 'domcontentloaded', timeout: NAV_TIMEOUT });
  await p2.waitForFunction(
    () => document.body && document.body.innerText.includes('الدخول بحسابك'),
    { timeout: WAIT_TIMEOUT },
  );
  await p2.type('input[autocomplete="username"]', username);
  await p2.type('input[autocomplete="current-password"]', pw);
  const loginResp = p2
    .waitForResponse((r) => r.url().includes('/rpc/portal_login') && r.request().method() === 'POST', {
      timeout: 15_000,
    })
    .catch(() => null);
  await clickByText(p2, 'دخول');
  const resp = await loginResp;
  if (resp) {
  } else {
  }
  await sleep(4000);
  await p2.waitForFunction(
    (name) =>
      document.body &&
      document.body.innerText.includes(name) &&
      document.body.innerText.includes('حسابك'),
    { timeout: WAIT_TIMEOUT },
    studentName || '',
  );
}

/** إيقاف حساب بوابة من شيته (تنظيف تدفق 07) */
async function disablePortalAccount(page, tile) {
  await clickByText(page, tile);
  await waitBodyText(page, 'حساب الدخول');
  const clicked = await page.evaluate(() => {
    const btns = [...document.querySelectorAll('[role="dialog"] button')];
    const btn = btns.find((b) => b.innerText.includes('إيقاف الحساب'));
    if (!btn) return false;
    btn.scrollIntoView({ block: 'center' });
    btn.click();
    return true;
  });
  if (clicked) {
    await page
      .waitForFunction(
        () => document.body.innerText.includes('الحساب موقوف'),
        { timeout: 20_000 },
      )
      .catch(() => {});
  }
  await page.keyboard.press('Escape');
  await sleep(600);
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
    // قبل أي سيناريو: امسح بقايا تشغيل قديم (اللي اتقتل قبل finally).
    // في سياق متصفح منفصل: localStorage مشترك بين صفحات نفس السياق، فلو
    // دخلنا الديمو هنا هنسيب صفحة السيناريوهات مسجّلة و01 يبدأ من '/' مش /login
    const sweepCtx = await browser.createBrowserContext();
    const sweepPage = await sweepCtx.newPage();
    try {
      await sweepPage.setViewport({ width: 390, height: 844, hasTouch: true, isMobile: true });
      await demoLogin(sweepPage);
      await sweepStaleTestStudents(sweepPage);
    } finally {
      await sweepCtx.close().catch(() => {});
    }
    if (process.env.E2E_CLEANUP_ONLY === '1') {
      const rows = await listStudentRows(page);
      await cleanupTestStudents(page, PORTAL_TEST_NAME);
      await cleanupTestStudents(page, LOGIN_TEST_NAME);
      const after = await listStudentRows(page);
      shared.portalTest = shared.loginTest = null;
      return;
    }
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
      }
    }
  } finally {
    // (OS-9969) تنضيف طالب الاختبار دايماً — حتى لو الاختبار سقط
    // التنضيف بيمشي دايماً — حتى لو السيناريو سقط قبل ما يسجّل طالبه
    // (اسم التشغيل معروف مقدماً، فمش محتاجين shared.*)
    if (browser) {
      // (OS-9969) «مش عارف» ≠ «نضيف»: أي فشل في فتح الصفحة أو في قراءة
      // القائمة = cleanupFailed (كود خروج 2) — مش «صفر أثر».
      const p = await browser.newPage().catch(() => null);
      if (!p) {
        cleanupFailed = true;
        console.error('✗ تعذّر التحقق من التنضيف — ما قدرناش نفتح صفحة (مش «صفر أثر»)');
      } else {
        try {
          await p.setViewport({ width: 390, height: 844, hasTouch: true, isMobile: true });
          await demoLogin(p).catch(() => {});
          await cleanupTestStudents(p, PORTAL_TEST_NAME).catch(() => {});
          await cleanupTestStudents(p, LOGIN_TEST_NAME).catch(() => {});
          // تحقق فعلي: صفوف التشغيل ده اختفت من القائمة
          let left = null;
          try {
            const rows = await listStudentRows(p);
            left = rows.filter(
              (r) => r.name.startsWith(PORTAL_TEST_NAME) || r.name.startsWith(LOGIN_TEST_NAME),
            );
          } catch (e) {
            cleanupFailed = true;
            console.error(
              `✗ تعذّر التحقق من التنضيف — قراءة قائمة الطلاب فشلت (${e.message}) — الأثر ممكن يكون موجود`,
            );
          }
          if (left) {
            if (left.length) {
              cleanupFailed = true;
              console.error(`✗ التنضيف فشل — لسه على الديمو: ${left.map((r) => r.name).join(' | ')}`);
            } else {
              console.log('تنضيف (بعد التشغيل): صفر أثر من التشغيل ده');
            }
          }
        } finally {
          await p.close().catch(() => {});
        }
      }
    }
    if (browser) await browser.close().catch(() => {});
    preview.kill('SIGTERM');
  }
  const failed = results.filter((r) => !r.ok);
  console.log(
    `\nالنتيجة: ${results.length - failed.length}/${results.length} ناجح` +
      (relayStats.aborted ? ` — طلبات ريلاي مُجهضة بعد إعادة المحاولة: ${relayStats.aborted} (تحذير)` : ''),
  );
  // الأولوية: فشل التنضيف (2) قبل فشل السيناريو (1) — الاتنين بيتبلّغوا
  // في السجل، وكود الخروج بيحمل الأخطر: أثر سايب على الديمو.
  if (cleanupFailed) process.exit(2);
  if (failed.length) process.exit(1);
}

main().catch((e) => {
  console.error('E2E runner failed:', e.message);
  process.exit(1);
});
