/**
 * Booking-funnel measurement for the Mister bot (owner improvement item 6):
 * how many guided write flows ("bookings") START, how many COMPLETE, and
 * how many are ABANDONED mid-flow — per teacher, per channel, per day.
 *
 * What a "booking" is here: the guide's three multi-step write flows
 * (mister/guide.ts) — add student, add group, add extra session. They are
 * the bot's only start → steps → confirm funnels:
 * - booking_started   — a start entry point ran (flow:add_student /
 *                       flow:add_group / flow:add_session tap, or one of
 *                       the typed trigger phrases).
 * - booking_step      — the open flow advanced to a different step.
 * - booking_completed — the confirmation was accepted AND the write
 *                       succeeded (the guide's `flow_done` replies).
 * - booking_abandoned — the flow died unfinished: explicit cancel
 *                       (nav:cancel / «لا» / cfm:no / menu exit) with
 *                       reason 'cancel', or the idle-TTL expiry
 *                       (session_expired) with reason 'expired'.
 *
 * PRIVACY BY CONSTRUCTION: an event carries ONLY abstract keys — teacher
 * id, channel, day, flow name, event kind, step kind, abandon reason.
 * No message text, no names, no phone numbers, no payload of any kind is
 * ever recorded, so the store can never become a transcript.
 *
 * Storage follows the project store pattern (mister/directory-source.ts):
 * an interface + an in-memory implementation + a Supabase implementation
 * behind env config (host allow-list, token from env, snapshot load()).
 * With nothing configured, buildFunnelStore returns the in-memory store:
 * measurement still works inside the process and nothing breaks — it is
 * simply not persisted (documented behavior, not a silent gap).
 */

export type FunnelChannel = 'telegram' | 'whatsapp';
export type FunnelFlow = 'add_student' | 'add_group' | 'add_session';
export type FunnelEventKind = 'booking_started' | 'booking_step' | 'booking_completed' | 'booking_abandoned';
export type FunnelAbandonReason = 'cancel' | 'expired';

export interface FunnelEvent {
  /** The verified teacher whose flow this is (directory teacher id). */
  teacherId: string;
  channel: FunnelChannel;
  /** yyyy-mm-dd — the bot's "today" when the event happened. */
  day: string;
  flow: FunnelFlow;
  kind: FunnelEventKind;
  /** Guide flow-step kind the event is attached to (e.g. 'add_student_phone'). */
  step?: string;
  /** Only for booking_abandoned. */
  reason?: FunnelAbandonReason;
}

export interface FunnelFilter {
  teacherId?: string;
  channel?: FunnelChannel;
  flow?: FunnelFlow;
  /** Exact day (yyyy-mm-dd). */
  day?: string;
  /** Inclusive day range; combine freely with the exact filters. */
  fromDay?: string;
  toDay?: string;
}

export interface FunnelStore {
  /** Synchronous by design (the guide is synchronous): implementations
   *  keep a local snapshot and persist asynchronously behind it. */
  record(event: FunnelEvent): void;
  /** Synchronous snapshot read, filtered. */
  list(filter?: FunnelFilter): FunnelEvent[];
  /** Resolve when queued async persistence has settled (tests, shutdown). */
  flush(): Promise<void>;
}

export const FUNNEL_FLOWS: FunnelFlow[] = ['add_student', 'add_group', 'add_session'];
export const FUNNEL_CHANNELS: FunnelChannel[] = ['telegram', 'whatsapp'];
const EVENT_KINDS: FunnelEventKind[] = ['booking_started', 'booking_step', 'booking_completed', 'booking_abandoned'];
const ABANDON_REASONS: FunnelAbandonReason[] = ['cancel', 'expired'];
const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;

export const FUNNEL_FLOW_LABELS: Record<FunnelFlow, string> = {
  add_student: 'إضافة طالب',
  add_group: 'إضافة مجموعة',
  add_session: 'حصة إضافية',
};

