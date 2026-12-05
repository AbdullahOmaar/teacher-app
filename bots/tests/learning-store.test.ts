import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  InMemoryLearningStore, SupabaseLearningStore, parseTeacherLearning, buildLearningStore,
  type TeacherLearning,
} from '../mister/learning-store.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DEMO_TODAY } from '../mister/data.ts';
import { TelegramMisterBot } from '../telegram/bot.ts';
import { DemoPersonDirectory } from '../mister/roles.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';

// ---------------------------------------------------------------------------
// Durable per-teacher learning: PR #321's signals (text-signature →
// intent corrections + intent pick counts) persisted per verified
// teacher. Save → new session → load, cumulative updates, strict
// teacher isolation, and no-config = the old session-scoped behavior.
// ---------------------------------------------------------------------------

const guideWith = (store?: InMemoryLearningStore) =>
  new MisterGuide({ data: new WritableDemoMisterData(), today: DEMO_TODAY, learningStore: store });

/** Session 1 for teacher A: the ambiguous ask clarifies, the tap teaches late_today. */
function teachLateToday(guide: MisterGuide, teacherId: string): GuideSession {
  const s: GuideSession = { teacherId };
  assert.equal(guide.handleText(s, 'مين اتأخر؟').intent, 'clarify');
  assert.equal(guide.handleCallback(s, 'clar:late_today').intent, 'late_today');
  return s;
}

// ---------- the store itself ----------

test('in-memory store: record → get round-trips, and callers cannot mutate the snapshot', () => {
  const store = new InMemoryLearningStore();
  assert.equal(store.get('tA'), undefined);
  store.record('tA', { learned: { 'اتاخر|مين': 'late_today' }, picks: { late_today: 1 } });
  const got: TeacherLearning = store.get('tA')!;
  got.learned['x'] = 'count';
  got.picks.late_today = 99;
  // Mutating the returned object must not reach the stored snapshot.
  assert.deepEqual(store.get('tA'), { learned: { 'اتاخر|مين': 'late_today' }, picks: { late_today: 1 } });
});

test('in-memory store: teachers are isolated — a record for A is invisible to B', () => {
  const store = new InMemoryLearningStore();
  store.record('tA', { learned: { 'اتاخر|مين': 'late_today' }, picks: { late_today: 2 } });
  assert.equal(store.get('tB'), undefined);
  store.record('tB', { learned: {}, picks: { count: 1 } });
  assert.deepEqual(store.get('tA')!.picks, { late_today: 2 });
  assert.deepEqual(store.get('tB')!.picks, { count: 1 });
});

test('parseTeacherLearning: only string corrections and positive pick counts survive', () => {
  assert.deepEqual(
    parseTeacherLearning({ learned: { a: 'count', b: 3, c: '' }, picks: { count: 2, x: -1, y: 'a', z: 1.9 } }),
    { learned: { a: 'count' }, picks: { count: 2, z: 1 } },
  );
  assert.equal(parseTeacherLearning(null), undefined);
  assert.equal(parseTeacherLearning('nope'), undefined);
  assert.equal(parseTeacherLearning([1, 2]), undefined);
  assert.deepEqual(parseTeacherLearning({}), { learned: {}, picks: {} });
});

// ---------- guide integration: save → new session → load ----------

test('persistence: a correction learned in one session routes directly in a NEW session', () => {
  const store = new InMemoryLearningStore();
  const guide = guideWith(store);
  teachLateToday(guide, 'tA');
  // The durable row now holds the correction for tA only.
  assert.deepEqual(Object.values(store.get('tA')!.learned), ['late_today']);
  // A brand-new session object for the same teacher: no clarify again.
  const s2: GuideSession = { teacherId: 'tA' };
  assert.equal(guide.handleText(s2, 'مين اتأخر؟').intent, 'late_today');
});

test('persistence: updates accumulate — a second correction joins the first across sessions', () => {
  const store = new InMemoryLearningStore();
  const guide = guideWith(store);
  teachLateToday(guide, 'tA');
  // Second session, second ambiguity («الفلوس»): teach collection_summary.
  const s2: GuideSession = { teacherId: 'tA' };
  assert.equal(guide.handleText(s2, 'الفلوس').intent, 'clarify');
  assert.equal(guide.handleCallback(s2, 'clar:collection_summary').intent, 'collection_summary');
  // Third session: BOTH corrections are live.
  const s3: GuideSession = { teacherId: 'tA' };
  assert.equal(guide.handleText(s3, 'مين اتأخر؟').intent, 'late_today');
  assert.equal(guide.handleText(s3, 'الفلوس').intent, 'collection_summary');
  assert.equal(Object.keys(store.get('tA')!.learned).length, 2);
});

