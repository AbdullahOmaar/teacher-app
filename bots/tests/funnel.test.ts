import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import {
  InMemoryFunnelStore, SupabaseFunnelStore, buildFunnelStore,
  summarizeFunnel, funnelReportText,
  type FunnelEvent, type FunnelStore,
} from '../mister/funnel.ts';
import { DemoMisterData, DEMO_TODAY } from '../mister/data.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { findButton, type BotReply } from '../core/interactive.ts';
import { WhatsAppMisterBot } from '../whatsapp/bot.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import { DemoPersonDirectory } from '../mister/roles.ts';

const DAY = DEMO_TODAY; // '2026-12-03'

const funnelGuide = (store: FunnelStore, channel: 'telegram' | 'whatsapp' = 'telegram') => {
  const data = new WritableDemoMisterData();
  const guide = new MisterGuide({ data, today: DEMO_TODAY, writes: data, writesEnabled: true, channel, funnel: store });
  return { guide, data };
};
const tap = (g: MisterGuide, s: GuideSession, data: string): BotReply => g.handleCallback(s, data);

const completeAddStudent = (g: MisterGuide, s: GuideSession): BotReply => {
  tap(g, s, 'flow:add_student');
  tap(g, s, 'pick:group:g1');
  g.handleText(s, 'طالب القمع');
  tap(g, s, 'pick:skip_phone');
  return tap(g, s, 'cfm:yes');
};

const completeAddGroup = (g: MisterGuide, s: GuideSession): BotReply => {
  tap(g, s, 'flow:add_group');
  g.handleText(s, 'مجموعة القمع');
  tap(g, s, 'pick:billing:monthly');
  tap(g, s, 'pick:price:300');
  tap(g, s, 'pick:day:1');
  tap(g, s, 'pick:time:0');
  tap(g, s, 'pick:cap:10');
  return tap(g, s, 'cfm:yes');
};

// ---------- guide instrumentation: started → completed ----------

test('funnel: add-student flow records started, one step per transition, and completed on confirm', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  const done = completeAddStudent(guide, s);
  assert.equal(done.intent, 'flow_done');
  const events = store.list();
  const byKind = (k: FunnelEvent['kind']) => events.filter((e) => e.kind === k);
  assert.equal(byKind('booking_started').length, 1);
  assert.equal(byKind('booking_started')[0].flow, 'add_student');
  assert.equal(byKind('booking_started')[0].step, 'add_student_group');
  // group → name → phone → confirm: three step transitions.
  assert.equal(byKind('booking_step').length, 3);
  assert.equal(byKind('booking_completed').length, 1);
  assert.equal(byKind('booking_abandoned').length, 0);
  for (const e of events) {
    assert.equal(e.teacherId, 't1');
    assert.equal(e.channel, 'telegram');
    assert.equal(e.day, DAY);
  }
  const sum = summarizeFunnel(events);
  assert.equal(sum.started, 1);
  assert.equal(sum.completed, 1);
  assert.equal(sum.completionRate, 1);
});

test('funnel: add-group flow completes with six recorded steps; add-session completes too', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  assert.equal(completeAddGroup(guide, s).intent, 'flow_done');
  tap(guide, s, 'flow:add_session');
  tap(guide, s, 'pick:sess:g1');
  tap(guide, s, 'pick:sessdate:0');
  tap(guide, s, 'pick:sesstime:0');
  assert.equal(tap(guide, s, 'cfm:yes').intent, 'flow_done');
  const sum = summarizeFunnel(store.list());
  assert.equal(sum.started, 2);
  assert.equal(sum.completed, 2);
  assert.equal(sum.byFlow.add_group.started, 1);
  assert.equal(sum.byFlow.add_group.completed, 1);
  assert.equal(store.list({ flow: 'add_group' }).filter((e) => e.kind === 'booking_step').length, 6);
  assert.equal(sum.byFlow.add_session.completed, 1);
});

test('funnel: a typed trigger phrase also records the start', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't9' };
  guide.handleText(s, 'أضف طالب');
  const started = store.list({ teacherId: 't9' }).filter((e) => e.kind === 'booking_started');
  assert.equal(started.length, 1);
  assert.equal(started[0].flow, 'add_student');
});

// ---------- abandonment: cancel + expiry ----------

test('funnel: explicit cancel mid-flow records abandoned with reason cancel', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  tap(guide, s, 'flow:add_group');
  guide.handleText(s, 'مجموعة هتتلغي');
  const r = tap(guide, s, 'nav:cancel');
  assert.equal(r.intent, 'flow_cancelled');
  const sum = summarizeFunnel(store.list());
  assert.equal(sum.started, 1);
  assert.equal(sum.completed, 0);
  assert.equal(sum.abandoned, 1);
  assert.equal(sum.abandonedByReason.cancel, 1);
  assert.equal(sum.completionRate, 0);
});

