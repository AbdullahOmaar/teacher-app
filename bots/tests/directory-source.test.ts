import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  parseLinkEntries, LinkFilePersonDirectory, LinkFileTeacherDirectory,
  SupabaseTeacherDirectory, TeacherPersonDirectory,
  LayeredPersonDirectory, LayeredTeacherDirectory, buildLayeredDirectories,
} from '../mister/directory-source.ts';
import { DemoPersonDirectory } from '../mister/roles.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import { TelegramMisterBot } from '../telegram/bot.ts';
import { buildMister } from '../telegram/run.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DEMO_TODAY } from '../mister/data.ts';
import type { TgUpdate } from '../telegram/adapter.ts';

// Invented test numbers only (same convention as the other bot fixtures).
const LINK_LOCAL = '01044444444';
const LINK_CANONICAL = '201044444444';
const LINK_ENTRIES = [{ name: 'مدرس الربط التجريبي', phone: LINK_LOCAL, teacherId: 't1' }];

const layered = () => {
  const entries = parseLinkEntries(LINK_ENTRIES);
  return {
    persons: new LayeredPersonDirectory([new LinkFilePersonDirectory(entries), new DemoPersonDirectory()]),
    teachers: new LayeredTeacherDirectory([new LinkFileTeacherDirectory(entries), new DemoTeacherDirectory()]),
  };
};

// ---------- link file parsing ----------

test('link entries: phones normalize via normalizePhone; bad entries fail loudly', () => {
  const [e] = parseLinkEntries(LINK_ENTRIES);
  assert.equal(e.canonicalPhone, LINK_CANONICAL);
  assert.throws(() => parseLinkEntries([{ name: 'x', phone: '123' }]), /does not normalize/);
  assert.throws(() => parseLinkEntries([{ phone: LINK_LOCAL }]), /required/);
  assert.throws(() => parseLinkEntries({ name: 'x' }), /JSON array/);
});

test('link directories: person view carries the roles; teacher view only for teacher entries', () => {
  const entries = parseLinkEntries([
    ...LINK_ENTRIES,
    { name: 'طالب ربط', phone: '01066666666', studentId: 's1' },
  ]);
  const persons = new LinkFilePersonDirectory(entries);
  const p = persons.findByPhone(LINK_CANONICAL);
  assert.equal(p?.teacherId, 't1');
  assert.equal(p?.name, 'مدرس الربط التجريبي');
  const s = persons.findByPhone('201066666666');
  assert.equal(s?.studentId, 's1');
  assert.equal(s?.teacherId, undefined);
  const teachers = new LinkFileTeacherDirectory(entries);
  assert.equal(teachers.findByPhone(LINK_CANONICAL)?.id, 't1');
  assert.equal(teachers.findByPhone('201066666666'), undefined); // a student is not a teacher
  assert.equal(persons.findByPhone('20999999999'), undefined);
});

// ---------- layering ----------

test('layered directories: the link layer wins over demo; demo still resolves as fallback', () => {
  const { persons, teachers } = layered();
  assert.equal(persons.findByPhone(LINK_CANONICAL)?.teacherId, 't1');
  assert.equal(teachers.findByPhone(LINK_CANONICAL)?.name, 'مدرس الربط التجريبي');
  // Demo entries are untouched underneath.
  assert.equal(persons.findByPhone(DEMO_TEACHER.phone)?.teacherId, 't1');
  assert.equal(teachers.findByPhone(DEMO_TEACHER.phone)?.id, DEMO_TEACHER.id);
});

// ---------- the owner scenario: external number verifies by matching card ----------

test('telegram: a number from the external link source verifies via its own matching card', () => {
  const { persons, teachers } = layered();
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({ data, writes: data, today: DEMO_TODAY, directory: teachers, persons });
  const chat = 501;
  const r = bot.handleContact(chat, chat, { phone_number: LINK_LOCAL, user_id: chat });
  assert.equal(r.intent, 'identity_verified');
  const s = bot.sessionFor(chat);
  assert.equal(s.teacherId, 't1');
  assert.equal(s.activeRole, 'teacher');
  assert.equal(s.personName, 'مدرس الربط التجريبي');
});

// ---------- /start recovery from the lockout ----------

test('telegram: after the 3-attempt lock, handleStart opens a fresh round and the valid card verifies', () => {
  const { persons, teachers } = layered();
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({ data, writes: data, today: DEMO_TODAY, directory: teachers, persons });
  const chat = 502;
  bot.handleContact(chat, chat, { phone_number: '201011111111', user_id: chat });
  bot.handleContact(chat, chat, { phone_number: '201022222222', user_id: chat });
  const third = bot.handleContact(chat, chat, { phone_number: '201033333333', user_id: chat });
  assert.equal(third.intent, 'identity_locked');
  assert.match(third.text, /\/start/); // the lock text itself points at the recovery route
  // Even the valid card is refused while locked…
  assert.equal(bot.handleContact(chat, chat, { phone_number: LINK_LOCAL, user_id: chat }).intent, 'identity_locked');
  // …until /start resets the round.
  const start = bot.handleStart(chat);
  assert.equal(start.intent, 'identity_ask');
  assert.equal(start.keyboard, 'contact');
  const s = bot.sessionFor(chat);
  assert.equal(s.attempts, 0);
  assert.equal(s.locked, false);
  const ok = bot.handleContact(chat, chat, { phone_number: LINK_LOCAL, user_id: chat });
  assert.equal(ok.intent, 'identity_verified');
});