test('persistence: pick counts survive — a fresh session resolves the tie silently', () => {
  const store = new InMemoryLearningStore();
  const guide = guideWith(store);
  // Two capability taps for late_payers in session 1 (a confirmed signal).
  const s1: GuideSession = { teacherId: 'tA' };
  guide.handleCallback(s1, 'cap:late_payers');
  guide.handleCallback(s1, 'cap:late_payers');
  assert.deepEqual(store.get('tA')!.picks, { late_payers: 2 });
  // Fresh session: the ≥2-picks rule resolves «مين اتأخر؟» without asking.
  const s2: GuideSession = { teacherId: 'tA' };
  assert.equal(guide.handleText(s2, 'مين اتأخر؟').intent, 'late_payers');
});

test('isolation: teacher B never inherits teacher A\u2019s learning', () => {
  const store = new InMemoryLearningStore();
  const guide = guideWith(store);
  teachLateToday(guide, 'tA');
  // Same guide, same store — a session verified as teacher B clarifies again.
  const sB: GuideSession = { teacherId: 'tB' };
  assert.equal(guide.handleText(sB, 'مين اتأخر؟').intent, 'clarify');
  assert.equal(store.get('tB'), undefined); // nothing was written for B by A's session
});

test('isolation: a session with no verified teacher id neither reads nor writes learning', () => {
  const store = new InMemoryLearningStore();
  const guide = guideWith(store);
  teachLateToday(guide, 'tA');
  const anon: GuideSession = {}; // unverified / legacy session: no teacherId
  assert.equal(guide.handleText(anon, 'مين اتأخر؟').intent, 'clarify');
  guide.handleCallback(anon, 'clar:late_today');
  assert.deepEqual(Object.keys(store.get('tA')!.learned).length, 1); // unchanged, and no new row appeared
});

test('no store configured: learning stays session-scoped, exactly the #321 behavior', () => {
  const guide = guideWith(undefined);
  const s1: GuideSession = { teacherId: 'tA' };
  assert.equal(guide.handleText(s1, 'مين اتأخر؟').intent, 'clarify');
  assert.equal(guide.handleCallback(s1, 'clar:late_today').intent, 'late_today');
  assert.equal(guide.handleText(s1, 'مين اتأخر؟').intent, 'late_today'); // same session remembers
  const s2: GuideSession = { teacherId: 'tA' };
  assert.equal(guide.handleText(s2, 'مين اتأخر؟').intent, 'clarify'); // new session forgets
});

// ---------- channel level: same teacher, new chat = new session ----------

test('telegram: a teacher\u2019s correction survives into a different chat session', () => {
  const store = new InMemoryLearningStore();
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({
    data, writes: data, today: DEMO_TODAY,
    directory: new DemoTeacherDirectory(), persons: new DemoPersonDirectory(), learningStore: store,
  });
  // Chat 601: verify as the demo teacher and teach the correction.
  const chatA = 601;
  assert.equal(bot.handleContact(chatA, chatA, { phone_number: DEMO_TEACHER.phone, user_id: chatA }).intent, 'identity_verified');
  assert.equal(bot.handleText(chatA, 'مين اتأخر؟').intent, 'clarify');
  assert.equal(bot.handleCallback(chatA, 'clar:late_today').intent, 'late_today');
  // Chat 602: the same teacher on a new chat (new session object) — the
  // correction is already there; the other direction (a stranger chat)
  // would still clarify, by the isolation tests above.
  const chatB = 602;
  assert.equal(bot.handleContact(chatB, chatB, { phone_number: DEMO_TEACHER.phone, user_id: chatB }).intent, 'identity_verified');
  assert.equal(bot.handleText(chatB, 'مين اتأخر؟').intent, 'late_today');
});

// ---------- Supabase store (adapter pattern, fake fetch) ----------

