import type { MisterData } from './data.ts';
import type { Role } from './roles.ts';

/**
 * Proactive notifications for the Mister bot — built ready to run.
 *
 * Three scheduled digests, computed from the same data the reactive bot
 * reads (never a second source of truth):
 * - repeated_absence → the teacher: students at/over the absence threshold.
 * - late_dues        → the teacher: overdue invoices roll-up.
 * - daily_close      → the teacher: end-of-day summary (sessions, absence,
 *                      dues) — the proactive twin of «ملخص اليوم».
 * - child_absence    → each guardian: ONLY their own child's absence
 *                      today / repeated absence (same isolation rule as
 *                      the reactive audience guide — the recipient's bound
 *                      children list is the scope, by construction).
 *
 * Channel discipline (official platform rules, research 2026-12-03):
 * - Telegram: free-form, send immediately.
 * - WhatsApp: free-form ONLY inside the 24-hour service window (24h
 *   after the recipient's last inbound message). Outside the window the
 *   message goes out as a pre-approved TEMPLATE message (named template
 *   + parameters) — the builder attaches the template whenever the
 *   window is closed or unknown, so a caller can never accidentally
 *   send free-form outside the window.
 *
 * A send log (dedupe keys: recipient|kind|date[|child]) makes runs
 * idempotent: re-running the same day's job sends nothing twice, and
 * the log itself snapshots/restores like the session store.
 */

export type ProactiveKind = 'repeated_absence' | 'late_dues' | 'daily_close' | 'child_absence';
export type NotifyChannel = 'telegram' | 'whatsapp';

/** WhatsApp free-form service window: 24 hours after the last inbound. */
export const WA_SERVICE_WINDOW_MS = 24 * 60 * 60 * 1000;

/** Pre-approved template names per kind (registered with Meta out of band). */
export const PROACTIVE_TEMPLATES: Record<ProactiveKind, string> = {
  repeated_absence: 'mister_repeated_absence',
  late_dues: 'mister_late_dues',
  daily_close: 'mister_daily_close',
  child_absence: 'mister_child_absence',
};

export interface NotifyRecipient {
  /** Stable recipient id (dedupe + log key part). */
  id: string;
  channel: NotifyChannel;
  name: string;
  role: Role;
  /** Guardian scope: their children's student ids. Empty for other roles. */
  childrenIds?: string[];
  /** Ms epoch of the recipient's last inbound message, when known. */
  lastInboundAt?: number;
}

export interface OutboundMessage {
  recipientId: string;
  channel: NotifyChannel;
  kind: ProactiveKind;
  /** Full free-form text (Telegram always; WhatsApp inside the window). */
  text: string;
  /** Set exactly when the message must go out as a WhatsApp template. */
  template?: { name: string; params: string[] };
  /** Dedupe key recorded in the send log after a successful send. */
  key: string;
}

export interface ChannelSender {
  send(msg: OutboundMessage): void | Promise<void>;
}

/** Idempotency log for proactive sends. JSON snapshot/restore included. */
export class SendLog {
  private sent = new Map<string, number>();

  has(key: string): boolean {
    return this.sent.has(key);
  }

  mark(key: string, at: number): void {
    this.sent.set(key, at);
  }

  get size(): number {
    return this.sent.size;
  }

  snapshot(): string {
    return JSON.stringify(Object.fromEntries(this.sent));
  }

  restore(json: string): number {
    let parsed: unknown;
    try {
      parsed = JSON.parse(json);
    } catch (e) {
      throw new Error(`send-log snapshot is not valid JSON: ${(e as Error).message}`);
    }
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
      throw new Error('send-log snapshot must be a JSON object keyed by dedupe key');
    }
    this.sent = new Map(Object.entries(parsed as Record<string, number>));
    return this.sent.size;
  }
}

export interface NotifyDeps {
  data: MisterData;
  recipients: NotifyRecipient[];
  sender: ChannelSender;
  log?: SendLog;
  /** Clock; defaults to Date.now. Injected in tests. */
  now?: () => number;
  /** Absence count that counts as "repeated". Default 2. */
  absenceThreshold?: number;
}

export interface NotifyRunResult {
  sent: OutboundMessage[];
  skipped: { key: string; reason: 'duplicate' | 'send_failed'; error?: string }[];
}

const DAY_NAMES = ['الأحد', 'الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت'];

export class ProactiveNotifier {
  private data: MisterData;
  private recipients: NotifyRecipient[];
  private sender: ChannelSender;
  private log: SendLog;
  private now: () => number;
  private threshold: number;

  constructor(deps: NotifyDeps) {
    this.data = deps.data;
    this.recipients = deps.recipients;
    this.sender = deps.sender;
    this.log = deps.log ?? new SendLog();
    this.now = deps.now ?? (() => Date.now());
    this.threshold = deps.absenceThreshold ?? 2;
  }

  /** Build every candidate message for a date, without sending anything. */
  build(today: string): OutboundMessage[] {
    const out: OutboundMessage[] = [];
    for (const r of this.recipients) {
      if (r.role === 'teacher') out.push(...this.teacherMessages(r, today));
      else if (r.role === 'guardian') out.push(...this.guardianMessages(r, today));
    }
    return out;
  }

