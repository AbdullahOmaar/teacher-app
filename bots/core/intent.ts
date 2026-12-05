import { normalize, tokens, phraseMatches, richTokenSimilarity, stemArabicToken } from './normalize.ts';

/**
 * Probabilistic intent classification for the bots — the smarter brain,
 * ported from the assistant's PR #309 architecture to the neutral bot
 * engine (one engine for WhatsApp + Telegram + the store bot).
 *
 * The old matcher was phrase counting: an intent scored the word count of
 * every literally-matching phrase and the highest total won. It had no
 * morphology («المتأخرين» ≠ «متأخر»), no typo tolerance beyond one edit
 * on long words, no notion of confidence, and no way to say "two intents
 * are equally likely — ask". The new model:
 *
 * 1) DECLARED INTENT REGISTRY: an intent is DATA, not code — weighted
 *    concept groups (AND: every group must qualify), an optional OR gate
 *    (anyOf), supporting signals (boosters: raise confidence, never
 *    qualify alone), veto phrases, and declared suppression of weaker
 *    readings. Adding a capability = adding a registry entry + a handler.
 * 2) PROBABILISTIC SCORE: a group's score is its strongest cue
 *    (cue weight × rich word similarity); intent confidence is the
 *    weighted average of its groups, lifted toward 1 by the strongest
 *    booster. Rich similarity = light Arabic stemming + edit distance +
 *    bigram Dice (core/normalize.ts).
 * 3) THREE DECISION ZONES: confidence ≥ ROUTE with a clear margin over
 *    the runner-up → route; high confidence with a narrow margin (or a
 *    near-miss intent that matched all but one context group while the
 *    winner is not near-certain) → CLARIFY with ranked candidates (the
 *    channels render them as buttons — never a «مش فاهم» text wall);
 *    below → none (the caller's designed fallback).
 * 4) COMPOUND QUESTIONS: the text is also scored per clause (split at
 *    the attached conjunction «و»); `parts` carries every clause winner
 *    so a caller can answer two questions in one message.
 */

// ---------------------------------------------------------------------------
// Registry types
// ---------------------------------------------------------------------------

/** One evidence cue: its (Arabic) text and weight = strength of evidence. */
export interface IntentCue {
  text: string;
  weight?: number;
}

/** A concept group: its score is its strongest cue's score. */
export interface IntentGroup {
  weight?: number;
  cues: (string | IntentCue)[];
}

export interface IntentSpec {
  name: string;
  /** AND groups: every one must clear the group floor for the intent to qualify. */
  groups?: IntentGroup[];
  /** Optional OR gate: this group must also clear the floor when present. */
  anyOf?: IntentGroup;
  /** Supporting signals: lift confidence toward 1, never qualify alone. */
  boosters?: (string | IntentCue)[];
  /** Phrases that veto this intent outright. */
  veto?: string[];
  /** Intents removed from competition when this one routes confidently. */
  suppresses?: string[];
  /** Display name + canonical example, used by clarification buttons. */
  label: string;
  example: string;
}

/** Legacy rule shape (phrase list). Converted to a one-group spec. */
export interface IntentRule {
  name: string;
  phrases: string[];
  not?: string[];
}

export interface IntentResult {
  name: string;
  score: number;
}

export interface ScoredIntent {
  name: string;
  score: number;
}

export type Classification =
  | { kind: 'route'; name: string; score: number; ranked: ScoredIntent[]; parts: ScoredIntent[] }
  | { kind: 'clarify'; candidates: ScoredIntent[]; ranked: ScoredIntent[]; parts: ScoredIntent[] }
  | { kind: 'none'; ranked: ScoredIntent[]; parts: ScoredIntent[] };

/** Floor for one concept group to count as matched. */
export const INTENT_GROUP_FLOOR = 0.55;
/** Minimum confidence of the winner for a direct route. */
export const INTENT_ROUTE_CONFIDENCE = 0.66;
/** Widest tie margin between winner and runner-up that still clarifies. */
export const INTENT_TIE_MARGIN = 0.12;
/** A winner at/above this confidence routes even against a near-miss rival. */
const NEAR_CERTAIN = 0.9;