test('funnel: «لا» at the confirm step is an abandonment, not a completion', () => {
  const store = new InMemoryFunnelStore();
  const { guide, data } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  const before = data.students().length;
  tap(guide, s, 'flow:add_student');
  tap(guide, s, 'pick:group:g1');
  guide.handleText(s, 'طالب الرفض');
  tap(guide, s, 'pick:skip_phone');
  assert.equal(tap(guide, s, 'cfm:no').intent, 'flow_cancelled');
  assert.equal(data.students().length, before);
  const sum = summarizeFunnel(store.list());
  assert.equal(sum.completed, 0);
  assert.equal(sum.abandoned, 1);
  assert.equal(sum.abandonedByReason.cancel, 1);
});

test('funnel: idle expiry of an open flow records abandoned with reason expired', () => {
  let now = 1_000_000;
  const store = new InMemoryFunnelStore();
  const data = new WritableDemoMisterData();
  const guide = new MisterGuide({
    data, today: DEMO_TODAY, writes: data, writesEnabled: true,
    channel: 'whatsapp', funnel: store, now: () => now, flowTtlMs: 60_000,
  });
  const s: GuideSession = { teacherId: 't1' };
  tap(guide, s, 'flow:add_student');
  now += 61_000;
  const expired = guide.handleText(s, 'لسه هنا؟');
  assert.equal(expired.intent, 'session_expired');
  const sum = summarizeFunnel(store.list());
  assert.equal(sum.started, 1);
  assert.equal(sum.abandoned, 1);
  assert.equal(sum.abandonedByReason.expired, 1);
  assert.equal(store.list()[0].channel, 'whatsapp');
});

test('funnel: leaving via the menu with a flow open records an abandonment', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  tap(guide, s, 'flow:add_student');
  tap(guide, s, 'menu');
  const sum = summarizeFunnel(store.list());
  assert.equal(sum.abandoned, 1);
  assert.equal(sum.abandonedByReason.cancel, 1);
});

test('funnel: non-booking flows (ask-student, report compare) are never measured', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  tap(guide, s, 'cap:ask_student');
  guide.handleText(s, 'كريم ناصر');
  tap(guide, s, 'cap:reports');
  tap(guide, s, 'rep:start_compare');
  tap(guide, s, 'nav:cancel');
  assert.equal(store.list().length, 0);
});

// ---------- isolation + attribution guards ----------

test('funnel: two teachers on one store stay fully separate', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const a: GuideSession = { teacherId: 't1' };
  const b: GuideSession = { teacherId: 't2' };
  completeAddStudent(guide, a);
  tap(guide, b, 'flow:add_student');
  tap(guide, b, 'nav:cancel');
  const sumA = summarizeFunnel(store.list({ teacherId: 't1' }));
  const sumB = summarizeFunnel(store.list({ teacherId: 't2' }));
  assert.equal(sumA.completed, 1);
  assert.equal(sumA.abandoned, 0);
  assert.equal(sumB.completed, 0);
  assert.equal(sumB.abandoned, 1);
  assert.ok(store.list().every((e) => e.teacherId === 't1' || e.teacherId === 't2'));
});

test('funnel: no teacher id on the session (or no channel) records nothing, flows unchanged', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const anon: GuideSession = {};
  assert.equal(completeAddStudent(guide, anon).intent, 'flow_done');
  assert.equal(store.list().length, 0);

  const data = new WritableDemoMisterData();
  const noChannel = new MisterGuide({ data, today: DEMO_TODAY, writes: data, writesEnabled: true, funnel: store });
  const s: GuideSession = { teacherId: 't1' };
  assert.equal(completeAddStudent(noChannel, s).intent, 'flow_done');
  assert.equal(store.list().length, 0);
});

test('funnel: a guide without a store behaves exactly as before (no funnel button, flows work)', () => {
  const data = new WritableDemoMisterData();
  const guide = new MisterGuide({ data, today: DEMO_TODAY, writes: data, writesEnabled: true, channel: 'telegram' });
  const s: GuideSession = { teacherId: 't1' };
  const reports = tap(guide, s, 'cap:reports');
  assert.equal(findButton(reports, 'rep:start_funnel'), undefined);
  assert.equal(completeAddStudent(guide, s).intent, 'flow_done');
});

// ---------- report surface ----------