  /**
   * Build + send one day's digests. Duplicates (same dedupe key already
   * in the log) are skipped; a failed send is reported in `skipped` and
   * NOT logged, so the next run retries it.
   */
  async run(today: string): Promise<NotifyRunResult> {
    const sent: OutboundMessage[] = [];
    const skipped: NotifyRunResult['skipped'] = [];
    for (const msg of this.build(today)) {
      if (this.log.has(msg.key)) {
        skipped.push({ key: msg.key, reason: 'duplicate' });
        continue;
      }
      try {
        await this.sender.send(msg);
        this.log.mark(msg.key, this.now());
        sent.push(msg);
      } catch (e) {
        // Surfaced in the run result (and left unlogged for retry) — never swallowed.
        skipped.push({ key: msg.key, reason: 'send_failed', error: (e as Error).message });
      }
    }
    return { sent, skipped };
  }

  // ---------- message builders ----------

  /** Attach a template when the channel rules require one. */
  private shape(r: NotifyRecipient, kind: ProactiveKind, key: string, text: string, params: string[]): OutboundMessage {
    const base: OutboundMessage = { recipientId: r.id, channel: r.channel, kind, text, key };
    if (r.channel === 'telegram') return base;
    const inWindow = r.lastInboundAt !== undefined && this.now() - r.lastInboundAt <= WA_SERVICE_WINDOW_MS;
    if (inWindow) return base;
    return { ...base, template: { name: PROACTIVE_TEMPLATES[kind], params } };
  }

  private nameOf(sid: string): string {
    return this.data.students().find((s) => s.id === sid)?.name ?? '؟';
  }

  private repeatedAbsenceRows(): { sid: string; count: number }[] {
    const counts = new Map<string, number>();
    for (const a of this.data.attendance()) {
      if (a.status === 'absent') counts.set(a.studentId, (counts.get(a.studentId) ?? 0) + 1);
    }
    return [...counts.entries()]
      .filter(([, n]) => n >= this.threshold)
      .map(([sid, count]) => ({ sid, count }))
      .sort((a, b) => b.count - a.count);
  }

  private teacherMessages(r: NotifyRecipient, today: string): OutboundMessage[] {
    const msgs: OutboundMessage[] = [];

    const repeated = this.repeatedAbsenceRows();
    if (repeated.length) {
      const lines = repeated.map((x) => `• ${this.nameOf(x.sid)}: غاب ${x.count} مرات`).join('\n');
      const text = `🚨 تنبيه غياب متكرر:\n${lines}\nيستحسن المتابعة معاهم.`;
      msgs.push(this.shape(r, 'repeated_absence', `${r.id}|repeated_absence|${today}`, text,
        [String(repeated.length), repeated.map((x) => this.nameOf(x.sid)).join('، ')]));
    }

    const due = this.data.invoices().filter((i) => i.due <= today && i.amount > i.paid);
    if (due.length) {
      const total = due.reduce((a, i) => a + i.amount - i.paid, 0);
      const names = [...new Set(due.map((i) => this.nameOf(i.studentId)))];
      const text = `💰 تنبيه مستحقات متأخرة: ${due.length} فاتورة بإجمالي ${total} ج (${names.join('، ')}).`;
      msgs.push(this.shape(r, 'late_dues', `${r.id}|late_dues|${today}`, text, [String(due.length), String(total)]));
    }

    const dow = new Date(today + 'T12:00:00Z').getUTCDay();
    const sessions = this.data.groups().filter((g) => g.day === dow);
    const extra = (this.data.extraSessions?.() ?? []).filter((x) => x.date === today);
    const abs = this.data.attendance().filter((a) => a.date === today && a.status === 'absent');
    const late = this.data.attendance().filter((a) => a.date === today && a.status === 'late');
    const lines = [
      `📋 ملخص نهاية يوم ${DAY_NAMES[dow]} ${today.slice(8)}/${today.slice(5, 7)}:`,
      `📅 حصص النهارده: ${sessions.length + extra.length}${sessions.length ? ' (' + sessions.map((g) => g.name).join('، ') + ')' : ''}`,
      `🚫 غياب النهارده: ${abs.length ? abs.map((a) => this.nameOf(a.studentId)).join('، ') : 'مفيش'}`,
      `⏰ اتأخر النهارده: ${late.length ? late.map((a) => this.nameOf(a.studentId)).join('، ') : 'مفيش'}`,
      `💰 مستحقات متأخرة: ${due.length} فاتورة بإجمالي ${due.reduce((a, i) => a + i.amount - i.paid, 0)} ج`,
    ];
    msgs.push(this.shape(r, 'daily_close', `${r.id}|daily_close|${today}`, lines.join('\n'),
      [today.slice(8) + '/' + today.slice(5, 7), String(abs.length), String(due.length)]));
    return msgs;
  }

  private guardianMessages(r: NotifyRecipient, today: string): OutboundMessage[] {
    const msgs: OutboundMessage[] = [];
    const repeated = new Map(this.repeatedAbsenceRows().map((x) => [x.sid, x.count]));
    for (const sid of r.childrenIds ?? []) {
      const todayRow = this.data.attendance().find((a) => a.studentId === sid && a.date === today);
      const count = repeated.get(sid);
      if (todayRow?.status !== 'absent' && count === undefined) continue;
      const name = this.nameOf(sid);
      const parts: string[] = [];
      if (todayRow?.status === 'absent') parts.push('🚫 غاب النهارده.');
      if (count !== undefined) parts.push(`⚠️ الغياب بقى متكرر: ${count} مرات لحد دلوقتي.`);
      msgs.push(this.shape(r, 'child_absence', `${r.id}|child_absence|${today}|${sid}`, `${name}: ${parts.join(' ')}`,
        [name, todayRow?.status === 'absent' ? 'غاب النهارده' : 'غياب متكرر']));
    }
    return msgs;
  }
}
