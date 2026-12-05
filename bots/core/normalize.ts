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
