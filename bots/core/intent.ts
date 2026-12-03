import { normalize, tokens, phraseMatches } from './normalize.ts';

export interface IntentRule {
  name: string;
  /** Phrases (already Arabic; they are normalized at load). Longer phrases score higher. */
  phrases: string[];
  /** Phrases that veto this intent. */
  not?: string[];
}

export interface IntentResult { name: string; score: number }

export class IntentMatcher {
  private rules: { name: string; phrases: string[]; not: string[] }[];
  constructor(rules: IntentRule[]) {
    this.rules = rules.map((r) => ({
      name: r.name,
      phrases: r.phrases.map(normalize),
      not: (r.not ?? []).map(normalize),
    }));
  }
  /** Returns the best intent or null. Ties go to the earlier rule. */
  match(text: string): IntentResult | null {
    const toks = tokens(text);
    let best: IntentResult | null = null;
    for (const r of this.rules) {
      if (r.not.some((p) => phraseMatches(toks, p))) continue;
      let score = 0;
      for (const p of r.phrases) if (phraseMatches(toks, p)) score += p.split(' ').length;
      if (score > 0 && (!best || score > best.score)) best = { name: r.name, score };
    }
    return best;
  }
}

export const YES = ['اه', 'ايوه', 'ايوا', 'نعم', 'تمام', 'اكد', 'اكيد', 'موافق', 'ماشي', 'اوكي', 'ok', 'yes', 'اكده', 'يلا'];
export const NO = ['لا', 'لأ', 'مش عايز', 'الغي', 'بلاش', 'no', 'مش دلوقتي', 'خلاص مش'];

export function isYes(text: string): boolean {
  const t = tokens(text);
  if (!t.length || t.length > 4) return false;
  return YES.map(normalize).some((y) => phraseMatches(t, y)) && !NO.map(normalize).some((n) => phraseMatches(t, n));
}
export function isNo(text: string): boolean {
  const t = tokens(text);
  if (!t.length || t.length > 5) return false;
  return NO.map(normalize).some((n) => phraseMatches(t, n));
}

/** First integer found in text (digits already ASCII after normalize). */
export function firstNumber(text: string): number | null {
  const m = normalize(text).match(/\d+/);
  return m ? parseInt(m[0], 10) : null;
}

const WORD_NUMS: Record<string, number> = { واحد: 1, واحده: 1, اتنين: 2, اثنين: 2, تلاته: 3, ثلاثه: 3, اربعه: 4, خمسه: 5, ستا: 6, سته: 6, عشره: 10 };
export function quantity(text: string): number {
  const n = firstNumber(text);
  if (n && n > 0 && n < 1000) return n;
  for (const t of tokens(text)) if (WORD_NUMS[t]) return WORD_NUMS[t];
  return 1;
}