export const FUNNEL_CHANNEL_LABELS: Record<FunnelChannel, string> = {
  telegram: 'تليجرام',
  whatsapp: 'واتساب',
};

function matches(e: FunnelEvent, f?: FunnelFilter): boolean {
  if (!f) return true;
  if (f.teacherId !== undefined && e.teacherId !== f.teacherId) return false;
  if (f.channel !== undefined && e.channel !== f.channel) return false;
  if (f.flow !== undefined && e.flow !== f.flow) return false;
  if (f.day !== undefined && e.day !== f.day) return false;
  if (f.fromDay !== undefined && e.day < f.fromDay) return false;
  if (f.toDay !== undefined && e.day > f.toDay) return false;
  return true;
}

// ---------- in-memory store (tests, unconfigured default) ----------

export class InMemoryFunnelStore implements FunnelStore {
  private events: FunnelEvent[] = [];
  record(event: FunnelEvent): void {
    this.events.push({ ...event });
  }
  list(filter?: FunnelFilter): FunnelEvent[] {
    return this.events.filter((e) => matches(e, filter)).map((e) => ({ ...e }));
  }
  async flush(): Promise<void> { /* nothing asynchronous to settle */ }
}

// ---------- Supabase store (adapter pattern of mister/directory-source.ts) ----------

export interface SupabaseFunnelConfig {
  url: string;
  anonKey: string;
  accessToken: string;
  /** Host allow-list — refuses any other host so the bot cannot be pointed at the wrong project. */
  allowedHosts: string[];
  /** Events table in the app project. Default 'bot_funnel_events' (see funnel-schema.sql). */
  table?: string;
  fetchImpl?: typeof fetch;
  pageSize?: number;
  /** Persistence failures land here (default: console.error). A failed
   *  write never throws into the conversation — the event stays in the
   *  local snapshot and the failure is reported, not swallowed. */
  onError?: (err: Error) => void;
}

interface FunnelRow {
  teacher_id: string;
  channel: string;
  day: string;
  flow: string;
  kind: string;
  step?: string | null;
  reason?: string | null;
}

function rowToEvent(r: FunnelRow): FunnelEvent | undefined {
  if (typeof r.teacher_id !== 'string' || !r.teacher_id) return undefined;
  if (!FUNNEL_CHANNELS.includes(r.channel as FunnelChannel)) return undefined;
  if (typeof r.day !== 'string' || !DAY_RE.test(r.day)) return undefined;
  if (!FUNNEL_FLOWS.includes(r.flow as FunnelFlow)) return undefined;
  if (!EVENT_KINDS.includes(r.kind as FunnelEventKind)) return undefined;
  const e: FunnelEvent = {
    teacherId: r.teacher_id,
    channel: r.channel as FunnelChannel,
    day: r.day,
    flow: r.flow as FunnelFlow,
    kind: r.kind as FunnelEventKind,
  };
  if (typeof r.step === 'string' && r.step) e.step = r.step;
  if (typeof r.reason === 'string' && ABANDON_REASONS.includes(r.reason as FunnelAbandonReason)) {
    e.reason = r.reason as FunnelAbandonReason;
  }
  return e;
}

/**
 * Funnel events backed by the app's Supabase project (PostgREST).
 * record() appends to the local snapshot synchronously (so list() and the
 * in-bot report are always consistent) and queues the insert behind it;
 * load() snapshots existing rows once, like the directory adapters.
 */
export class SupabaseFunnelStore implements FunnelStore {
  private cfg: SupabaseFunnelConfig;
  private events: FunnelEvent[] = [];
  private pending: Promise<void>[] = [];

  constructor(cfg: SupabaseFunnelConfig) {
    const host = new URL(cfg.url).hostname;
    if (!cfg.allowedHosts.includes(host)) throw new Error(`host not allowed: ${host}`);
    if (!cfg.accessToken) throw new Error('missing access token');
    this.cfg = cfg;
  }