// ---------------------------------------------------------------------------
// Scoring internals
// ---------------------------------------------------------------------------

interface PreparedCue {
  text: string;
  weight: number;
}
interface PreparedGroup {
  weight: number;
  cues: PreparedCue[];
}
interface PreparedSpec {
  name: string;
  groups: PreparedGroup[];
  anyOf?: PreparedGroup;
  boosters: PreparedCue[];
  veto: string[];
  suppresses: string[];
}

const prepCue = (c: string | IntentCue): PreparedCue =>
  typeof c === 'string' ? { text: normalize(c), weight: 1 } : { text: normalize(c.text), weight: c.weight ?? 1 };
const prepGroup = (g: IntentGroup): PreparedGroup => ({ weight: g.weight ?? 1, cues: g.cues.map(prepCue) });

function prepare(spec: IntentSpec): PreparedSpec {
  return {
    name: spec.name,
    groups: (spec.groups ?? []).map(prepGroup),
    anyOf: spec.anyOf ? prepGroup(spec.anyOf) : undefined,
    boosters: (spec.boosters ?? []).map(prepCue),
    veto: (spec.veto ?? []).map(normalize),
    suppresses: spec.suppresses ?? [],
  };
}

function specFromRule(rule: IntentRule): IntentSpec {
  return {
    name: rule.name,
    groups: [{ cues: rule.phrases }],
    veto: rule.not,
    label: rule.name,
    example: rule.phrases[0] ?? rule.name,
  };
}

/**
 * Score of one cue against a text: an exact consecutive token sequence
 * scores 1; otherwise a one-word cue takes its best rich similarity over
 * the tokens and a multi-word cue averages the best similarity of each of
 * its words. (Substring containment is NOT used: it would read the verb
 * «الغي» inside the noun «الغياب» — token boundaries are real here.)
 */
function cueMatchScore(norm: string, toks: string[], cueText: string): number {
  void norm;
  const words = cueText.split(' ').filter((w) => w.length > 0);
  if (!words.length) return 0;
  outer: for (let i = 0; i + words.length <= toks.length; i++) {
    for (let k = 0; k < words.length; k++) if (toks[i + k] !== words[k]) continue outer;
    return 1;
  }
  // Candidate tokens include adjacent JOINED pairs: a word typed with a
  // stray space inside it («مت أخر»، «النه ارده») still matches its cue
  // through the joined form — the split-token counterpart of the merged-
  // token rule in richTokenSimilarity. A joined pair counts ONLY at a
  // high similarity (≥ 0.8): a genuinely split word rejoins to a near-
  // exact match, while a phantom pair («يا»+«مستر» containing the
  // bigrams of «امس») stays well below the bar.
  let sum = 0;
  for (const w of words) {
    let best = 0;
    for (const t of toks) best = Math.max(best, richTokenSimilarity(t, w));
    for (let i = 0; i + 1 < toks.length; i++) {
      const sim = richTokenSimilarity(toks[i] + toks[i + 1], w);
      if (sim >= 0.8) best = Math.max(best, sim);
    }
    sum += best;
  }
  return sum / words.length;
}

/**
 * Veto matching is EXACT (token sequence), never fuzzy: a veto is a
 * strong claim, and fuzzy matching would veto «حالة الطلب» because
 * «الطلب» is one edit away from the vetoed «اطلب».
 */
function vetoHit(toks: string[], phrase: string): boolean {
  const words = phrase.split(' ').filter((w) => w.length > 0);
  if (!words.length) return false;
  outer: for (let i = 0; i + words.length <= toks.length; i++) {
    for (let k = 0; k < words.length; k++) if (toks[i + k] !== words[k]) continue outer;
    return true;
  }
  return false;
}

function groupScore(group: PreparedGroup, norm: string, toks: string[]): number {
  let best = 0;
  for (const c of group.cues) best = Math.max(best, c.weight * cueMatchScore(norm, toks, c.text));
  return best;
}

/**
 * The token index a group's best score rests on, when that best comes
 * from a single-word cue; -1 when it comes from a multi-word cue (or
 * nothing matched). Used by the token-reuse rule in scoreIntent.
 */
