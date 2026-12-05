import { test } from 'node:test';
import assert from 'node:assert/strict';
import { transliterateFrancoText } from '../core/franco.ts';
import { normalize } from '../core/normalize.ts';

// طبقة النقحرة (جولة بوس الداخلية 2026-12-04): فرانكو → عربي قبل
// التصنيف، وبوابة إشارة تمنع لمس اللاتيني غير الفرانكو. النقحرة
// تقريبية عمدًا — طبقة المطابقة الضبابية تمتص البقايا (تُقاس في
// tools/franco-battery.mjs على مستوى النية).
test('franco: dictionary words transliterate exactly', () => {
  assert.equal(transliterateFrancoText('meen gheeb kteer?'), 'مين غيب كتير?');
  assert.equal(transliterateFrancoText('hasalt kam elshahr da?'), 'حصلت كام الشهر دا?');
});

test('franco: digit-letters map to arabic letters', () => {
  assert.equal(transliterateFrancoText('7asalt'), 'حصلت');
  assert.equal(normalize('7asalt'), normalize('حصلت'));
});

test('franco: pure numbers stay numbers', () => {
  assert.equal(transliterateFrancoText('aktar men 5 marat'), 'اكتر من 5 مرات');
});

test('franco: no-signal latin passes untouched (gate)', () => {
  assert.equal(transliterateFrancoText('blah blah'), 'blah blah');
  assert.equal(transliterateFrancoText('hello world'), 'hello world');
});

test('franco: arabic text passes untouched', () => {
  assert.equal(transliterateFrancoText('مين غاب كتير؟'), 'مين غاب كتير؟');
});