test('funnel report: the reports menu shows the funnel and it reports the teacher’s own numbers', () => {
  const store = new InMemoryFunnelStore();
  const { guide } = funnelGuide(store);
  const s: GuideSession = { teacherId: 't1' };
  completeAddStudent(guide, s);
  tap(guide, s, 'flow:add_group');
  tap(guide, s, 'nav:cancel');
  // Another teacher's activity must not leak into this report.
  const other: GuideSession = { teacherId: 't2' };
  completeAddGroup(guide, other);

  const reports = tap(guide, s, 'cap:reports');
  assert.ok(findButton(reports, 'rep:start_funnel'));
  const r = tap(guide, s, 'rep:start_funnel');
  assert.equal(r.intent, 'funnel_summary');
  assert.match(r.text, /بدأت 2/);
  assert.match(r.text, /اكتملت 1 \(50٪\)/);
  assert.match(r.text, /اتسابت 1 \(إلغاء 1/);
  assert.match(r.text, /إضافة طالب: بدأت 1 · اكتملت 1/);
});

test('funnel report text: an empty funnel says so plainly; rates are never invented', () => {
  assert.match(funnelReportText(summarizeFunnel([]), 'النهارده'), /مفيش عمليات بدأت لسه/);
  assert.equal(summarizeFunnel([]).completionRate, null);
});

// ---------- aggregation ----------

test('summarize: filters by day range, channel and flow; per-bucket rates', () => {
  const store = new InMemoryFunnelStore();
  const rec = (e: Partial<FunnelEvent>) => store.record({
    teacherId: e.teacherId ?? 't1',
    channel: e.channel ?? 'telegram',
    day: e.day ?? '2026-12-03',
    flow: e.flow ?? 'add_student',
    kind: e.kind ?? 'booking_started',
    ...(e.step ? { step: e.step } : {}),
    ...(e.reason ? { reason: e.reason } : {}),
  });
  rec({});
  rec({ kind: 'booking_completed' });
  rec({ day: '2026-12-04' });
  rec({ day: '2026-12-04', kind: 'booking_abandoned', reason: 'expired' });
  rec({ channel: 'whatsapp', flow: 'add_group' });
  rec({ channel: 'whatsapp', flow: 'add_group', kind: 'booking_completed' });
  rec({ teacherId: 't2' });

  const all = summarizeFunnel(store.list());
  assert.equal(all.started, 4);
  assert.equal(all.completed, 2);
  assert.equal(all.abandoned, 1);
  assert.equal(all.completionRate, 2 / 4);

  const day2 = summarizeFunnel(store.list(), { day: '2026-12-04' });
  assert.equal(day2.started, 1);
  assert.equal(day2.abandonedByReason.expired, 1);

  const range = summarizeFunnel(store.list(), { fromDay: '2026-12-03', toDay: '2026-12-04', channel: 'whatsapp' });
  assert.equal(range.started, 1);
  assert.equal(range.byFlow.add_group.completionRate, 1);
  assert.equal(range.byChannel.telegram.started, 0);

  const t1Only = summarizeFunnel(store.list(), { teacherId: 't1' });
  assert.equal(t1Only.started, 3);
});

// ---------- env wiring / no-config behavior ----------

test('buildFunnelStore: no config returns a working in-memory store', async () => {
  const store = await buildFunnelStore({});
  store.record({ teacherId: 't1', channel: 'telegram', day: DAY, flow: 'add_student', kind: 'booking_started' });
  assert.equal(store.list().length, 1);
  await store.flush();
});

test('buildFunnelStore: a Supabase URL without its token fails loud at startup', async () => {
  await assert.rejects(
    () => buildFunnelStore({ MISTER_FUNNEL_SUPABASE_URL: 'https://demo-project.supabase.co' }),
    /requires MISTER_FUNNEL_SUPABASE_ANON_KEY and MISTER_FUNNEL_SUPABASE_TOKEN/,
  );
});

// ---------- Supabase store (fake fetch; no network) ----------

const SUPA_URL = 'https://demo-project.supabase.co';
const supaCfg = (fetchImpl: typeof fetch, onError?: (e: Error) => void) => ({
  url: SUPA_URL, anonKey: 'anon', accessToken: 'token',
  allowedHosts: ['demo-project.supabase.co'], fetchImpl, ...(onError ? { onError } : {}),
});

test('supabase funnel store: host allow-list and token are enforced', () => {
  const f = (async () => new Response('[]')) as unknown as typeof fetch;
  assert.throws(() => new SupabaseFunnelStore({ ...supaCfg(f), url: 'https://evil.example.co' }), /host not allowed/);
  assert.throws(() => new SupabaseFunnelStore({ ...supaCfg(f), accessToken: '' }), /missing access token/);
});

test('supabase funnel store: load snapshots valid rows and skips corrupt ones', async () => {
  const rows = [
    { teacher_id: 't1', channel: 'telegram', day: DAY, flow: 'add_student', kind: 'booking_started', step: 'add_student_group', reason: null },
    { teacher_id: 't1', channel: 'telegram', day: DAY, flow: 'add_student', kind: 'booking_abandoned', step: null, reason: 'cancel' },
    { teacher_id: 't1', channel: 'smoke-signal', day: DAY, flow: 'add_student', kind: 'booking_started', step: null, reason: null },
    { teacher_id: '', channel: 'telegram', day: DAY, flow: 'add_student', kind: 'booking_started', step: null, reason: null },
    { teacher_id: 't2', channel: 'whatsapp', day: 'not-a-day', flow: 'add_group', kind: 'booking_started', step: null, reason: null },
  ];
  const f = (async () => new Response(JSON.stringify(rows))) as unknown as typeof fetch;
  const store = new SupabaseFunnelStore(supaCfg(f));
  await store.load();
  const events = store.list();
  assert.equal(events.length, 2);
  assert.equal(events[1].reason, 'cancel');
});

test('supabase funnel store: record posts exactly the abstract event columns — no text, no payload', async () => {
  const posts: { url: string; body: Record<string, unknown> }[] = [];
  const f = (async (url: string, init?: { method?: string; body?: string }) => {
    if (init?.method === 'POST') {
      posts.push({ url, body: JSON.parse(init.body ?? '{}') as Record<string, unknown> });
      return new Response(null, { status: 201 });
    }
    return new Response('[]');
  }) as unknown as typeof fetch;
  const store = new SupabaseFunnelStore(supaCfg(f));
  store.record({ teacherId: 't1', channel: 'telegram', day: DAY, flow: 'add_group', kind: 'booking_started', step: 'add_group_name' });
  // Visible in the local snapshot synchronously, before any flush.
  assert.equal(store.list().length, 1);
  await store.flush();
  assert.equal(posts.length, 1);
  assert.ok(posts[0].url.endsWith('/rest/v1/bot_funnel_events'));
  assert.deepEqual(
    Object.keys(posts[0].body).sort(),
    ['channel', 'day', 'flow', 'kind', 'reason', 'step', 'teacher_id'],
  );
  assert.equal(posts[0].body.teacher_id, 't1');
  assert.equal(posts[0].body.reason, null);
});

test('supabase funnel store: a failing insert is reported via onError and never throws into the flow', async () => {
  const errors: Error[] = [];
  const f = (async (_url: string, init?: { method?: string }) => {
    if (init?.method === 'POST') return new Response('nope', { status: 500 });
    return new Response('[]');
  }) as unknown as typeof fetch;
  const store = new SupabaseFunnelStore(supaCfg(f, (e) => errors.push(e)));
  store.record({ teacherId: 't1', channel: 'telegram', day: DAY, flow: 'add_student', kind: 'booking_started' });
  await store.flush();
  assert.equal(errors.length, 1);
  assert.match(errors[0].message, /HTTP 500/);
  assert.equal(store.list().length, 1); // the event survives in the snapshot
});

// ---------- channel end-to-end: WhatsApp identity → measured teacher funnel ----------

test('whatsapp end-to-end: the verified teacher’s flow is measured under his id on the whatsapp channel', async () => {
  const store = new InMemoryFunnelStore();
  const data = new WritableDemoMisterData();
  const bot = new WhatsAppMisterBot({
    data, writes: data, today: DEMO_TODAY,
    directory: new DemoTeacherDirectory(), persons: new DemoPersonDirectory(),
    funnel: store,
  });
  const from = DEMO_TEACHER.phone; // teacher t1 — verifies silently from the sender number
  const first = await bot.handle({ from, text: 'سلام عليكم' });
  assert.equal(first.intent, 'identity_verified');
  await bot.handle({ from, callbackData: 'flow:add_student' });
  await bot.handle({ from, callbackData: 'pick:group:g1' });
  await bot.handle({ from, text: 'طالب واتساب' });
  await bot.handle({ from, callbackData: 'pick:skip_phone' });
  const done = await bot.handle({ from, callbackData: 'cfm:yes' });
  assert.equal(done.intent, 'flow_done');
  const sum = summarizeFunnel(store.list(), { teacherId: DEMO_TEACHER.id, channel: 'whatsapp' });
  assert.equal(sum.started, 1);
  assert.equal(sum.completed, 1);
  assert.equal(sum.byChannel.telegram.started, 0);
  // The dataset the read-only demo guide uses is untouched by the write.
  assert.equal(new DemoMisterData().students().some((x) => x.name === 'طالب واتساب'), false);
});