function groupBestToken(group: PreparedGroup, toks: string[], groupScoreValue: number): number {
  let best = 0;
  let at = -1;
  for (const c of group.cues) {
    if (c.text.includes(' ')) continue;
    for (let i = 0; i < toks.length; i++) {
      const s = c.weight * richTokenSimilarity(toks[i], c.text);
      if (s > best) { best = s; at = i; }
    }
  }
  return at >= 0 && Math.abs(best - groupScoreValue) < 1e-9 ? at : -1;
}

interface IntentScore {
  /** Confidence when fully qualified, else null. */
  confidence: number | null;
  /** Strongest matched-group score when the intent missed qualification by one group. */
  nearMiss: number;
}

function scoreIntent(spec: PreparedSpec, norm: string, toks: string[]): IntentScore {
  const parts: { score: number; weight: number }[] = [];
  let missed = 0;
  let strongestMatched = 0;
  let conceptMatched = spec.groups.length === 0;
  // Token-reuse rule: one word cannot be the sole evidence for two
  // different concept groups of the same intent. A typo'd «الجول» is
  // simultaneously close to «جدول» (schedule concept) and «اليوم» (day
  // context) — counting it twice manufactures a qualification out of a
  // single noisy token, so the second group resting on the same token
  // is discounted. Distinct tokens are never discounted.
  const usedTokens = new Set<number>();
  const consider = (g: PreparedGroup, isConcept: boolean) => {
    let s = groupScore(g, norm, toks);
    if (toks.length >= 2) {
      const bt = groupBestToken(g, toks, s);
      if (bt >= 0) {
        if (usedTokens.has(bt)) s *= 0.7;
        else usedTokens.add(bt);
      }
    }
    if (s < INTENT_GROUP_FLOOR) missed++;
    else {
      parts.push({ score: s, weight: g.weight });
      strongestMatched = Math.max(strongestMatched, s);
      if (isConcept) conceptMatched = true;
    }
  };
  spec.groups.forEach((g, i) => consider(g, i === 0));
  if (spec.anyOf) consider(spec.anyOf, spec.groups.length === 0);
  if (parts.length === 0) return { confidence: null, nearMiss: 0 };
  // A near-miss counts only when the CONCEPT group matched and exactly
  // one (context) group missed — matching «النهارده» alone must not make
  // every today-intent a near-miss rival for every other reading.
  if (missed > 0) return { confidence: null, nearMiss: missed === 1 && conceptMatched ? strongestMatched : 0 };
  let totalWeight = 0;
  let weighted = 0;
  for (const p of parts) {
    weighted += p.score * p.weight;
    totalWeight += p.weight;
  }
  let confidence = weighted / totalWeight;
  if (spec.boosters.length) {
    let bestBooster = 0;
    for (const b of spec.boosters) bestBooster = Math.max(bestBooster, b.weight * cueMatchScore(norm, toks, b.text));
    if (bestBooster > 0) confidence += (1 - confidence) * 0.25 * bestBooster;
  }
  return { confidence, nearMiss: 0 };
}

/**
 * Split normalized tokens into clauses at the attached conjunction «و»
 * («وكام» starts a new clause) and at a standalone «و» — compound
 * questions score per clause as well as on the whole text.
 */
function clauseTokenSets(toks: string[]): string[][] {
  const sets: string[][] = [];
  let current: string[] = [];
  for (const t of toks) {
    if (t === 'و' && current.length > 0) {
      sets.push(current);
      current = [];
    } else if (t.length > 1 && t.startsWith('و') && current.length > 0) {
      sets.push(current);
      current = [t.slice(1)];
    } else {
      current.push(t);
    }
  }
  if (current.length > 0) sets.push(current);
  return sets.filter((s) => s.length > 0);
}

// ---------------------------------------------------------------------------
// The classifier
// ---------------------------------------------------------------------------

