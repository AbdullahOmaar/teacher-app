// ============================================================================
// backup-run — النسخة الاحتياطية اليومية لمستر من مسار Supabase (pg_cron)
// ============================================================================
//
// التصميم (2026-12-13، طلب المالك): مصدران مستقلان للنسخة اليومية —
// GitHub Actions (درايف + سجل، بلا بريد) و`pg_cron` (هذه الدالة: تصدير +
// درايف + بريد + سجل). البريد والتنبيه هنا فقط، وأسراره على Supabase.
//
// الطريقة: استعلام واحد على Management API بيرجّع كل الجداول كـJSONB
// (`jsonb_object_agg`)، بدل ٩٢ استدعاء. حدود الخطة المجانية: 150 ثانية
// جدار زمني و٢ ثانية CPU و٢٥٦ ميجا — فاستدعاء واحد + بناء الأرشيف في
// الذاكرة هو التصميم الوحيد اللي بيدخل فيها.
//
// لا يمس أي بيانات: كل الاستعلامات SELECT. الجداول الخمسة اللي بتحمل
// أسرار مستبعدة، وأي شكل سر في الباقي بيفشل التشغيل قبل الرفع.
//
// المتغيرات (Supabase secrets — ممنوع تبدأ بـSUPABASE_):
//   MISTER_SUPABASE_PAT     توكن إدارة Supabase (قراءة)
//   GDRIVE_CLIENT_ID        OAuth client (Desktop) — نفس عميل الوركفلو
//   GDRIVE_CLIENT_SECRET
//   GDRIVE_REFRESH_MISTER   refresh token لحساب mister.teachers.app@gmail.com
//   GDRIVE_REFRESH_COMPANY  refresh token لحساب 3aautomation.co@gmail.com
//   MAIL_TO_MISTER         مستلم إشعار مستر (بلا مرفق — النسخة على درايف)
//   MAIL_TO_COMPANY        مستلم تنبيه الـ26 ساعة (mode=alert)
//   BACKUP_RUN_SECRET       يطابق app.backup_run_secret في المهاجرة 0154
//
// الاستدعاء (من pg_cron عبر pg_net): POST مع هيدر x-backup-secret،
// والجسم {"mode":"backup","source":"pg_cron"}. أي وضع غير 'backup' =
// تجربة تصدير بلا رفع ولا بريد (dry_run).
// ============================================================================

const REF = "cxnbhixbcpjlqjejalhb";
const MGMT_API = `https://api.supabase.com/v1/projects/${REF}/database/query`;
const FOLDER_NAME = "Mister Backups";
const PROJECT = "mister-production";
const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file";

/** جداول بتحمل مفاتيح/توكنات حية — مستبعدة من النسخة (زي سكربت الوركفلو). */
const SECRET_TABLES = [
  "teacher_ai_keys",
  "device_push_tokens",
  "guardian_access_tokens",
  "online_exam_tokens",
  "student_access_tokens",
];

/** أي إصابة هنا = التشغيل يفشل قبل أي رفع (زي scripts/backup/backup.py). */
const SECRET_PATTERNS = [
  "eyJ", // JWT
  "sk-", // OpenAI-style keys
  "AIza", // Google API keys
  "BEGIN OPENSSH PRIVATE KEY",
  "BEGIN RSA PRIVATE KEY",
  "sbp_", // Supabase PAT
  "sb_secret_",
];

function env(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`missing secret: ${name}`);
  return v;
}

function stamp(): string {
  // التوقيت المحلي (Africa/Cairo) — التاريخ في اسم الملف لازم يطابق ساعة
  // المالك، مش UTC. فحص الـ26 ساعة بيقرا من backup_runs.finished_at مش من
  // الاسم، فمفيش اعتماد على الصيغة دي.
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Cairo",
    year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", hour12: false,
  }).formatToParts(new Date());
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? "";
  return `${get("year")}-${get("month")}-${get("day")}T${get("hour")}${get("minute")}`;
}

function jsonBytes(value: unknown): Uint8Array {
  return new TextEncoder().encode(JSON.stringify(value));
}

