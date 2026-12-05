import type { MisterData, Student, Group, Invoice, Attendance, Grade, Homework, Submission } from './data.ts';
import { ImportedMisterData, type RawDataset } from './import.ts';

/**
 * Read-only Supabase (PostgREST) adapter SKELETON.
 * - Only issues GET requests. No insert/update/delete code exists.
 * - Table and column names are configuration, because the real schema is not confirmed yet.
 * - Auth: an access token for a READ-ONLY demo teacher (env), never hard-coded.
 * - Refuses URLs that are not on the allow-list (demo only), so it cannot be pointed at production by mistake.
 * - load() fetches once into an ImportedMisterData snapshot; refresh on a timer.
 */
export interface TableMap { table: string; columns: Record<string, string> } // our field -> their column
export interface SupabaseConfig {
  url: string; anonKey: string; accessToken: string;
  allowedHosts: string[];
  tables: {
    students: TableMap; groups: TableMap; invoices: TableMap; attendance: TableMap;
    /** Optional student-record tables; unconfigured = empty snapshots. */
    grades?: TableMap; homework?: TableMap; submissions?: TableMap;
  };
  fetchImpl?: typeof fetch; pageSize?: number;
}

export class SupabaseMisterData implements MisterData {
  private snap?: ImportedMisterData;
  private cfg: SupabaseConfig;
  constructor(cfg: SupabaseConfig) {
    const host = new URL(cfg.url).hostname;
    if (!cfg.allowedHosts.includes(host)) throw new Error(`host not allowed (demo only): ${host}`);
    if (!cfg.accessToken) throw new Error('missing access token');
    this.cfg = cfg;
  }

  private async fetchTable(m: TableMap): Promise<Record<string, unknown>[]> {
    const f = this.cfg.fetchImpl ?? fetch;
    const out: Record<string, unknown>[] = [];
    const size = this.cfg.pageSize ?? 1000;
    for (let from = 0; ; from += size) {
      const select = Object.values(m.columns).join(',');
      const res = await f(`${this.cfg.url}/rest/v1/${encodeURIComponent(m.table)}?select=${encodeURIComponent(select)}`, {
        method: 'GET',
        headers: { apikey: this.cfg.anonKey, authorization: `Bearer ${this.cfg.accessToken}`, range: `${from}-${from + size - 1}`, 'range-unit': 'items' },
      });
      if (!res.ok) throw new Error(`${m.table}: HTTP ${res.status}`);
      const rows = (await res.json()) as Record<string, unknown>[];
      for (const r of rows) out.push(Object.fromEntries(Object.entries(m.columns).map(([ours, theirs]) => [ours, r[theirs]])));
      if (rows.length < size) break;
    }
    return out;
  }

  async load(): Promise<void> {
    const t = this.cfg.tables;
    const [students, groups, invoices, attendance] = await Promise.all([t.students, t.groups, t.invoices, t.attendance].map((m) => this.fetchTable(m)));
    const opt = async (m?: TableMap) => (m ? this.fetchTable(m) : undefined);
    const [grades, homework, submissions] = await Promise.all([opt(t.grades), opt(t.homework), opt(t.submissions)]);
    this.snap = new ImportedMisterData({ students, groups, invoices, attendance, grades, homework, submissions } satisfies RawDataset);
  }
  private get d(): ImportedMisterData { if (!this.snap) throw new Error('call load() first'); return this.snap; }
  students(): Student[] { return this.d.students(); }
  groups(): Group[] { return this.d.groups(); }
  invoices(): Invoice[] { return this.d.invoices(); }
  attendance(): Attendance[] { return this.d.attendance(); }
  grades(): Grade[] { return this.d.grades(); }
  homework(): Homework[] { return this.d.homework(); }
  submissions(): Submission[] { return this.d.submissions(); }
}