/** Options for one classification pass. */
export interface ClassifyOptions {
  /**
   * Entity-aware lifts, by intent name: an intent whose entities are
   * actually present in the caller's data (a named student who exists, a
   * named group) gets its confidence multiplied by (1 + boost), capped
   * at 1. Evidence from the world, not from the wording — it can break a
   * tie toward the reading the session can actually answer, and it never
   * qualifies an intent on its own (an unqualified intent stays
   * unqualified: boosts apply to computed confidences only).
   */
  boosts?: Record<string, number>;
}

export class IntentClassifier {
  private specs: PreparedSpec[];

  constructor(specs: IntentSpec[]) {
    this.specs = specs.map(prepare);
  }

  /** Qualified intents with confidences for one text (one clause or whole), suppression applied, best first. */
  private scoreAll(norm: string, toks: string[], boosts?: Record<string, number>): { ranked: ScoredIntent[]; nearMisses: ScoredIntent[] } {
    const scored: ScoredIntent[] = [];
    const nearMisses: ScoredIntent[] = [];
    for (const spec of this.specs) {
      if (spec.veto.some((v) => vetoHit(toks, v))) continue;
      const s = scoreIntent(spec, norm, toks);
      if (s.confidence !== null) {
        const lift = boosts?.[spec.name] ?? 0;
        scored.push({ name: spec.name, score: lift !== 0 ? Math.min(1, Math.max(0, s.confidence * (1 + lift))) : s.confidence });
      } else if (s.nearMiss > 0) nearMisses.push({ name: spec.name, score: s.nearMiss });
    }
    const ranked = scored
      .filter(
        (s) =>
          // A reading may silence a declared-weaker reading only when it
          // is at least as strong itself (a 0.05 tolerance band covers
          // one typo'd cue word) — a 0.79 absence reading must not
          // suppress a 1.0 repeated-absence reading it happens to share
          // vocabulary with.
          !scored.some((other) => {
            if (other.name === s.name || other.score < INTENT_ROUTE_CONFIDENCE || other.score + 0.05 < s.score) return false;
            const spec = this.specs.find((r) => r.name === other.name);
            return (spec?.suppresses ?? []).includes(s.name);
          }),
      )
      .sort((a, b) => b.score - a.score);
    return { ranked, nearMisses };
  }

  classify(text: string, opts?: ClassifyOptions): Classification {
    const norm = normalize(text);
    const toks = tokens(text);
    if (!toks.length) return { kind: 'none', ranked: [], parts: [] };

    // Confidence per intent = best of whole-text and per-clause scoring.
    const best = new Map<string, number>();
    const near = new Map<string, number>();
    const absorb = (n: string, t: string[]) => {
      const { ranked, nearMisses } = this.scoreAll(n, t, opts?.boosts);
      for (const r of ranked) best.set(r.name, Math.max(best.get(r.name) ?? 0, r.score));
      for (const r of nearMisses) near.set(r.name, Math.max(near.get(r.name) ?? 0, r.score));
    };
    absorb(norm, toks);
    const clauses = clauseTokenSets(toks);
    for (const clause of clauses) {
      if (clause.length === toks.length) continue;
      absorb(clause.join(' '), clause);
    }
    const ranked: ScoredIntent[] = [...best.entries()]
      .map(([name, score]) => ({ name, score }))
      .sort((a, b) => b.score - a.score);

    // Compound parts: the confident winner of each clause, in order.
    const parts: ScoredIntent[] = [];
    for (const clause of clauses) {
      if (clause.length === toks.length) continue;
      const { ranked: clauseRanked } = this.scoreAll(clause.join(' '), clause, opts?.boosts);
      const top = clauseRanked[0];
      if (top && top.score >= INTENT_ROUTE_CONFIDENCE && !parts.some((p) => p.name === top.name)) {
        parts.push(top);
      }
    }
    if (clauses.length <= 1 && ranked.length) {
      const top = ranked[0];
      if (top.score >= INTENT_ROUTE_CONFIDENCE) parts.push(top);
    }

    if (!ranked.length) return { kind: 'none', ranked, parts };
    const winner = ranked[0];
    if (winner.score < INTENT_ROUTE_CONFIDENCE) return { kind: 'none', ranked, parts };

    const tieMargin = Math.min(INTENT_TIE_MARGIN, Math.max(0.08, winner.score * 0.1));
    const tied = ranked.filter((r) => winner.score - r.score <= tieMargin);
    if (tied.length > 1) {
      return { kind: 'clarify', candidates: tied.slice(0, 3), ranked, parts };
    }
    // Near-miss rule: a rival that matched every group but one context
    // group makes the reading genuinely ambiguous only when its concept
    // evidence is STRONGER than the winner's full confidence — a rival
    // that merely ties the winner (the same typo'd word feeding both
    // readings) does not outweigh a complete qualification, and a
    // near-certain winner is never challenged.
    if (winner.score < NEAR_CERTAIN) {
      const rival = [...near.entries()]
        .filter(([name, s]) => name !== winner.name && s > winner.score)
        .sort((a, b) => b[1] - a[1])[0];
      if (rival) {
        const candidates = [winner, { name: rival[0], score: rival[1] }].sort((a, b) => b.score - a.score);
        return { kind: 'clarify', candidates, ranked, parts };
      }
    }
    return { kind: 'route', name: winner.name, score: winner.score, ranked, parts };
  }
}

