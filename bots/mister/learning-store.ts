/**
 * Durable per-teacher learning for the Mister bots — the persistence
 * layer for the signals PR #321 taught the guide to learn:
 *
 * - `learned`: text-signature → intent corrections. When a teacher
 *   resolves a clarification by tapping a candidate button, the asked
 *   text's signature is remembered and a similar re-ask routes directly.
 * - `picks`: intent pick counts (clarification taps + capability taps).
 *   An intent the teacher keeps picking (≥ 2, strictly the most)
 *   resolves later ties silently.
 *
 * In #321 both lived only inside the guide session, so they died with
 * the session. This module stores them DURABLY, keyed by the verified
 * teacher id: loaded when a teacher's session starts, updated on every
 * confirmed signal (the exact #321 confirmation points — a resolved
 * clarification tap or a capability tap; this layer widens NOTHING
 * about what counts as learning), and strictly isolated per teacher —
 * one teacher's corrections are never read into another's session.
 *
 * The shape follows the directory-source pattern (mister/
 * directory-source.ts): an interface, an in-memory implementation, and
 * a Supabase implementation driven by a config object with a host
 * allow-list and an env-supplied token, snapshot-loaded by load() so
 * reads stay synchronous for the guide.
 *
 * When nothing is configured, no store is built and the guide behaves
 * exactly as in #321 (session-scoped learning) — this layer is purely
 * additive.
 */

/** The learned signals of one teacher — plain JSON data by design. */
export interface TeacherLearning {
  /** Text signature → intent corrections (guide session.learned). */
  learned: Record<string, string>;
  /** Intent pick counts (guide session.picks). */
  picks: Record<string, number>;
}

/**
 * A per-teacher learning store. Reads are synchronous (snapshot
 * semantics, like the directories); record() persists the teacher's
 * FULL current learning state — the guide owns the state, the store
 * only keeps it.
 */
export interface LearningStore {
  /** The teacher's persisted learning, or undefined when none exists. */
  get(teacherId: string): TeacherLearning | undefined;
  /** Persist the teacher's learning state (called on a confirmed signal). */
  record(teacherId: string, learning: TeacherLearning): void;
}

function cloneLearning(l: TeacherLearning): TeacherLearning {
  return { learned: { ...l.learned }, picks: { ...l.picks } };
}

/**
 * Sanitize an untrusted payload into a TeacherLearning: only
 * string→string corrections and string→positive-number pick counts
 * survive; anything else is dropped. A non-object yields undefined.
 */
export function parseTeacherLearning(raw: unknown): TeacherLearning | undefined {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return undefined;
  const o = raw as Record<string, unknown>;
  const learned: Record<string, string> = {};
  if (typeof o.learned === 'object' && o.learned !== null && !Array.isArray(o.learned)) {
    for (const [k, v] of Object.entries(o.learned as Record<string, unknown>)) {
      if (typeof v === 'string' && v) learned[k] = v;
    }
  }
  const picks: Record<string, number> = {};
  if (typeof o.picks === 'object' && o.picks !== null && !Array.isArray(o.picks)) {
    for (const [k, v] of Object.entries(o.picks as Record<string, unknown>)) {
      if (typeof v === 'number' && Number.isFinite(v) && v > 0) picks[k] = Math.floor(v);
    }
  }
  return { learned, picks };
}

// ---------- in-memory (tests, demo default when injected) ----------

export class InMemoryLearningStore implements LearningStore {
  private map = new Map<string, TeacherLearning>();

  get(teacherId: string): TeacherLearning | undefined {
    const l = this.map.get(teacherId);
    return l ? cloneLearning(l) : undefined;
  }

  record(teacherId: string, learning: TeacherLearning): void {
    this.map.set(teacherId, cloneLearning(learning));
  }
}

// ---------- Supabase (adapter pattern of mister/directory-source.ts) ----------

export interface SupabaseLearningConfig {
  url: string;
  anonKey: string;
  /**
   * Token with INSERT/UPDATE access to the learning table. This is NOT
   * the directories' read-only token: learning is written back. Keep it
   * a dedicated, least-privilege credential for this one table.
   */
  accessToken: string;
  /** Host allow-list — refuses any other host so the bot cannot be pointed at the wrong project. */
  allowedHosts: string[];
  /** Learning table in the app project. Default: bot_teacher_learning (see learning-schema.sql). */
  table?: string;
  columns?: { teacherId: string; learned: string; picks: string; updatedAt: string };
  fetchImpl?: typeof fetch;
  pageSize?: number;
  /**
   * Fate of a failed write-through: reported here (default console.error)
   * and NEVER thrown into the reply path — a storage outage must not
   * break the teacher's conversation; the in-snapshot state still
   * serves the session, and the next confirmed signal retries the write.
   */
  onError?: (err: Error) => void;
}

const DEFAULT_LEARNING_COLUMNS = { teacherId: 'teacher_id', learned: 'learned', picks: 'picks', updatedAt: 'updated_at' };

/**
 * Learning store backed by the bot_teacher_learning table (PostgREST).
 * load() snapshots every row once; get() reads the snapshot; record()
 * updates the snapshot synchronously and upserts the row in the
 * background (await flush() to drain pending writes, e.g. in tests or
 * at shutdown).
 */
