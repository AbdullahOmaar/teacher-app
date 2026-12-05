/** Arabic text normalization shared by all bots. */
import { transliterateFrancoText } from './franco.ts';

const AR_DIGITS = '٠١٢٣٤٥٦٧٨٩';
const FA_DIGITS = '۰۱۲۳۴۵۶۷۸۹';

export function normalize(input: string): string {
  // طبقة النقحرة أولًا: الفرانكو يُترجم لعربي قبل التطبيع والتصنيف،
  // والنص العربي يمر بلا تغيير (لا لاتيني فيه).
  let s = transliterateFrancoText(input).normalize('NFKC');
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

/** Edit-distance ratio of two words (1 = identical). */
function editRatio(a: string, b: string): number {
  return 1 - levenshtein(a, b) / Math.max(a.length, b.length);
}

/** Dice coefficient over character trigrams — harsher typos than bigrams survive. */
export function trigramDice(a: string, b: string): number {
  if (a.length < 3 || b.length < 3) return 0;
  const grams = new Map<string, number>();
  for (let i = 0; i < a.length - 2; i++) {
    const g = a.slice(i, i + 3);
    grams.set(g, (grams.get(g) ?? 0) + 1);
  }
  let inter = 0;
  for (let i = 0; i < b.length - 2; i++) {
    const g = b.slice(i, i + 3);
    const count = grams.get(g) ?? 0;
    if (count > 0) {
      inter++;
      grams.set(g, count - 1);
    }
  }
  return (2 * inter) / (a.length - 2 + (b.length - 2));
}

/**
 * Root skeleton of a word, for comparison only: the RAW token with every
 * alef dropped — no stemming. The alef/hamza is the least stable letter
 * in typed Arabic (متأخر is typed متخر، مأتخر، متااخر…), and dropping
 * it makes those spellings compare EQUAL. Computing it on the raw token
 * (not the stem) is deliberate: stemming would strip the definite
 * article from «الطلب» and the verb prefix from «اطلب» and collapse the
 * noun into the imperative verb — raw skeletons keep لطلب ≠ طلب, and
 * شاحن (لشحن with its article) apart from شحنة.
 */
export function skeletonArabicToken(token: string): string {
  return token.replace(/ا/g, '');
}

/**
 * Letter-multiset signature: the word's letters sorted. A transposition
 * typo (الدجول for الجدول) preserves the multiset exactly, so signature
 * equality is strong evidence of the same word mistyped — used only as a
 * bounded candidate below stem equality, never as a primary match.
 */
function letterSignature(token: string): string {
  return [...token].sort().join('');
}

/**
 * Merged-token candidate: a long token (≥ 6) may be two words typed
 * without the space (مينمتأخر، أحمدسمير). When some split of the longer
 * word into two parts of ≥ 3 letters has a side that IS the shorter word
 * (or nearly), the pair scores 0.85. The ≥ 3-both-sides rule is the
 * guard: الغياب never splits into الغي + اب (the tail is 2 letters), so
 * the cancel verb is not read inside the absence noun.
 */
function mergedSplitSimilarity(a: string, b: string): number {
  const longer = a.length >= b.length ? a : b;
  const shorter = a.length >= b.length ? b : a;
  if (longer.length < 6 || shorter.length < 3) return 0;
  for (let i = 3; i + 3 <= longer.length; i++) {
    const left = longer.slice(0, i);
    const right = longer.slice(i);
    if (left === shorter || right === shorter) return 0.85;
    if (editRatio(left, shorter) >= 0.9 || editRatio(right, shorter) >= 0.9) return 0.85;
  }
  return 0;
}

/**
 * Rich similarity of two normalized words — the round-3 stack, strongest
 * evidence first:
 * exact = 1 · same light stem = 0.95 · same root skeleton (alefs dropped)
 * = 0.93 · bounded containment = 0.9 · same letter multiset (a pure
 * transposition) = 0.85 · merged-token split = 0.85 · otherwise the best
 * of stem edit ratio, raw edit ratio, bigram Dice and trigram Dice,
 * floored at 0.55.
 */
export function richTokenSimilarity(a: string, b: string): number {
  if (!a || !b) return 0;
  if (a === b) return 1;
  const sa = stemArabicToken(a);
  const sb = stemArabicToken(b);
  if (sa === sb && sa.length >= 2) return 0.95;
  const ka = skeletonArabicToken(a);
  const kb = skeletonArabicToken(b);
  // Skeleton equality is root evidence, not identity: derivations of one
  // root share a skeleton while meaning different things (شاحن charger /
  // شحنة shipment → شحن), so the candidate counts only when the raw
  // words are already reasonably close (a typo away, not a derivation).
  if (ka === kb && ka.length >= 3 && editRatio(a, b) >= 0.5) return 0.93;
  const shorter = Math.min(a.length, b.length);
  const longer = Math.max(a.length, b.length);
  if (shorter >= 3 && shorter / longer >= 0.7 && (a.includes(b) || b.includes(a))) return 0.9;
  let best = Math.max(editRatio(a, b), bigramDice(a, b), trigramDice(a, b));
  if (sa !== sb) best = Math.max(best, editRatio(sa, sb));
  // Transposition evidence (same letter multiset), on the raw words or
  // on their stems — 4+ letters only: at 3 letters, unrelated words
  // collide too easily (ايه / هاي).
  if (a.length >= 4 && a.length === b.length && letterSignature(a) === letterSignature(b)) best = Math.max(best, 0.85);
  if (sa.length >= 4 && sa.length === sb.length && letterSignature(sa) === letterSignature(sb)) best = Math.max(best, 0.85);
  best = Math.max(best, mergedSplitSimilarity(a, b));
  return best >= RICH_TOKEN_FLOOR ? best : 0;
}
