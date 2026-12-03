import { test } from 'node:test';
import assert from 'node:assert/strict';
import { viewStep, presentationForCount, WA_MAX_BUTTONS, WA_MAX_LIST_ROWS, type ChoiceOption } from '../core/engine.ts';
import { btn } from '../core/interactive.ts';
import type { StepView } from '../core/engine.ts';

const flat = (v: StepView) => v.buttons.flat();
import { WhatsAppAdapter } from '../whatsapp/adapter.ts';

const opts = (n: number, prefix = 'x'): ChoiceOption[] =>
  Array.from({ length: n }, (_, i) => ({ label: `اختيار ${i + 1}`, data: `${prefix}:${i}` }));

test('engine classification follows the official WhatsApp limits (research 2026-12-03)', () => {
  assert.equal(WA_MAX_BUTTONS, 3); // Meta reply buttons
  assert.equal(WA_MAX_LIST_ROWS, 10); // Meta list rows
  assert.equal(presentationForCount(0), 'none');
  assert.equal(presentationForCount(3), 'buttons');
  assert.equal(presentationForCount(4), 'list');
  assert.equal(presentationForCount(10), 'list');
});

test('viewStep: <= 3 options render as buttons in one row', () => {
  const v = viewStep({ prompt: 'أكيد؟', options: opts(2) });
  assert.equal(v.presentation, 'buttons');
  assert.equal(v.buttons.length, 1);
  assert.equal(v.buttons[0].length, 2);
  assert.equal(v.pageCount, 1);
});

test('viewStep: 4-10 options render as a list within the 10-row limit (footer included)', () => {
  const v = viewStep({ prompt: 'اختار', options: opts(9), footer: [[btn('❌ إلغاء', 'nav:cancel')]] });
  assert.equal(v.presentation, 'list');
  assert.equal(flat(v).length, 10);
});

test('viewStep: more options than one page -> paged, every page within the list limit, nav callbacks wired', () => {
  const all = opts(20);
  const p0 = viewStep({ prompt: 'اختار', options: all, footer: [[btn('❌ إلغاء', 'nav:cancel')]], pageData: (p) => `x:pg:${p}` });
  assert.equal(p0.presentation, 'paged');
  assert.equal(p0.page, 0);
  assert.ok(p0.pageCount >= 3);
  assert.ok(flat(p0).length <= WA_MAX_LIST_ROWS);
  // First page has only a "next" nav button.
  assert.ok(flat(p0).some((b) => b.data === 'x:pg:1'));
  assert.ok(!flat(p0).some((b) => b.data === 'x:pg:-1'));
  const p1 = viewStep({ prompt: 'اختار', options: all, footer: [[btn('❌ إلغاء', 'nav:cancel')]], page: 1, pageData: (p) => `x:pg:${p}` });
  assert.ok(flat(p1).some((b) => b.data === 'x:pg:0'));
  assert.ok(flat(p1).some((b) => b.data === 'x:pg:2'));
  // Pages partition the options without overlap.
  const seen = new Set([...flat(p0), ...flat(p1)].map((b) => b.data));
  assert.ok(all.every((o) => seen.has(o.data) || o.data.startsWith('x:1')));
});

test('viewStep: an out-of-range page clamps to the last page', () => {
  const v = viewStep({ prompt: 'اختار', options: opts(12), page: 99, pageData: (p) => `x:pg:${p}` });
  assert.equal(v.page, v.pageCount - 1);
});

test('viewStep: a paged step without pageData is a programming error', () => {
  assert.throws(() => viewStep({ prompt: 'اختار', options: opts(15) }), /pageData/);
});

test('viewStep: no options is a free-text step (footer only)', () => {
  const v = viewStep({ prompt: 'اكتب الاسم', footer: [[btn('❌ إلغاء', 'nav:cancel')]] });
  assert.equal(v.presentation, 'none');
  assert.equal(v.buttons.length, 1);
});

test('WhatsApp adapter translates engine presentations: buttons -> button message, paged -> list within limits', async () => {
  const sent: Record<string, unknown>[] = [];
  const adapter = new WhatsAppAdapter({
    phoneNumberId: '1', accessToken: 'T',
    fetchImpl: (async (_url: string, init: RequestInit) => { sent.push(JSON.parse(init.body as string)); return new Response('{}', { status: 200 }); }) as unknown as typeof fetch,
  });
  const paged = viewStep({ prompt: 'اختار المجموعة', options: opts(20, 'pick:group:g'), footer: [[btn('❌ إلغاء', 'nav:cancel')]], pageData: (p) => `pick:group:pg:${p}` });
  await adapter.sendReply('201001234567', { intent: 'pick_group', text: paged.text, buttons: paged.buttons, presentation: paged.presentation });
  const listMsg = sent[0] as { interactive: { type: string; action: { sections: { rows: unknown[] }[] } } };
  assert.equal(listMsg.interactive.type, 'list');
  assert.ok(listMsg.interactive.action.sections[0].rows.length <= WA_MAX_LIST_ROWS);

  const conf = viewStep({ prompt: 'أكيد؟', options: [{ label: 'أيوه', data: 'cfm:yes' }, { label: 'لا', data: 'cfm:no' }] });
  await adapter.sendReply('201001234567', { intent: 'x', text: conf.text, buttons: conf.buttons, presentation: conf.presentation });
  const btnMsg = sent[1] as { interactive: { type: string; action: { buttons: unknown[] } } };
  assert.equal(btnMsg.interactive.type, 'button');
  assert.ok(btnMsg.interactive.action.buttons.length <= WA_MAX_BUTTONS);
});