type Captured = { url: string; method: string; headers: Record<string, string>; body?: string };
function fakeSupabase(rows: Record<string, unknown>[], failWrites = false) {
  const calls: Captured[] = [];
  const f = (async (url: string, init: RequestInit) => {
    const headers = (init.headers ?? {}) as Record<string, string>;
    calls.push({ url, method: init.method ?? 'GET', headers, body: init.body as string | undefined });
    if ((init.method ?? 'GET') === 'POST') {
      return failWrites ? new Response('boom', { status: 500 }) : new Response('', { status: 201 });
    }
    return new Response(JSON.stringify(rows));
  }) as unknown as typeof fetch;
  return { f, calls };
}

const SB_CFG = {
  url: 'https://demo-project.supabase.co', anonKey: 'anon', accessToken: 'write-token',
  allowedHosts: ['demo-project.supabase.co'],
};

test('supabase store: load() snapshots rows per teacher; bad rows are skipped, payloads sanitized', async () => {
  const { f } = fakeSupabase([
    { teacher_id: 'tA', learned: { 'اتاخر|مين': 'late_today', bad: 7 }, picks: { late_today: 2 } },
    { teacher_id: 'tB', learned: {}, picks: { count: 3 } },
    { learned: { x: 'count' }, picks: {} }, // no teacher id — unusable
    { teacher_id: 42, learned: {}, picks: {} }, // non-string id — unusable
  ]);
  const store = new SupabaseLearningStore({ ...SB_CFG, fetchImpl: f });
  await store.load();
  assert.deepEqual(store.get('tA'), { learned: { 'اتاخر|مين': 'late_today' }, picks: { late_today: 2 } });
  assert.deepEqual(store.get('tB'), { learned: {}, picks: { count: 3 } });
  assert.equal(store.get('tC'), undefined);
});

test('supabase store: record() updates the snapshot at once and upserts the teacher\u2019s own row', async () => {
  const { f, calls } = fakeSupabase([]);
  const store = new SupabaseLearningStore({ ...SB_CFG, fetchImpl: f });
  await store.load();
  store.record('tA', { learned: { 'اتاخر|مين': 'late_today' }, picks: { late_today: 1 } });
  // Snapshot first: the guide never waits on the network.
  assert.deepEqual(store.get('tA')!.learned, { 'اتاخر|مين': 'late_today' });
  await store.flush();
  const post = calls.find((c) => c.method === 'POST')!;
  assert.ok(post.url.endsWith('/rest/v1/bot_teacher_learning'));
  assert.match(post.headers.prefer, /resolution=merge-duplicates/);
  const body = JSON.parse(post.body!) as Record<string, unknown>[];
  assert.equal(body[0].teacher_id, 'tA');
  assert.deepEqual(body[0].learned, { 'اتاخر|مين': 'late_today' });
  assert.deepEqual(body[0].picks, { late_today: 1 });
});

test('supabase store: a failed upsert is reported via onError and never thrown into the reply path', async () => {
  const { f } = fakeSupabase([], true);
  const errors: Error[] = [];
  const store = new SupabaseLearningStore({ ...SB_CFG, fetchImpl: f, onError: (e) => errors.push(e) });
  await store.load();
  store.record('tA', { learned: { 'اتاخر|مين': 'late_today' }, picks: {} });
  await store.flush();
  assert.equal(errors.length, 1);
  assert.match(errors[0].message, /HTTP 500/);
  // The snapshot still serves the session despite the storage outage.
  assert.deepEqual(store.get('tA')!.learned, { 'اتاخر|مين': 'late_today' });
});

test('supabase store: refuses a host outside the allow-list and a missing token', () => {
  assert.throws(
    () => new SupabaseLearningStore({ ...SB_CFG, url: 'https://prod.example.co', fetchImpl: (async () => new Response('[]')) as unknown as typeof fetch }),
    /not allowed/,
  );
  assert.throws(() => new SupabaseLearningStore({ ...SB_CFG, accessToken: '' }), /missing access token/);
});

// ---------- env wiring ----------

test('buildLearningStore: no env = no store (feature off); URL without keys fails loudly', async () => {
  assert.equal(await buildLearningStore({}), undefined);
  assert.equal(await buildLearningStore({ MISTER_LEARNING_SUPABASE_URL: '' }), undefined);
  await assert.rejects(
    buildLearningStore({ MISTER_LEARNING_SUPABASE_URL: 'https://demo-project.supabase.co' }),
    /requires MISTER_LEARNING_SUPABASE_ANON_KEY and MISTER_LEARNING_SUPABASE_TOKEN/,
  );
});