  private get table(): string { return this.cfg.table ?? 'bot_funnel_events'; }

  private reportError(err: Error): void {
    if (this.cfg.onError) this.cfg.onError(err);
    else console.error(`funnel store: ${err.message}`);
  }

  async load(): Promise<void> {
    const f = this.cfg.fetchImpl ?? fetch;
    const size = this.cfg.pageSize ?? 1000;
    const cols = 'teacher_id,channel,day,flow,kind,step,reason';
    const out: FunnelEvent[] = [];
    for (let from = 0; ; from += size) {
      const res = await f(`${this.cfg.url}/rest/v1/${encodeURIComponent(this.table)}?select=${encodeURIComponent(cols)}`, {
        method: 'GET',
        headers: { apikey: this.cfg.anonKey, authorization: `Bearer ${this.cfg.accessToken}`, range: `${from}-${from + size - 1}`, 'range-unit': 'items' },
      });
      if (!res.ok) throw new Error(`${this.table}: HTTP ${res.status}`);
      const rows = (await res.json()) as FunnelRow[];
      for (const r of rows) {
        const e = rowToEvent(r);
        if (e) out.push(e);
      }
      if (rows.length < size) break;
    }
    this.events = out;
  }

  record(event: FunnelEvent): void {
    this.events.push({ ...event });
    const f = this.cfg.fetchImpl ?? fetch;
    const body: FunnelRow = {
      teacher_id: event.teacherId,
      channel: event.channel,
      day: event.day,
      flow: event.flow,
      kind: event.kind,
      step: event.step ?? null,
      reason: event.reason ?? null,
    };
    const p = (async () => {
      try {
        const res = await f(`${this.cfg.url}/rest/v1/${encodeURIComponent(this.table)}`, {
          method: 'POST',
          headers: {
            apikey: this.cfg.anonKey,
            authorization: `Bearer ${this.cfg.accessToken}`,
            'content-type': 'application/json',
            prefer: 'return=minimal',
          },
          body: JSON.stringify(body),
        });
        if (!res.ok) throw new Error(`${this.table} insert: HTTP ${res.status}`);
      } catch (err) {
        this.reportError(err as Error);
      }
    })();
    this.pending.push(p);
  }

  list(filter?: FunnelFilter): FunnelEvent[] {
    return this.events.filter((e) => matches(e, filter)).map((e) => ({ ...e }));
  }

  async flush(): Promise<void> {
    const queued = this.pending;
    this.pending = [];
    await Promise.allSettled(queued);
  }
}

// ---------- env wiring ----------

/**
 * Build the funnel store from env. With MISTER_FUNNEL_SUPABASE_URL unset
 * the result is the in-memory store (measurement works, nothing persists,
 * nothing breaks). With it set, the ANON_KEY / TOKEN / ALLOWED_HOSTS
 * companions are required — a half-configured persistent store fails loud
 * at startup instead of silently dropping events.
 *
 * - MISTER_FUNNEL_SUPABASE_URL
 * - MISTER_FUNNEL_SUPABASE_ANON_KEY
 * - MISTER_FUNNEL_SUPABASE_TOKEN (bot-dedicated token for the funnel table only)
 * - MISTER_FUNNEL_ALLOWED_HOSTS (comma-separated)
 */
export async function buildFunnelStore(env: Record<string, string | undefined>): Promise<FunnelStore> {
  if (!env.MISTER_FUNNEL_SUPABASE_URL) return new InMemoryFunnelStore();
  const anonKey = env.MISTER_FUNNEL_SUPABASE_ANON_KEY;
  const accessToken = env.MISTER_FUNNEL_SUPABASE_TOKEN;
  if (!anonKey || !accessToken) {
    throw new Error('MISTER_FUNNEL_SUPABASE_URL requires MISTER_FUNNEL_SUPABASE_ANON_KEY and MISTER_FUNNEL_SUPABASE_TOKEN');
  }
  const allowedHosts = (env.MISTER_FUNNEL_ALLOWED_HOSTS ?? '').split(',').map((h) => h.trim()).filter(Boolean);
  const store = new SupabaseFunnelStore({ url: env.MISTER_FUNNEL_SUPABASE_URL, anonKey, accessToken, allowedHosts });
  await store.load();
  return store;
}