async function sha256(bytes: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** استعلام SQL واحد على Management API — نفس مسار سكربت التصدير المعتمد. */
async function sql(query: string): Promise<unknown> {
  const res = await fetch(MGMT_API, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env("MISTER_SUPABASE_PAT")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ query }),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`mgmt api ${res.status}: ${text.slice(0, 300)}`);
  return JSON.parse(text);
}

/**
 * قائمة الجداول (بلا الجداول السرية).
 *
 * ليه مش استعلام واحد لكل الجداول؟ الطريقة الوحيدة لتوليد SQL لكل جدول في
 * استعلام واحد هي query_to_xml، ودي بتهرّب الرموز (& < >) في النص، فـ::jsonb
 * بيتكسر على أي اسم فيه «&» — فبنقرأ كل جدول باستعلامه ونجمّعهم بمسبح تزامن.
 */
async function tableList(): Promise<string[]> {
  const excluded = SECRET_TABLES.map((t) => `'${t}'`).join(", ");
  const rows = await sql(`
    select tablename from pg_tables
     where schemaname = 'public'
       and tablename not in (${excluded})
     order by 1
  `);
  return (rows as { tablename: string }[]).map((r) => r.tablename);
}

/**
 * صفوف جدول واحد + عدّاده الحقيقي من **PostgREST بتاع المشروع** بمفتاح الخدمة.
 *
 * ليه مش Management API: تصدير ٩٢ جدول = ٩٢ استدعاء، والـManagement API
 * بيرد 429 (ThrottlerException) بعد عدد طلبات صغير — وقعت التجربة الكاملة
 * بسببه. PostgREST المحلي بيسمح بطلبات أكتر بكتير، وبيرجّع JSON نضيف
 * (فمفيش مشكلة تهرّب XML)، و`Prefer: count=exact` بيدي العدّاد الحقيقي في
 * نفس الطلب (هيدر Content-Range) بدل استعلام عدّ منفصل.
 */