/**
 * A text's learning signature: its stemmed content tokens, sorted and
 * joined. Two phrasings of the same question share a signature even when
 * their word order or inflection differs — this is the key under which a
 * session remembers "when I ask like THIS, I mean THAT intent" after the
 * user corrects a clarification once.
 */
export function textSignature(text: string): string {
  const stems = tokens(text).map(stemArabicToken).filter((t) => t.length >= 2);
  return [...new Set(stems)].sort().join('|');
}

/**
 * Fuzzy signature similarity in [0, 1]: for each stem of the smaller
 * signature, its best rich similarity against the other signature's
 * stems, averaged. A re-typed correction («مين اتأخر؟» after «مين
 * اتاخر؟») still matches its learned entry.
 */
export function signatureSimilarity(a: string, b: string): number {
  if (!a || !b) return 0;
  if (a === b) return 1;
  const as = a.split('|');
  const bs = b.split('|');
  const [small, big] = as.length <= bs.length ? [as, bs] : [bs, as];
  if (!small.length) return 0;
  let sum = 0;
  for (const s of small) {
    let best = 0;
    for (const t of big) best = Math.max(best, richTokenSimilarity(s, t));
    sum += best;
  }
  return sum / small.length;
}

/**
 * Compatibility wrapper for the pre-brain call sites: returns the routed
 * winner only (clarify/none → null), accepting legacy phrase rules or
 * full registry specs.
 */
export class IntentMatcher {
  private classifier: IntentClassifier;
  constructor(rules: (IntentRule | IntentSpec)[]) {
    this.classifier = new IntentClassifier(rules.map((r) => ('phrases' in r ? specFromRule(r) : r)));
  }
  match(text: string): IntentResult | null {
    const c = this.classifier.classify(text);
    return c.kind === 'route' ? { name: c.name, score: c.score } : null;
  }
  classify(text: string): Classification {
    return this.classifier.classify(text);
  }
}

// ---------------------------------------------------------------------------
// Yes/no + numbers (unchanged semantics from the pre-brain engine)
// ---------------------------------------------------------------------------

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

/**
 * A numeric threshold phrased in words: «مرتين» = 2, «تلات مرات» = 3,
 * «اكتر من خمس مرات» = 5. Returns null when the text names no count.
 * (The dual forms مرتين/حصتين were the assistant's #309 delta lesson.)
 */
const COUNT_WORDS: Record<string, number> = {
  مره: 1, مرة: 1, مرتين: 2, مرتان: 2, تلات: 3, ثلاث: 3, اربع: 4, خمس: 5, ست: 6, سبع: 7, تمن: 8, ثمان: 8, تسع: 9, عشر: 10,
};
export function countThreshold(text: string): number | null {
  const n = firstNumber(text);
  if (n !== null) return n;
  for (const t of tokens(text)) {
    const v = COUNT_WORDS[t];
    if (v !== undefined) return v;
  }
  return null;
}