// ---------- aggregation / report ----------

export interface FunnelBucket {
  started: number;
  steps: number;
  completed: number;
  abandoned: number;
  /** completed / started; null when nothing started (no invented rate). */
  completionRate: number | null;
}

export interface FunnelSummary extends FunnelBucket {
  abandonedByReason: Record<FunnelAbandonReason, number>;
  byFlow: Record<FunnelFlow, FunnelBucket>;
  byChannel: Record<FunnelChannel, FunnelBucket>;
}

function bucket(events: FunnelEvent[]): FunnelBucket {
  let started = 0, steps = 0, completed = 0, abandoned = 0;
  for (const e of events) {
    if (e.kind === 'booking_started') started++;
    else if (e.kind === 'booking_step') steps++;
    else if (e.kind === 'booking_completed') completed++;
    else abandoned++;
  }
  return { started, steps, completed, abandoned, completionRate: started ? completed / started : null };
}

/** Aggregate events (optionally pre-filtered) into funnel totals. */
export function summarizeFunnel(events: FunnelEvent[], filter?: FunnelFilter): FunnelSummary {
  const rows = filter ? events.filter((e) => matches(e, filter)) : [...events];
  const base = bucket(rows);
  const abandonedByReason: Record<FunnelAbandonReason, number> = { cancel: 0, expired: 0 };
  for (const e of rows) {
    if (e.kind === 'booking_abandoned' && e.reason) abandonedByReason[e.reason]++;
  }
  const byFlow = {} as Record<FunnelFlow, FunnelBucket>;
  for (const flow of FUNNEL_FLOWS) byFlow[flow] = bucket(rows.filter((e) => e.flow === flow));
  const byChannel = {} as Record<FunnelChannel, FunnelBucket>;
  for (const ch of FUNNEL_CHANNELS) byChannel[ch] = bucket(rows.filter((e) => e.channel === ch));
  return { ...base, abandonedByReason, byFlow, byChannel };
}

const pct = (rate: number | null): string => (rate === null ? '—' : `${Math.round(rate * 100)}٪`);

/** Arabic funnel report for the teacher-facing reports menu. */
export function funnelReportText(summary: FunnelSummary, scopeLabel: string): string {
  if (!summary.started) return `📈 تحويل الحجوزات — ${scopeLabel}: مفيش عمليات بدأت لسه.`;
  const lines = [
    `📈 تحويل الحجوزات — ${scopeLabel}:`,
    `بدأت ${summary.started} · اكتملت ${summary.completed} (${pct(summary.completionRate)}) · اتسابت ${summary.abandoned} (إلغاء ${summary.abandonedByReason.cancel} · انتهت الجلسة ${summary.abandonedByReason.expired})`,
  ];
  for (const flow of FUNNEL_FLOWS) {
    const b = summary.byFlow[flow];
    if (!b.started) continue;
    lines.push(`• ${FUNNEL_FLOW_LABELS[flow]}: بدأت ${b.started} · اكتملت ${b.completed} · اتسابت ${b.abandoned}`);
  }
  const channelParts = FUNNEL_CHANNELS
    .filter((ch) => summary.byChannel[ch].started > 0)
    .map((ch) => `${FUNNEL_CHANNEL_LABELS[ch]}: بدأت ${summary.byChannel[ch].started} واكتملت ${summary.byChannel[ch].completed}`);
  if (channelParts.length) lines.push(`حسب القناة — ${channelParts.join(' · ')}`);
  return lines.join('\n');
}