test('telegram: handleStart does NOT evict a verified session — it lands on the role home', () => {
  const { persons, teachers } = layered();
  const data = new WritableDemoMisterData();
  const bot = new TelegramMisterBot({ data, writes: data, today: DEMO_TODAY, directory: teachers, persons });
  const chat = 503;
  bot.handleContact(chat, chat, { phone_number: LINK_LOCAL, user_id: chat });
  const before = bot.sessionFor(chat).personId;
  const r = bot.handleStart(chat);
  assert.notEqual(r.intent, 'identity_ask');
  assert.equal(bot.sessionFor(chat).personId, before);
  assert.equal(bot.sessionFor(chat).teacherId, 't1');
});

// ---------- adapter level: /start is routed to the bot, not the static text ----------

type SentBody = {
  chat_id: number; text: string;
  reply_markup?: { keyboard?: { text: string; request_contact?: boolean }[][]; remove_keyboard?: boolean };
};
function mockTg() {
  const sent: SentBody[] = [];
  const f = (async (url: string, init: RequestInit) => {
    const body = JSON.parse(init.body as string);
    if (url.endsWith('/sendMessage')) { sent.push(body); return new Response(JSON.stringify({ ok: true, result: {} })); }
    if (url.endsWith('/answerCallbackQuery')) return new Response(JSON.stringify({ ok: true, result: true }));
    return new Response('{"ok":false}', { status: 404 });
  }) as unknown as typeof fetch;
  return { f, sent };
}
const TOKEN = '123456789:AAFAKEFAKEFAKEFAKEFAKEFAKEFAKE12345';
const contactUpdate = (id: number, chat: number, phone: string): TgUpdate => ({
  update_id: id,
  message: { message_id: id, contact: { phone_number: phone, user_id: chat }, chat: { id: chat, type: 'private' }, from: { id: chat } },
});
const textUpdate = (id: number, chat: number, text: string): TgUpdate => ({
  update_id: id,
  message: { message_id: id, text, chat: { id: chat, type: 'private' }, from: { id: chat } },
});

test('adapter: a locked chat recovers by sending /start (onStart hook), then verifies', async () => {
  const m = mockTg();
  const { persons, teachers } = layered();
  const data = new WritableDemoMisterData();
  const a = buildMister(TOKEN, [], data, DEMO_TODAY, m.f, { writes: data, directory: teachers, persons });
  const chat = 504;
  await a.handleUpdate(contactUpdate(1, chat, '201011111111'));
  await a.handleUpdate(contactUpdate(2, chat, '201022222222'));
  await a.handleUpdate(contactUpdate(3, chat, '201033333333'));
  assert.match(m.sent.at(-1)!.text, /وقفت التحقق/);
  await a.handleUpdate(textUpdate(4, chat, '/start'));
  const startReply = m.sent.at(-1)!;
  assert.equal(startReply.reply_markup?.keyboard?.[0]?.[0]?.request_contact, true); // contact ask, not the static start text
  await a.handleUpdate(contactUpdate(5, chat, LINK_LOCAL));
  assert.match(m.sent.at(-2)!.text, /اتحقق/); // removal message carries the verified text
});

// ---------- Supabase directory (adapter pattern) ----------

test('supabase directory: load() snapshots teachers; phones normalize; person view derives teacher profiles', async () => {
  const rows = [{ id: 'uuid-1', display_name: 'مدرس القاعدة', phone: '01055555555' }];
  const f = (async () => new Response(JSON.stringify(rows))) as unknown as typeof fetch;
  const dir = new SupabaseTeacherDirectory({
    url: 'https://demo-project.supabase.co', anonKey: 'anon', accessToken: 'token',
    allowedHosts: ['demo-project.supabase.co'], fetchImpl: f,
  });
  await dir.load();
  assert.equal(dir.findByPhone('201055555555')?.name, 'مدرس القاعدة');
  assert.equal(dir.findByPhone('01055555555'), undefined); // lookups are canonical-only, like every directory
  const persons = new TeacherPersonDirectory(dir);
  assert.equal(persons.findByPhone('201055555555')?.teacherId, 'uuid-1');
});

test('supabase directory: refuses a host outside the allow-list and a missing token', () => {
  assert.throws(
    () => new SupabaseTeacherDirectory({ url: 'https://prod.example.co', anonKey: 'a', accessToken: 't', allowedHosts: ['demo-project.supabase.co'] }),
    /not allowed/,
  );
  assert.throws(
    () => new SupabaseTeacherDirectory({ url: 'https://demo-project.supabase.co', anonKey: 'a', accessToken: '', allowedHosts: ['demo-project.supabase.co'] }),
    /missing access token/,
  );
});

// ---------- env wiring ----------

test('buildLayeredDirectories: no env = demo only; MISTER_LINK_FILE adds the link layer', async () => {
  const plain = await buildLayeredDirectories({});
  assert.equal(plain.persons.findByPhone(LINK_CANONICAL), undefined);
  assert.equal(plain.persons.findByPhone(DEMO_TEACHER.phone)?.teacherId, 't1');

  const dir = mkdtempSync(join(tmpdir(), 'mister-link-'));
  const file = join(dir, 'link.json');
  writeFileSync(file, JSON.stringify(LINK_ENTRIES));
  const wired = await buildLayeredDirectories({ MISTER_LINK_FILE: file });
  assert.equal(wired.persons.findByPhone(LINK_CANONICAL)?.name, 'مدرس الربط التجريبي');
  assert.equal(wired.teachers.findByPhone(LINK_CANONICAL)?.id, 't1');
});