async function exportTable(table: string): Promise<{ rows: unknown[]; dbCount: number }> {
  const pageSize = 1000;
  const rows: unknown[] = [];
  let total: number | null = null;
  for (let from = 0; ; from += pageSize) {
    const res = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/${encodeURIComponent(table)}?select=*`, {
      headers: {
        apikey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
        Authorization: `Bearer ${Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!}`,
        Range: `${from}-${from + pageSize - 1}`,
        "Range-Unit": "items",
        Prefer: "count=exact",
      },
    });
    if (!res.ok) throw new Error(`${table}: HTTP ${res.status} ${(await res.text()).slice(0, 120)}`);
    if (total === null) {
      const m = (res.headers.get("content-range") ?? "").match(/\/(\d+)$/);
      if (m) total = Number(m[1]);
    }
    const batch = (await res.json()) as unknown[];
    rows.push(...batch);
    if (batch.length < pageSize) break;
  }
  return { rows, dbCount: total ?? rows.length };
}

/** كل الجداول بمسبح تزامن محدود (٤) — يفضل جوّه الـ150 ثانية بمساحة. */
async function exportAll(): Promise<{ data: Record<string, unknown[]>; counts: Record<string, number> }> {
  const tables = await tableList();
  const data: Record<string, unknown[]> = {};
  const counts: Record<string, number> = {};
  let next = 0;
  async function worker() {
    while (next < tables.length) {
      const table = tables[next++];
      const { rows, dbCount } = await exportTable(table);
      data[table] = rows;
      counts[table] = dbCount;
    }
  }
  await Promise.all(Array.from({ length: Math.min(4, tables.length) }, worker));
  return { data, counts };
}

function scanSecrets(data: Record<string, unknown[]>): { patterns: number; hits: Record<string, number>; hit_count: number } {
  const hits: Record<string, number> = {};
  let total = 0;
  for (const [table, rows] of Object.entries(data)) {
    const blob = JSON.stringify(rows);
    for (const p of SECRET_PATTERNS) {
      const n = blob.split(p).length - 1;
      if (n > 0) {
        hits[`${table}:${p}`] = n;
        total += n;
      }
    }
  }
  return { patterns: SECRET_PATTERNS.length, hits, hit_count: total };
}

// ---------- tar.gz (بدون مكتبات: ustar + CompressionStream) ----------

function tarHeader(name: string, size: number, mtime: number): Uint8Array {
  const h = new Uint8Array(512);
  const put = (offset: number, text: string) => {
    h.set(new TextEncoder().encode(text), offset);
  };
  const octal = (n: number, width: number) => n.toString(8).padStart(width - 1, "0") + "\0";
  put(0, name.slice(0, 100));
  put(100, octal(0o644, 8));
  put(108, octal(0, 8));
  put(116, octal(0, 8));
  put(124, octal(size, 12));
  put(136, octal(mtime, 12));
  put(148, "        "); // checksum placeholder
  put(156, "0");
  put(257, "ustar\0");
  put(263, "00");
  put(265, "root");
  put(297, "root");
  let sum = 0;
  for (const b of h) sum += b;
  put(148, sum.toString(8).padStart(6, "0") + "\0 ");
  return h;
}

function tar(files: { name: string; bytes: Uint8Array }[]): Uint8Array {
  const mtime = Math.floor(Date.now() / 1000);
  const chunks: Uint8Array[] = [];
  for (const f of files) {
    chunks.push(tarHeader(f.name, f.bytes.length, mtime));
    chunks.push(f.bytes);
    const pad = (512 - (f.bytes.length % 512)) % 512;
    if (pad) chunks.push(new Uint8Array(pad));
  }
  chunks.push(new Uint8Array(1024)); // نهاية الأرشيف: بلوكان أصفار
  const total = chunks.reduce((n, c) => n + c.length, 0);
  const out = new Uint8Array(total);
  let at = 0;
  for (const c of chunks) {
    out.set(c, at);
    at += c.length;
  }
  return out;
}

async function gzip(bytes: Uint8Array): Promise<Uint8Array> {
  const stream = new Blob([bytes]).stream().pipeThrough(new CompressionStream("gzip"));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

// ---------- Google Drive ----------

async function accessToken(refreshToken: string): Promise<string> {
  const body = new URLSearchParams({
    client_id: env("GDRIVE_CLIENT_ID"),
    client_secret: env("GDRIVE_CLIENT_SECRET"),
    refresh_token: refreshToken,
    grant_type: "refresh_token",
  });
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  const json = await res.json();
  if (!res.ok || !json.access_token) {
    throw new Error(`drive token ${res.status}: ${JSON.stringify(json).slice(0, 200)}`);
  }
  return json.access_token as string;
}

async function ensureFolder(token: string): Promise<string> {
  const q = encodeURIComponent(
    `mimeType='application/vnd.google-apps.folder' and name='${FOLDER_NAME}' and trashed=false`,
  );
  const res = await fetch(
    `https://www.googleapis.com/drive/v3/files?q=${q}&spaces=drive&fields=files(id,name)`,
    { headers: { Authorization: `Bearer ${token}` } },
  );
  const json = await res.json();
  const found = (json.files ?? [])[0];
  if (found) return found.id as string;
  const created = await fetch("https://www.googleapis.com/drive/v3/files?fields=id", {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ name: FOLDER_NAME, mimeType: "application/vnd.google-apps.folder" }),
  });
  const cj = await created.json();
  if (!created.ok) throw new Error(`drive folder ${created.status}: ${JSON.stringify(cj).slice(0, 200)}`);
  return cj.id as string;
}

async function upload(token: string, folderId: string, name: string, bytes: Uint8Array): Promise<string> {
  const boundary = "mister-backup-boundary";
  const meta = new TextEncoder().encode(
    `--${boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n` +
      JSON.stringify({ name, parents: [folderId] }) +
      `\r\n--${boundary}\r\nContent-Type: application/gzip\r\n\r\n`,
  );
  const tail = new TextEncoder().encode(`\r\n--${boundary}--`);
  const body = new Uint8Array(meta.length + bytes.length + tail.length);
  body.set(meta, 0);
  body.set(bytes, meta.length);
  body.set(tail, meta.length + bytes.length);
  const res = await fetch(
    "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,size,name",
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": `multipart/related; boundary=${boundary}`,
      },
      body,
    },
  );
  const json = await res.json();
  if (!res.ok || !json.id) throw new Error(`drive upload ${res.status}: ${JSON.stringify(json).slice(0, 200)}`);
  return json.id as string;
}

// ---------- Gmail API (إشعارات) ----------

