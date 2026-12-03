/** Arabic text normalization shared by all bots. */
const AR_DIGITS = '٠١٢٣٤٥٦٧٨٩';
const FA_DIGITS = '۰۱۲۳۴۵۶۷۸۹';

export function normalize(input: string): string {
  let s = input.normalize('NFKC');
  s = s.replace(/[\u064B-\u065F\u0670\u0640]/g, ''); // tashkeel + tatweel
  s = s.replace(/[إأآٱ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه').replace(/ؤ/g, 'و').replace(/ئ/g, 'ي');
  s = s.replace(/[٠-٩]/g, (d) => String(AR_DIGITS.indexOf(d)));
  s = s.replace(/[۰-۹]/g, (d) => String(FA_DIGITS.indexOf(d)));
  s = s.replace(/[،؟؛!?.,;:"'()\[\]{}]/g, ' ');
  s = s.toLowerCase().replace(/\s+/g, ' ').trim();
  return s;
}

export function tokens(input: string): string[] {
  const n = normalize(input);
  return n ? n.split(' ') : [];
}

export function levenshtein(a: string, b: string): number {
  if (a === b) return 0;
  const m = a.length, n = b.length;
  if (!m) return n;
  if (!n) return m;
  let prev = Array.from({ length: n + 1 }, (_, i) => i);
  for (let i = 1; i <= m; i++) {
    const cur = [i];
    for (let j = 1; j <= n; j++) {
      cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    }
    prev = cur;
  }
  return prev[n];
}

/** Token-level match: exact, Arabic prefix (و/ف/ب/ال...), or one typo for words of 4+ letters. */
export function tokenMatches(token: string, keyword: string): boolean {
  if (token === keyword) return true;
  const stripped = token.replace(/^(وال|بال|لل|ال|و|ف|ب|ل)(?=.{3,})/, '');
  if (stripped === keyword) return true;
  if (keyword.length >= 4 && Math.abs(token.length - keyword.length) <= 1 && levenshtein(token, keyword) <= 1) return true;
  return false;
}

/** True if the (normalized) phrase appears in the tokens, in order, allowing fuzzy tokens. */
export function phraseMatches(toks: string[], phrase: string): boolean {
  const p = phrase.split(' ');
  for (let i = 0; i + p.length <= toks.length; i++) {
    if (p.every((w, k) => tokenMatches(toks[i + k], w))) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Rich word similarity for the intent classifier (core/intent.ts), ported
// from the assistant brain (PR #309) and adapted to this module's normalize:
// light Arabic stemming + edit distance + character-bigram Dice. Matching
// only — stems are never stored or displayed.
// ---------------------------------------------------------------------------

const STEM_PREFIXES = ['وال', 'فال', 'بال', 'كال', 'لل', 'ال'];
const STEM_SUFFIXES = ['هما', 'هم', 'ها', 'ين', 'ون', 'ات', 'ان', 'ني', 'نا', 'ت', 'ه', 'ي'];

/**
 * Light Arabic stem for comparison only: strips one definite/conjunction
 * prefix and one inflectional suffix (possessive ي included — «حصصي» →
 * «حصص»), keeping a root of at least 3 letters, so «المتأخرين» compares
 * equal to «متأخر» and «عددهم» to «عدد».
 */
export function stemArabicToken(token: string): string {
  let s = token;
  for (const p of STEM_PREFIXES) {
    if (s.startsWith(p) && s.length - p.length >= 3) {
      s = s.slice(p.length);
      break;
    }
  }
  for (const suf of STEM_SUFFIXES) {
    if (s.endsWith(suf) && s.length - suf.length >= 3) {
      s = s.slice(0, s.length - suf.length);
      break;
    }
  }
  return s;
}

/** Dice coefficient over character bigrams — catches transpositions and typos. */
export function bigramDice(a: string, b: string): number {
  if (a.length < 2 || b.length < 2) return 0;
  const grams = new Map<string, number>();
  for (let i = 0; i < a.length - 1; i++) {
    const g = a.slice(i, i + 2);
    grams.set(g, (grams.get(g) ?? 0) + 1);
  }
  let inter = 0;
  for (let i = 0; i < b.length - 1; i++) {
    const g = b.slice(i, i + 2);
    const count = grams.get(g) ?? 0;
    if (count > 0) {
      inter++;
      grams.set(g, count - 1);
    }
  }
  return (2 * inter) / (a.length - 1 + (b.length - 1));
}

/** Similarity floor: below it a word pair contributes nothing (noise guard). */
const RICH_TOKEN_FLOOR = 0.55;

/**
 * Rich similarity of two normalized words: exact = 1, same stem = 0.95,
 * bounded containment (shorter is ≥ 70% of longer, min length 3) = 0.9,
 * otherwise the better of edit-distance ratio and bigram Dice, floored.
 */
export function richTokenSimilarity(a: string, b: string): number {
  if (!a || !b) return 0;
  if (a === b) return 1;
  const sa = stemArabicToken(a);
  const sb = stemArabicToken(b);
  if (sa === sb && sa.length >= 2) return 0.95;
  const shorter = Math.min(a.length, b.length);
  const longer = Math.max(a.length, b.length);
  if (shorter >= 3 && shorter / longer >= 0.7 && (a.includes(b) || b.includes(a))) return 0.9;
  const sim = Math.max(1 - levenshtein(a, b) / Math.max(a.length, b.length), bigramDice(a, b));
  return sim >= RICH_TOKEN_FLOOR ? sim : 0;
}
