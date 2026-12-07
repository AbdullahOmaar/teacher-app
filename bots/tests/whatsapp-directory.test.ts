import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  SupabasePersonDirectory, buildLayeredDirectories,
} from '../mister/directory-source.ts';
import { rolesOf } from '../mister/roles.ts';
import { DEMO_TEACHER } from '../whatsapp/identity.ts';
import { buildWhatsAppBot } from '../whatsapp/run.ts';

// Invented fixtures only — no real names or numbers anywhere in this file.
const TEACHER_ROWS = [
  { id: 'uuid-t1', display_name: 'مدرس القاعدة التجريبي', phone: '01011112222' },
  // Multi-role: this teacher's number is also a guardian_phone below.
  { id: 'uuid-t2', display_name: 'مدرس وولي أمر', phone: '+20 103 333 4444' },
  { id: 'uuid-bad', display_name: 'صف تالف', phone: '123' },
];
const STUDENT_ROWS = [
  { id: 'uuid-s1', name: 'طالب أول', phone: '01055556666', guardian_name: 'ولي أول', guardian_phone: '01077778888' },
  { id: 'uuid-s2', name: 'طالب تاني', phone: null, guardian_name: 'ولي أول', guardian_phone: '01077778888' },
  { id: 'uuid-s3', name: 'ابن المدرس', phone: null, guardian_name: 'مدرس وولي أمر', guardian_phone: '01033334444' },
  { id: 'uuid-s4', name: 'طالب ولي تاني', phone: null, guardian_name: 'ولي تاني', guardian_phone: '01099990000' },
];

const HOST = 'demo-project.supabase.co';
const fakeFetch = (async (url: string) => {
  if (url.includes('/teachers?')) return new Response(JSON.stringify(TEACHER_ROWS));
  if (url.includes('/students?')) return new Response(JSON.stringify(STUDENT_ROWS));
  return new Response('[]', { status: 404 });
}) as unknown as typeof fetch;

const CFG = {
  url: `https://${HOST}`, anonKey: 'anon', accessToken: 'token',
  allowedHosts: [HOST], fetchImpl: fakeFetch,
};

const loaded = async () => {
  const dir = new SupabasePersonDirectory(CFG);
  await dir.load();
  return dir;
};

// ---------- Supabase person directory: one source per role ----------

test('supabase person directory: teacher resolves from teachers.phone (stored format normalized)', async () => {
  const dir = await loaded();
  const p = dir.findByPhone('201011112222');
  assert.equal(p?.teacherId, 'uuid-t1');
  assert.equal(p?.name, 'مدرس القاعدة التجريبي');
  assert.deepEqual(p?.childrenIds, []);
  // Lookups are canonical-only, like every directory.
  assert.equal(dir.findByPhone('01011112222'), undefined);
});

test('supabase person directory: student resolves from students.phone', async () => {
  const dir = await loaded();
  const p = dir.findByPhone('201055556666');
  assert.equal(p?.studentId, 'uuid-s1');
  assert.equal(p?.teacherId, undefined);
  assert.deepEqual(rolesOf(p!), ['student']);
});

test('supabase person directory: guardian collects exactly his own children — isolation between guardians', async () => {
  const dir = await loaded();
  const g1 = dir.findByPhone('201077778888');
  assert.deepEqual([...(g1?.childrenIds ?? [])].sort(), ['uuid-s1', 'uuid-s2']);
  assert.equal(g1?.name, 'ولي أول');
  assert.deepEqual(rolesOf(g1!), ['guardian']);
  // The second guardian sees only his own child — never the first guardian's.
  const g2 = dir.findByPhone('201099990000');
  assert.deepEqual(g2?.childrenIds, ['uuid-s4']);
  // A student's own number is not a guardian of anyone.
  assert.deepEqual(dir.findByPhone('201055556666')?.childrenIds, []);
});

