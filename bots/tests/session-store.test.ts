import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { SessionStore } from '../core/session-store.ts';
import { TelegramMisterBot } from '../telegram/bot.ts';
import { WhatsAppMisterBot } from '../whatsapp/bot.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DEMO_TODAY } from '../mister/data.ts';
import { DemoTeacherDirectory, DEMO_TEACHER } from '../whatsapp/identity.ts';
import { DemoPersonDirectory } from '../mister/roles.ts';

test('session store: snapshot/restore round-trip, strict on corruption', () => {
  const store = new SessionStore<{ n: number }>();
  store.set('a', { n: 1 });
  store.set('b', { n: 2 });
  assert.equal(store.size, 2);
  const restored = new SessionStore<{ n: number }>();
  assert.equal(restored.restore(store.snapshot()), 2);
  assert.deepEqual(restored.get('a'), { n: 1 });
  assert.throws(() => restored.restore('not json'), /not valid JSON/);
  assert.throws(() => restored.restore('[1,2]'), /must be a JSON object/);
});

test('session store: file persistence round-trip; missing file is a clean false', () => {
  const dir = mkdtempSync(join(tmpdir(), 'mister-sessions-'));
  try {
    const path = join(dir, 'sessions.json');
    const store = new SessionStore<{ n: number }>();
    assert.equal(store.loadFromFile(path), false);
    store.set('x', { n: 7 });
    store.saveToFile(path);
    const back = new SessionStore<{ n: number }>();
    assert.equal(back.loadFromFile(path), true);
    assert.deepEqual(back.get('x'), { n: 7 });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('telegram: a mid-flow session resumes after a restart and the write lands', () => {
  const build = () => {
    const data = new WritableDemoMisterData();
    const bot = new TelegramMisterBot({ data, writes: data, today: DEMO_TODAY, directory: new DemoTeacherDirectory() });
    return { bot, data };
  };
  const CHAT = 42;
  const card = { phone_number: DEMO_TEACHER.phone, user_id: CHAT };

  const first = build();
  first.bot.handleContact(CHAT, CHAT, card);
  first.bot.handleCallback(CHAT, 'flow:add_student');
  first.bot.handleCallback(CHAT, 'pick:group:g2');
  first.bot.handleText(CHAT, 'طالب الاستئناف');
  const confirm = first.bot.handleCallback(CHAT, 'pick:skip_phone');
  assert.match(confirm.text, /تأكيد الإضافة/);
  assert.equal(first.data.students().some((x) => x.name === 'طالب الاستئناف'), false);

  // "Restart": a brand-new bot instance (fresh process state) over a
  // dataset that shares the same underlying rows is not possible — the
  // writable dataset is per-instance too. The resume proof therefore
  // restores the sessions into a bot whose data is the SAME instance
  // (the server's data layer outlives the bot process in deployment;
  // here the shared instance stands in for it).
  const snapshot = first.bot.exportSessions();
  const revived = new TelegramMisterBot({ data: first.data, writes: first.data, today: DEMO_TODAY, directory: new DemoTeacherDirectory() });
  assert.equal(revived.importSessions(snapshot), 1);
  const session = revived.sessionFor(CHAT);
  assert.equal(session.personId, first.bot.sessionFor(CHAT).personId);
  assert.equal(session.flow?.kind, 'add_student_confirm');

  const done = revived.handleCallback(CHAT, 'cfm:yes');
  assert.equal(done.intent, 'flow_done');
  assert.ok(first.data.students().some((x) => x.name === 'طالب الاستئناف' && x.groupId === 'g2'));
});

test('whatsapp: sessions export/import preserves the identity binding', async () => {
  const build = () => {
    const data = new WritableDemoMisterData();
    const bot = new WhatsAppMisterBot({
      data, writes: data, today: DEMO_TODAY,
      directory: new DemoTeacherDirectory(), persons: new DemoPersonDirectory(),
    });
    return { bot, data };
  };
  const WA = '201001234567'; // demo teacher's number (sender-verified)
  const first = build();
  const home = await first.bot.handle({ from: WA, text: 'ابدأ' });
  assert.equal(home.intent, 'identity_verified');
  const snapshot = first.bot.exportSessions();
  const revived = build().bot;
  assert.equal(revived.importSessions(snapshot), 1);
  // No re-verification needed after the restart: the binding survived.
  const r = await revived.handle({ from: WA, callbackData: 'cap:late_payers' });
  assert.match(r.text, /مريم خالد: باقي 400/);
});