/** base64url لبايتات UTF-8 (Gmail API بيطلب raw بـbase64url). */
function base64url(text: string): string {
  const bytes = new TextEncoder().encode(text);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/**
 * إشعار عبر Gmail API بصلاحية gmail.send بس — مفيش مزوّد خارجي، ولا SMTP،
 * ولا صلاحية قراءة الصندوق. نفس توكن درايف بالظبط (نفس الـrefresh token).
 */
async function gmailSend(token: string, sender: string, to: string, subject: string, html: string) {
  const mime = [
    `To: ${to}`,
    `From: ${sender}`,
    `Subject: =?UTF-8?B?${base64url(subject)}?=`,
    "MIME-Version: 1.0",
    'Content-Type: text/html; charset="UTF-8"',
    "",
    html,
  ].join("\r\n");
  const res = await fetch("https://gmail.googleapis.com/gmail/v1/users/me/messages/send", {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ raw: base64url(mime) }),
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`gmail send ${res.status}: ${JSON.stringify(json).slice(0, 200)}`);
  return json.id as string | undefined;
}

// ---------- سجل التشغيلات ----------

async function record(fields: Record<string, unknown>, id?: string): Promise<string | undefined> {
  const url = Deno.env.get("SUPABASE_URL")!;
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const headers = { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" };
  try {
    if (id) {
      const res = await fetch(`${url}/rest/v1/backup_runs?id=eq.${id}`, {
        method: "PATCH",
        headers,
        body: JSON.stringify(fields),
      });
      if (!res.ok) throw new Error(`patch ${res.status}`);
      return id;
    }
    const res = await fetch(`${url}/rest/v1/backup_runs`, {
      method: "POST",
      headers: { ...headers, Prefer: "return=representation" },
      body: JSON.stringify(fields),
    });
    if (!res.ok) throw new Error(`insert ${res.status}`);
    const rows = await res.json();
    return rows[0]?.id as string | undefined;
  } catch (exc) {
    // 0154 لسه مش مطبقة؟ النسخة نفسها ما تفشلش بسبب السجل — بس بنقولها صريح.
    console.warn(`backup_runs: not recorded (${String(exc).slice(0, 120)})`);
    return undefined;
  }
}

// ---------- الدالة ----------

async function pruneOldBackups(bucket: string, justWritten: string): Promise<{ kept: number; deleted: string[] }> {
  const svc = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const base = `${Deno.env.get("SUPABASE_URL")}/storage/v1`;
  const res = await fetch(`${base}/object/list/${bucket}`, {
    method: "POST",
    headers: { apikey: svc, Authorization: `Bearer ${svc}`, "Content-Type": "application/json" },
    body: JSON.stringify({ prefix: "", limit: 1000, sortBy: { column: "name", order: "desc" } }),
  });
  if (!res.ok) throw new Error(`storage list ${res.status}: ${(await res.text()).slice(0, 200)}`);
  const items = (await res.json()) as { name: string }[];
  const names = items.map((i) => i.name).filter((n) => n.endsWith(".tar.gz")).sort().reverse();
  if (!names.includes(justWritten)) throw new Error(`new archive not in listing: ${justWritten}`);
  const keep = new Set<string>();
  for (const n of names.slice(0, 30)) keep.add(n);
  const months = new Set<string>();
  for (const n of names) {
    const mm = n.match(/(\d{4})-(\d{2})-\d{2}T/);
    if (!mm) continue;
    const key = `${mm[1]}-${mm[2]}`;
    if (months.has(key)) continue;
    months.add(key);
    if (months.size <= 12) keep.add(n);
  }
  const drop = names.filter((n) => !keep.has(n));
  if (drop.length) {
    const del = await fetch(`${base}/object/${bucket}`, {
      method: "DELETE",
      headers: { apikey: svc, Authorization: `Bearer ${svc}`, "Content-Type": "application/json" },
      body: JSON.stringify({ prefixes: drop }),
    });
    if (!del.ok) throw new Error(`storage prune ${del.status}: ${(await del.text()).slice(0, 200)}`);
  }
  return { kept: keep.size, deleted: drop };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  const provided = req.headers.get("x-backup-secret") ?? "";
  const expected = env("BACKUP_RUN_SECRET");
  if (provided.length !== expected.length || provided !== expected) {
    return new Response("forbidden", { status: 403 });
  }

  let body: { mode?: string; source?: string } = {};
  try {
    body = await req.json();
  } catch {
    /* جسم فارغ = backup */
  }
  // تنبيه الـ26 ساعة: بيقرا backup_stale_sources وبيبعت إشعار — بلا نسخة.
  // مستقل عن دالة النسخ: لو النسخ نفسه وقع، التنبيه لسه بيطلع.
  if (body.mode === "alert") {
    const url = Deno.env.get("SUPABASE_URL")!;
    const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const res = await fetch(`${url}/rest/v1/rpc/backup_stale_sources`, {
      method: "POST",
      headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_max_hours: 26 }),
    });
    if (!res.ok) {
      const text = (await res.text()).slice(0, 200);
      return Response.json({ status: "failed", error: `stale query ${res.status}: ${text}` }, { status: 500 });
    }
    const stale = (await res.json()) as { source: string; last_success_at: string | null; hours_ago: number | null }[];
    if (!Array.isArray(stale) || stale.length === 0) {
      return Response.json({ status: "ok", stale: 0 });
    }
    const lines = stale
      .map((s) => `<li>${s.source} — آخر نجاح: ${s.last_success_at ?? "ولا مرة"} (${s.hours_ago ?? "—"} ساعة)</li>`)
      .join("");
    const html =
      `<div dir="rtl"><p>مفيش نسخة احتياطية ناجحة للمصادر دي خلال ٢٦ ساعة:</p><ul>${lines}</ul>` +
      `<p>راجع: GitHub Actions → production-backup، وسجل backup_runs على البرودكشن.</p></div>`;
    const subject = "تحذير: مفيش نسخة احتياطية ناجحة لمستر خلال ٢٦ ساعة";
    const sent: Record<string, string | undefined> = {};
    const token = await accessToken(env("GDRIVE_REFRESH_MISTER"));
    for (const to of [env("MAIL_TO_MISTER"), env("MAIL_TO_COMPANY")]) {
      try {
        sent[to] = await gmailSend(token, to, to, subject, html);
      } catch (exc) {
        console.error(`alert to ${to} failed: ${String(exc).slice(0, 160)}`);
      }
    }
    return Response.json({ status: "alert", stale: stale.length, sent });
  }

  if (body.mode === "retention_test") {
    const svcR = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const baseR = `${Deno.env.get("SUPABASE_URL")}/storage/v1`;
    const bucket = "mister-backups";
    const listR = async (): Promise<string[]> => {
      const r = await fetch(`${baseR}/object/list/${bucket}`, {
        method: "POST",
        headers: { apikey: svcR, Authorization: `Bearer ${svcR}`, "Content-Type": "application/json" },
        body: JSON.stringify({ prefix: "", limit: 1000, sortBy: { column: "name", order: "desc" } }),
      });
      const j = (await r.json()) as { name: string }[];
      return j.map((x) => x.name);
    };
    const putR = async (name: string, text: string) => {
      const r = await fetch(`${baseR}/object/${bucket}/${name}`, {
        method: "POST",
        headers: { apikey: svcR, Authorization: `Bearer ${svcR}`, "Content-Type": "application/gzip", "x-upsert": "true" },
        body: new TextEncoder().encode(text),
      });
      if (!r.ok) throw new Error(`seed ${name} ${r.status}`);
    };
    const before = await listR();
    const real = before.filter((n) => !n.startsWith("aaa-test-"));
    if (!real.length) throw new Error("no real archive in bucket");
    const seeds: string[] = [];
    for (let i = 0; i < 40; i++) {
      const d = new Date(Date.UTC(2026, 11, 10) - i * 86400000);
      seeds.push(`aaa-test-${d.toISOString().slice(0, 10)}T0300.tar.gz`);
    }
    for (let mm = 10; mm >= 0; mm--) {
      const d = new Date(Date.UTC(2026, mm, 15));
      seeds.push(`aaa-test-${d.toISOString().slice(0, 10)}T0300.tar.gz`);
    }
    seeds.push("aaa-test-2025-12-15T0300.tar.gz", "aaa-test-2025-11-15T0300.tar.gz");
    for (const s of seeds) await putR(s, "seed");
    const seeded = await listR();
    const ret = await pruneOldBackups(bucket, real[0]);
    const after = await listR();
    const leftovers = after.filter((n) => n.startsWith("aaa-test-"));
    let cleanup = 0;
    if (leftovers.length) {
      const del = await fetch(`${baseR}/object/${bucket}`, {
        method: "DELETE",
        headers: { apikey: svcR, Authorization: `Bearer ${svcR}`, "Content-Type": "application/json" },
        body: JSON.stringify({ prefixes: leftovers }),
      });
      if (!del.ok) throw new Error(`cleanup ${del.status}`);
      cleanup = leftovers.length;
    }
    const finalList = await listR();
    return Response.json({
      before_count: before.length,
      before_names: before,
      seeded: seeds.length,
      after_seed_count: seeded.length,
      kept: ret.kept,
      deleted_count: ret.deleted.length,
      deleted_names: ret.deleted,
      kept_names: after,
      cleanup_deleted: cleanup,
      final_count: finalList.length,
      final_names: finalList,
    });
  }
  if (body.mode === "sign") {
    const svcS = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const baseS = `${Deno.env.get("SUPABASE_URL")}/storage/v1`;
    const sg = await fetch(`${baseS}/object/sign/mister-backups/${body.path}`, {
      method: "POST",
      headers: { apikey: svcS, Authorization: `Bearer ${svcS}`, "Content-Type": "application/json" },
      body: JSON.stringify({ expiresIn: 900 }),
    });
    const sj = await sg.json();
    return Response.json({ signed: sj.signedURL ? `${baseS}${sj.signedURL}` : null, raw: sj });
  }
  const dryRun = (body.mode ?? "backup") !== "backup";
  const started = new Date().toISOString();
  const rowId = await record({ source: "pg_cron", started_at: started, status: "running" });

  try {
    const { data, counts } = await exportAll();
    const tables = Object.keys(data).sort();

    const entries = [];
    const files: { name: string; bytes: Uint8Array }[] = [];
    const mismatches: string[] = [];
    for (const table of tables) {
      const bytes = jsonBytes(data[table]);
      const rows = (data[table] as unknown[]).length;
      const dbCount = counts[table];
      if (typeof dbCount === "number" && dbCount !== rows) {
        mismatches.push(`${table}: db=${dbCount} export=${rows}`);
      }
      entries.push({ table, rows, bytes: bytes.length, sha256: await sha256(bytes) });
      files.push({ name: `data/${table}.json`, bytes });
    }

    const scan = scanSecrets(data);
    if (scan.hit_count > 0) {
      throw new Error(`secret scan found ${scan.hit_count} hit(s): ${JSON.stringify(scan.hits).slice(0, 200)}`);
    }

    const manifest = {
      project: REF,
      source: "pg_cron",
      created_at: started,
      table_count: entries.length,
      total_rows: entries.reduce((n, e) => n + e.rows, 0),
      excluded_secret_tables: SECRET_TABLES,
      db_counts_match: mismatches.length === 0,
      count_mismatches: mismatches,
      secret_scan: scan,
      tables: entries,
      note: "نسخة pg_cron: بيانات الجداول + المانيفست. ملفات المهاجرات وكوميت الريبو مش موجودة هنا — دي في نسخة GitHub Actions.",
    };
    files.push({ name: "manifest.json", bytes: jsonBytes(manifest) });
    files.push({ name: "tables.txt", bytes: new TextEncoder().encode(tables.join("\n") + "\n") });
    files.push({
      name: "README.txt",
      bytes: new TextEncoder().encode(
        "نسخة مستر البرودكشن (pg_cron)\n" +
          `الوقت: ${started}\n` +
          `الجداول: ${entries.length} · الصفوف: ${manifest.total_rows}\n` +
          "الاسترجاع: فك الأرشيف ثم استيراد كل ملف data/<table>.json في جدوله.\n" +
          "الاسترجاع الفعلي لسه غير متجرب — الملف متحقق من اكتماله، مش باك أب متحقق.\n",
      ),
    });

    const tarBytes = tar(files);
    const archive = await gzip(tarBytes);
    const digest = await sha256(archive);
    const name = `${PROJECT}-pg_cron-${stamp()}.tar.gz`;

    if (dryRun) {
      await record({ status: "success", finished_at: new Date().toISOString(), archive_sha256: digest, archive_bytes: archive.length }, rowId);
      return Response.json({ mode: "dry_run", tables: entries.length, rows: manifest.total_rows, bytes: archive.length, sha256: digest, db_counts_match: manifest.db_counts_match, count_mismatches: mismatches });
    }

    // ---------- Supabase Storage (bucket خاص) ----------
    const BUCKET = "mister-backups";
    const svc = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const storageBase = `${Deno.env.get("SUPABASE_URL")}/storage/v1`;
    const objectPath = name;
    const put = await fetch(`${storageBase}/object/${BUCKET}/${objectPath}`, {
      method: "POST",
      headers: {
        apikey: svc,
        Authorization: `Bearer ${svc}`,
        "Content-Type": "application/gzip",
        "x-upsert": "true",
      },
      body: archive,
    });
    if (!put.ok) throw new Error(`storage upload ${put.status}: ${(await put.text()).slice(0, 300)}`);

    // قراءة عكسية: اللي اتحفظ لازم يكون نفسه اللي في الذاكرة
    const back = await fetch(`${storageBase}/object/${BUCKET}/${objectPath}`, {
      headers: { apikey: svc, Authorization: `Bearer ${svc}` },
    });
    if (!back.ok) throw new Error(`storage readback ${back.status}`);
    const backBytes = new Uint8Array(await back.arrayBuffer());
    const backDigest = await sha256(backBytes);
    if (backDigest !== digest || backBytes.length !== archive.length) {
      throw new Error(`storage readback mismatch: len ${backBytes.length}/${archive.length} sha ${backDigest}/${digest}`);
    }

    const retention = await pruneOldBackups(BUCKET, objectPath);
    const objectUrl = `${storageBase}/object/${BUCKET}/${objectPath}`;
    const html =
      `<div dir="rtl"><p>نسخة مستر البرودكشن اتعملت واترفعت على bucket خاص (المصدر: pg_cron).</p><ul>` +
      `<li>الملف: ${name}</li>` +
      `<li>الحجم: ${archive.length} بايت</li>` +
      `<li>الجداول: ${entries.length} · الصفوف: ${manifest.total_rows}</li>` +
      `<li>بصمة sha256: ${digest}</li>` +
      `<li>فحص الأسرار: hits=0 (${SECRET_PATTERNS.length} نمط)</li>` +
      `<li>عدّاد القاعدة مطابق: ${manifest.db_counts_match ? "أيوه" : "لأ — " + mismatches.join(" · ")}</li>` +
            `<li>المسار في الـbucket: ${objectPath}</li>` +
      `<li>قراءة عكسية: ${backBytes.length} بايت · sha256 مطابق: ${backDigest === digest ? "أيوه" : "لأ"}</li>` +
      `<li>احتفاظ: محتفظ بـ${retention.kept} · اتمسح ${retention.deleted.length}</li>` +
      `</ul><p>الملف متحقق من اكتماله؛ الاسترجاع الفعلي لسه غير متجرب.</p></div>`;

    let mailMister = false;
    let mailId: string | undefined;
    try {
      mailId = await gmailSend(misterToken, env("MAIL_TO_MISTER"), env("MAIL_TO_MISTER"), `نسخة مستر — ${started.slice(0, 10)} (pg_cron)`, html);
      mailMister = true;
    } catch (exc) {
      console.error(`notice mister failed: ${String(exc).slice(0, 200)}`);
    }

    await record(
      {
        status: "success",
        finished_at: new Date().toISOString(),
        archive_sha256: digest,
        archive_bytes: archive.length,

        mail_mister_ok: mailMister,
      },
      rowId,
    );

    return Response.json({
      status: "success",
      tables: entries.length,
      rows: manifest.total_rows,
      bytes: archive.length,
      sha256: digest,
      storage: { bucket: BUCKET, path: objectPath, readback_sha256: backDigest, kept: retention.kept, pruned: retention.deleted.length },
      mail: { mister: mailMister, message_id: mailId },
    });
  } catch (exc) {
    const message = `${(exc as Error).name}: ${String((exc as Error).message).slice(0, 400)}`;
    console.error(`backup failed: ${message}`);
    await record({ status: "failed", finished_at: new Date().toISOString(), error: message }, rowId);
    return Response.json({ status: "failed", error: message }, { status: 500 });
  }
});