test('supabase person directory: one number across tables merges into a multi-role profile', async () => {
  const dir = await loaded();
  const p = dir.findByPhone('201033334444');
  assert.equal(p?.teacherId, 'uuid-t2');
  assert.deepEqual(p?.childrenIds, ['uuid-s3']);
  assert.deepEqual(rolesOf(p!), ['teacher', 'guardian']);
  // Teacher display name wins over the guardian_name on the student row.
  assert.equal(p?.name, 'مدرس وولي أمر');
});

test('supabase person directory: un-normalizable and null phones are skipped, never crash', async () => {
  const dir = await loaded();
  assert.equal(dir.findByPhone('20123'), undefined);
  assert.equal(dir.findByPhone('209999999999'), undefined);
});

test('supabase person directory: refuses a host outside the allow-list and a missing token', () => {
  assert.throws(
    () => new SupabasePersonDirectory({ ...CFG, url: 'https://prod.example.co' }),
    /not allowed/,
  );
  assert.throws(
    () => new SupabasePersonDirectory({ ...CFG, accessToken: '' }),
    /missing access token/,
  );
});

// ---------- env wiring through buildLayeredDirectories ----------

const SUPABASE_ENV = {
  MISTER_DIRECTORY_SUPABASE_URL: `https://${HOST}`,
  MISTER_DIRECTORY_SUPABASE_ANON_KEY: 'anon',
  MISTER_DIRECTORY_SUPABASE_TOKEN: 'token',
  MISTER_DIRECTORY_ALLOWED_HOSTS: HOST,
};

test('buildLayeredDirectories: supabase env wires all roles; demo stays as fallback', async () => {
  const dirs = await buildLayeredDirectories(SUPABASE_ENV, fakeFetch);
  assert.equal(dirs.persons.findByPhone('201011112222')?.teacherId, 'uuid-t1');
  assert.equal(dirs.persons.findByPhone('201055556666')?.studentId, 'uuid-s1');
  assert.deepEqual(dirs.persons.findByPhone('201077778888')?.childrenIds.sort(), ['uuid-s1', 'uuid-s2']);
  assert.equal(dirs.teachers.findByPhone('201011112222')?.id, 'uuid-t1');
  // Demo fallback is untouched underneath.
  assert.equal(dirs.persons.findByPhone(DEMO_TEACHER.phone)?.teacherId, 't1');
});

test('buildLayeredDirectories: no env = demo only (supabase numbers do not resolve)', async () => {
  const dirs = await buildLayeredDirectories({}, fakeFetch);
  assert.equal(dirs.persons.findByPhone('201011112222'), undefined);
  assert.equal(dirs.persons.findByPhone(DEMO_TEACHER.phone)?.teacherId, 't1');
});

// ---------- WhatsApp runner wiring ----------

test('whatsapp runner: no directory env = demo directories exactly (pre-wiring behavior)', async () => {
  const bot = await buildWhatsAppBot({});
  const ok = await bot.handle({ from: DEMO_TEACHER.phone, text: 'سلام عليكم' });
  assert.equal(ok.intent, 'identity_verified');
  const stranger = await bot.handle({ from: '201099999999', text: 'سلام عليكم' });
  assert.notEqual(stranger.intent, 'identity_verified');
  assert.equal(bot.sessionFor('201099999999').personId, undefined);
});

test('whatsapp runner: MISTER_LINK_FILE (the telegram switch) resolves a real number on whatsapp too', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'mister-wa-link-'));
  const file = join(dir, 'link.json');
  writeFileSync(file, JSON.stringify([{ name: 'مدرس الربط التجريبي', phone: '01044444444', teacherId: 't1' }]));
  const bot = await buildWhatsAppBot({ MISTER_LINK_FILE: file });
  const r = await bot.handle({ from: '201044444444', text: 'سلام عليكم' });
  assert.equal(r.intent, 'identity_verified');
  const s = bot.sessionFor('201044444444');
  assert.equal(s.teacherId, 't1');
  assert.equal(s.personName, 'مدرس الربط التجريبي');
});