export class SupabaseLearningStore implements LearningStore {
  private cfg: SupabaseLearningConfig;
  private cols: NonNullable<SupabaseLearningConfig['columns']>;
  private snap = new Map<string, TeacherLearning>();
  private pending = new Set<Promise<void>>();

  constructor(cfg: SupabaseLearningConfig) {
    const host = new URL(cfg.url).hostname;
    if (!cfg.allowedHosts.includes(host)) throw new Error(`host not allowed: ${host}`);
    if (!cfg.accessToken) throw new Error('missing access token');
    this.cfg = cfg;
    this.cols = cfg.columns ?? DEFAULT_LEARNING_COLUMNS;
  }

  private get table(): string { return this.cfg.table ?? 'bot_teacher_learning'; }

  async load(): Promise<void> {
    const f = this.cfg.fetchImpl ?? fetch;
    const size = this.cfg.pageSize ?? 1000;
    const out = new Map<string, TeacherLearning>();
    for (let from = 0; ; from += size) {
      const select = [this.cols.teacherId, this.cols.learned, this.cols.picks].join(',');
      const res = await f(`${this.cfg.url}/rest/v1/${encodeURIComponent(this.table)}?select=${encodeURIComponent(select)}`, {
        method: 'GET',
        headers: { apikey: this.cfg.anonKey, authorization: `Bearer ${this.cfg.accessToken}`, range: `${from}-${from + size - 1}`, 'range-unit': 'items' },
      });
      if (!res.ok) throw new Error(`${this.table}: HTTP ${res.status}`);
      const rows = (await res.json()) as Record<string, unknown>[];
      for (const r of rows) {
        const id = r[this.cols.teacherId];
        if (typeof id !== 'string' || !id) continue;
        const learning = parseTeacherLearning({ learned: r[this.cols.learned], picks: r[this.cols.picks] });
        if (learning) out.set(id, learning);
      }
      if (rows.length < size) break;
    }
    this.snap = out;
  }

  get(teacherId: string): TeacherLearning | undefined {
    const l = this.snap.get(teacherId);
    return l ? cloneLearning(l) : undefined;
  }

  record(teacherId: string, learning: TeacherLearning): void {
    this.snap.set(teacherId, cloneLearning(learning));
    const p = this.upsert(teacherId, cloneLearning(learning)).catch((err: Error) => {
      (this.cfg.onError ?? ((e: Error) => console.error(`learning store write failed for teacher ${teacherId}: ${e.message}`)))(err);
    });
    this.pending.add(p);
    void p.finally(() => this.pending.delete(p));
  }

  private async upsert(teacherId: string, learning: TeacherLearning): Promise<void> {
    const f = this.cfg.fetchImpl ?? fetch;
    const row: Record<string, unknown> = {
      [this.cols.teacherId]: teacherId,
      [this.cols.learned]: learning.learned,
      [this.cols.picks]: learning.picks,
      [this.cols.updatedAt]: new Date().toISOString(),
    };
    const res = await f(`${this.cfg.url}/rest/v1/${encodeURIComponent(this.table)}`, {
      method: 'POST',
      headers: {
        apikey: this.cfg.anonKey,
        authorization: `Bearer ${this.cfg.accessToken}`,
        'content-type': 'application/json',
        prefer: 'resolution=merge-duplicates,return=minimal',
      },
      body: JSON.stringify([row]),
    });
    if (!res.ok) throw new Error(`${this.table}: HTTP ${res.status}`);
  }

  /** Await every write-through started so far (tests, graceful shutdown). */
  async flush(): Promise<void> {
    await Promise.all([...this.pending]);
  }
}

// ---------- env wiring ----------

/**
 * Build the learning store from env. With nothing configured the result
 * is undefined and the guide keeps its #321 session-scoped behavior.
 *
 * - MISTER_LEARNING_SUPABASE_URL + MISTER_LEARNING_SUPABASE_ANON_KEY +
 *   MISTER_LEARNING_SUPABASE_TOKEN (write-capable, this table only) +
 *   MISTER_LEARNING_ALLOWED_HOSTS (comma-separated): enables the
 *   Supabase store (loaded here). The table must exist first — see
 *   mister/learning-schema.sql.
 */
export async function buildLearningStore(env: Record<string, string | undefined>): Promise<LearningStore | undefined> {
  if (!env.MISTER_LEARNING_SUPABASE_URL) return undefined;
  const anonKey = env.MISTER_LEARNING_SUPABASE_ANON_KEY;
  const accessToken = env.MISTER_LEARNING_SUPABASE_TOKEN;
  if (!anonKey || !accessToken) throw new Error('MISTER_LEARNING_SUPABASE_URL requires MISTER_LEARNING_SUPABASE_ANON_KEY and MISTER_LEARNING_SUPABASE_TOKEN');
  const allowedHosts = (env.MISTER_LEARNING_ALLOWED_HOSTS ?? '').split(',').map((h) => h.trim()).filter(Boolean);
  const store = new SupabaseLearningStore({ url: env.MISTER_LEARNING_SUPABASE_URL, anonKey, accessToken, allowedHosts });
  await store.load();
  return store;
}
