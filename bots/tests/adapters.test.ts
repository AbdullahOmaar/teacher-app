import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseCsv, ImportedMisterData } from '../mister/import.ts';
import { SupabaseMisterData, type SupabaseConfig } from '../mister/supabase.ts';
import { MisterBot } from '../mister/bot.ts';

test('csv parser: quotes, commas, CRLF, BOM', () => {
  const r = parseCsv('\uFEFFid,name\r\n1,"a, b"\r\n2,"say ""hi"""\r\n');
  assert.deepEqual(r, [{ id: '1', name: 'a, b' }, { id: '2', name: 'say "hi"' }]);
});
test('fixture csv dir loads and bot answers from it', () => {
  const d = ImportedMisterData.fromCsvDir(new URL('../fixtures/csv', import.meta.url).pathname);
  const bot = new MisterBot({ data: d, today: '2026-12-03' });
  assert.match(bot.reply('مين متأخر في الدفع').text, /الإجمالي: 600/);
  assert.match(bot.reply('مين غايب النهارده').text, /مريم خالد/);
});
const base = { students: [{ id: 's1', name: 'x', group_id: 'g1' }], groups: [{ id: 'g1', name: 'g', capacity: 5, day: 1, time: '1' }], invoices: [], attendance: [] };
test('import rejects bad rows', () => {
  assert.throws(() => new ImportedMisterData({ ...base, students: [{ id: 's1', name: 'x', group_id: 'nope' }] }), /unknown group/);
  assert.throws(() => new ImportedMisterData({ ...base, invoices: [{ student_id: 's1', month: 'm', amount: -5, paid: 0, due: '2026-12-01' }] }), /bad number/);
  assert.throws(() => new ImportedMisterData({ ...base, attendance: [{ student_id: 's1', date: '2026-12-03', status: 'maybe' }] }), /status/);
  assert.throws(() => new ImportedMisterData({ ...base, attendance: [{ student_id: 'zz', date: '2026-12-03', status: 'present' }] }), /unknown student/);
  assert.throws(() => new ImportedMisterData({ ...base, invoices: [{ student_id: 's1', month: 'm', amount: 5, paid: 0, due: 'yesterday' }] }), /bad date/);
});

function cfg(fetchImpl: typeof fetch, url = 'https://demo.example.supabase.co'): SupabaseConfig {
  const m = (table: string, cols: Record<string, string>) => ({ table, columns: cols });
  return {
    url, anonKey: 'anon', accessToken: 'tok', allowedHosts: ['demo.example.supabase.co'], fetchImpl, pageSize: 2,
    tables: {
      students: m('students', { id: 'id', name: 'full_name', group_id: 'group_id', phone: 'phone' }),
      groups: m('groups', { id: 'id', name: 'name', capacity: 'capacity', day: 'weekday', time: 'start_time' }),
      invoices: m('invoices', { student_id: 'student_id', month: 'month', amount: 'amount', paid: 'paid_amount', due: 'due_date' }),
      attendance: m('attendance', { student_id: 'student_id', date: 'session_date', status: 'status' }),
    },
  };
}
test('supabase adapter: maps columns, paginates, GET only, sends auth', async () => {
  const calls: { url: string; method?: string; headers: Record<string, string> }[] = [];
  const rows: Record<string, Record<string, unknown>[]> = {
    students: [{ id: 's1', full_name: 'أحمد', group_id: 'g1', phone: '1' }, { id: 's2', full_name: 'مريم', group_id: 'g1', phone: '2' }, { id: 's3', full_name: 'يوسف', group_id: 'g1', phone: '3' }],
    groups: [{ id: 'g1', name: 'G', capacity: 9, weekday: 4, start_time: '5 م' }],
    invoices: [{ student_id: 's2', month: '2026-12', amount: 400, paid_amount: 0, due_date: '2026-12-01T00:00:00Z' }],
    attendance: [{ student_id: 's2', session_date: '2026-12-03', status: 'absent' }],
  };
  const f = (async (url: string, init: RequestInit) => {
    calls.push({ url, method: init.method, headers: init.headers as Record<string, string> });
    const table = decodeURIComponent(url.split('/rest/v1/')[1].split('?')[0]);
    const [from, to] = (init.headers as Record<string, string>).range.split('-').map(Number);
    return new Response(JSON.stringify(rows[table].slice(from, to + 1)), { status: 200 });
  }) as unknown as typeof fetch;
  const d = new SupabaseMisterData(cfg(f)); await d.load();
  assert.equal(d.students().length, 3);                 // 2 pages for students
  assert.ok(calls.every((c) => c.method === 'GET'));
  assert.ok(calls.every((c) => c.headers.authorization === 'Bearer tok' && c.headers.apikey === 'anon'));
  const bot = new MisterBot({ data: d, today: '2026-12-03' });
  assert.match(bot.reply('مين متأخر في الدفع').text, /مريم: باقي 400/);
});
test('supabase adapter refuses non-allowlisted host and HTTP errors surface', async () => {
  assert.throws(() => new SupabaseMisterData(cfg(fetch, 'https://prod.example.supabase.co')), /not allowed/);
  const f = (async () => new Response('x', { status: 401 })) as unknown as typeof fetch;
  await assert.rejects(new SupabaseMisterData(cfg(f)).load(), /401/);
});
test('supabase adapter: unusable before load', () => {
  const d = new SupabaseMisterData(cfg(fetch)); assert.throws(() => d.students(), /load/);
});

import { supabaseFromEnv } from '../mister/config.ts';
import { readFileSync } from 'node:fs';
const schemaRead = (p: string) => JSON.parse(readFileSync(p, 'utf8'));
const goodEnv = {
  MISTER_SUPABASE_URL: 'https://demo.example.supabase.co/', MISTER_SUPABASE_ANON_KEY: 'a', MISTER_SUPABASE_TOKEN: 't',
  MISTER_ALLOWED_HOSTS: 'demo.example.supabase.co', MISTER_SCHEMA_JSON: new URL('../fixtures/schema.example.json', import.meta.url).pathname,
};
test('config: refuses without test-only confirmation', () => {
  assert.throws(() => supabaseFromEnv(goodEnv, schemaRead), /not confirmed/);
});
test('config: refuses missing env, bad schema, disallowed host', () => {
  const ok = { ...goodEnv, MISTER_DATA_CONFIRMED_TEST_ONLY: 'yes' };
  assert.throws(() => supabaseFromEnv({ ...ok, MISTER_SUPABASE_TOKEN: '' }, schemaRead), /MISTER_SUPABASE_TOKEN/);
  assert.throws(() => supabaseFromEnv(ok, () => ({ students: {} })), /schema missing/);
  assert.throws(() => supabaseFromEnv({ ...ok, MISTER_ALLOWED_HOSTS: 'other.example.com' }, schemaRead), /not allowed/);
});
test('config: builds adapter, fetches nothing until load()', () => {
  let calls = 0; const f = (async () => { calls++; return new Response('[]'); }) as unknown as typeof fetch;
  const d = supabaseFromEnv({ ...goodEnv, MISTER_DATA_CONFIRMED_TEST_ONLY: 'yes' }, schemaRead, f);
  assert.equal(calls, 0); assert.throws(() => d.students(), /load/);
});
