import { readFileSync } from 'node:fs';
import { normalizePhone, DemoTeacherDirectory, type Teacher, type TeacherDirectory } from '../whatsapp/identity.ts';
import { DemoPersonDirectory, type PersonDirectory, type PersonProfile } from './roles.ts';

/**
 * External directory sources for the Mister bots' phone identity.
 *
 * Until now the identity directories were the fixed fake demo ones, so a
 * real (demo-environment) teacher whose number is registered in the app was
 * told «الرقم ده مش مسجل عندنا». This module layers real sources OVER the
 * demo directory — first hit wins, the demo directory stays as the final
 * fallback, so demo behavior is unchanged when nothing is configured:
 *
 * 1. Link file — a small JSON file that lives ONLY on the service host
 *    (never in the repo): entries generated from the app's own records
 *    (e.g. the demo-environment teacher row) mapping a registered phone
 *    number to a bot-dataset profile. Selected by env MISTER_LINK_FILE.
 * 2. Supabase — reads the app's tables over PostgREST, following the
 *    SupabaseMisterData adapter pattern (config object, host allow-list,
 *    read-only token from env, load() into a snapshot). Teachers resolve
 *    from `teachers.phone`; the person layer additionally reads `students`
 *    (`phone` for the student role, `guardian_phone` for the guardian
 *    role's children) so every role resolves from the app's own records.
 *    Selected by env MISTER_DIRECTORY_SUPABASE_URL (+ _ANON_KEY / _TOKEN /
 *    _ALLOWED_HOSTS). Code-ready; enabling it waits on the read-token gate
 *    in docs/MISTER_DEMO_CONNECTION.md.
 * 3. Demo directory — the invented test persons/teachers.
 *
 * No phone number is ever hard-coded here: link entries come from the
 * host-side file, Supabase rows from the configured project.
 */

// ---------- link file ----------

export interface LinkEntry {
  name: string;
  /** Any Egyptian format; normalized via normalizePhone at load. */
  phone: string;
  /** The person's teacher id in the bot dataset (teacher role). */
  teacherId?: string;
  /** The person's student id in the bot dataset (student role). */
  studentId?: string;
  /** Student ids of the person's children (guardian role). */
  childrenIds?: string[];
}

interface ParsedLinkEntry extends LinkEntry {
  canonicalPhone: string;
}

/** Parse + normalize link entries. A bad entry fails loudly at load. */
export function parseLinkEntries(raw: unknown): ParsedLinkEntry[] {
  if (!Array.isArray(raw)) throw new Error('link file must be a JSON array of entries');
  return raw.map((e, i) => {
    const entry = e as LinkEntry;
    if (typeof entry?.name !== 'string' || typeof entry?.phone !== 'string') {
      throw new Error(`link entry ${i}: name and phone are required strings`);
    }
    const canonicalPhone = normalizePhone(entry.phone);
    if (!canonicalPhone) throw new Error(`link entry ${i}: phone does not normalize to an Egyptian mobile number`);
    return { ...entry, canonicalPhone };
  });
}

export function loadLinkEntries(path: string): ParsedLinkEntry[] {
  let text: string;
  try { text = readFileSync(path, 'utf8'); }
  catch (err) { throw new Error(`cannot read link file ${path}: ${(err as Error).message}`); }
  return parseLinkEntries(JSON.parse(text) as unknown);
}

export class LinkFilePersonDirectory implements PersonDirectory {
  private entries: ParsedLinkEntry[];
  constructor(entries: ParsedLinkEntry[]) { this.entries = entries; }
  static fromFile(path: string): LinkFilePersonDirectory { return new LinkFilePersonDirectory(loadLinkEntries(path)); }
  findByPhone(canonicalPhone: string): PersonProfile | undefined {
    const e = this.entries.find((x) => x.canonicalPhone === canonicalPhone);
    if (!e) return undefined;
    return {
      id: `link:${e.teacherId ?? e.studentId ?? e.canonicalPhone}`,
      name: e.name,
      phone: e.canonicalPhone,
      teacherId: e.teacherId,
      studentId: e.studentId,
      childrenIds: [...(e.childrenIds ?? [])],
    };
  }
}

export class LinkFileTeacherDirectory implements TeacherDirectory {
  private entries: ParsedLinkEntry[];
  constructor(entries: ParsedLinkEntry[]) { this.entries = entries; }
  static fromFile(path: string): LinkFileTeacherDirectory { return new LinkFileTeacherDirectory(loadLinkEntries(path)); }
  findByPhone(canonicalPhone: string): Teacher | undefined {
    const e = this.entries.find((x) => x.canonicalPhone === canonicalPhone && x.teacherId);
    if (!e) return undefined;
    return { id: e.teacherId!, name: e.name, phone: e.canonicalPhone };
  }
}

// ---------- Supabase (adapter pattern of mister/supabase.ts) ----------

export interface SupabaseDirectoryConfig {
  url: string;
  anonKey: string;
  accessToken: string;
  /** Host allow-list — refuses any other host so the bot cannot be pointed at the wrong project. */
  allowedHosts: string[];
  /** Teachers table + columns in the app project. Defaults match the app schema. */
  table?: string;
  columns?: { id: string; name: string; phone: string };
  /** Students table + columns for the person layer. Defaults match the app schema (0001). */
  studentsTable?: string;
  studentsColumns?: { id: string; name: string; phone: string; guardianName: string; guardianPhone: string };
  fetchImpl?: typeof fetch;
  pageSize?: number;
}

/** Shared guards for every Supabase directory: allow-listed host + a read token must exist. */
function assertDirectoryConfig(cfg: SupabaseDirectoryConfig): void {
  const host = new URL(cfg.url).hostname;
  if (!cfg.allowedHosts.includes(host)) throw new Error(`host not allowed: ${host}`);
  if (!cfg.accessToken) throw new Error('missing access token');
}

/** Paged PostgREST read (GET only) of the given columns; returns raw rows. */
async function fetchDirectoryRows(cfg: SupabaseDirectoryConfig, table: string, columns: string[]): Promise<Record<string, unknown>[]> {
  const f = cfg.fetchImpl ?? fetch;
  const size = cfg.pageSize ?? 1000;
  const out: Record<string, unknown>[] = [];
  for (let from = 0; ; from += size) {
    const select = columns.join(',');
    const res = await f(`${cfg.url}/rest/v1/${encodeURIComponent(table)}?select=${encodeURIComponent(select)}`, {
      method: 'GET',
      headers: { apikey: cfg.anonKey, authorization: `Bearer ${cfg.accessToken}`, range: `${from}-${from + size - 1}`, 'range-unit': 'items' },
    });
    if (!res.ok) throw new Error(`${table}: HTTP ${res.status}`);
    const rows = (await res.json()) as Record<string, unknown>[];
    out.push(...rows);
    if (rows.length < size) break;
  }
  return out;
}

/**
 * Teacher directory backed by the app's teachers table (PostgREST, GET
 * only). load() snapshots the rows once; findByPhone reads the snapshot.
 * Rows whose phone does not normalize are skipped — they can never be
 * verified against anyway.
 */
export class SupabaseTeacherDirectory implements TeacherDirectory {
  private cfg: SupabaseDirectoryConfig;
  private teachers: Teacher[] = [];
  constructor(cfg: SupabaseDirectoryConfig) {
    assertDirectoryConfig(cfg);
    this.cfg = cfg;
  }

  async load(): Promise<void> {
    const table = this.cfg.table ?? 'teachers';
    const cols = this.cfg.columns ?? { id: 'id', name: 'display_name', phone: 'phone' };
    const rows = await fetchDirectoryRows(this.cfg, table, [cols.id, cols.name, cols.phone]);
    const out: Teacher[] = [];
    for (const r of rows) {
      const phone = typeof r[cols.phone] === 'string' ? normalizePhone(r[cols.phone] as string) : undefined;
      if (!phone || typeof r[cols.id] !== 'string') continue;
      out.push({ id: r[cols.id] as string, name: typeof r[cols.name] === 'string' ? (r[cols.name] as string) : '', phone });
    }
    this.teachers = out;
  }

  findByPhone(canonicalPhone: string): Teacher | undefined {
    return this.teachers.find((t) => t.phone === canonicalPhone);
  }
}

/**
 * Person directory backed by the app's own tables (PostgREST, GET only) —
 * the real source WhatsApp step 5 in docs/WHATSAPP.md asked for. load()
 * snapshots teachers + students once; findByPhone reads the snapshot.
 *
 * Sources (app schema, migration 0001):
 * - `teachers.phone` → the teacher role (teacherId = teachers.id).
 * - `students.phone` → the student role (studentId = students.id).
 * - `students.guardian_phone` → the guardian role: the profile at that
 *   number collects the ids of exactly the students whose guardian_phone
 *   matches it — nobody else's children (the ROLES.md isolation rule is
 *   fed from here and re-validated per tap by the bot).
 *
 * One canonical number across tables merges into ONE profile, so a
 * teacher who is also a guardian gets both roles and the role picker —
 * exactly the roles.ts model. Name preference: teacher display name,
 * then the student's own name, then the guardian name on a student row.
 * Rows whose phone does not normalize are skipped — they can never be
 * verified against anyway.
 */
export class SupabasePersonDirectory implements PersonDirectory {
  private cfg: SupabaseDirectoryConfig;
  private persons = new Map<string, PersonProfile>();
  constructor(cfg: SupabaseDirectoryConfig) {
    assertDirectoryConfig(cfg);
    this.cfg = cfg;
  }

  async load(): Promise<void> {
    const tCols = this.cfg.columns ?? { id: 'id', name: 'display_name', phone: 'phone' };
    const sCols = this.cfg.studentsColumns ?? { id: 'id', name: 'name', phone: 'phone', guardianName: 'guardian_name', guardianPhone: 'guardian_phone' };
    const [teacherRows, studentRows] = await Promise.all([
      fetchDirectoryRows(this.cfg, this.cfg.table ?? 'teachers', [tCols.id, tCols.name, tCols.phone]),
      fetchDirectoryRows(this.cfg, this.cfg.studentsTable ?? 'students', [sCols.id, sCols.name, sCols.phone, sCols.guardianName, sCols.guardianPhone]),
    ]);

    const byPhone = new Map<string, PersonProfile>();
    const ensure = (phone: string): PersonProfile => {
      let p = byPhone.get(phone);
      if (!p) { p = { id: `supabase:${phone}`, name: '', phone, childrenIds: [] }; byPhone.set(phone, p); }
      return p;
    };

    for (const r of teacherRows) {
      const phone = typeof r[tCols.phone] === 'string' ? normalizePhone(r[tCols.phone] as string) : undefined;
      if (!phone || typeof r[tCols.id] !== 'string') continue;
      const p = ensure(phone);
      p.teacherId = r[tCols.id] as string;
      if (typeof r[tCols.name] === 'string' && (r[tCols.name] as string)) p.name = r[tCols.name] as string;
    }

    for (const r of studentRows) {
      if (typeof r[sCols.id] !== 'string') continue;
      const studentId = r[sCols.id] as string;
      const ownPhone = typeof r[sCols.phone] === 'string' ? normalizePhone(r[sCols.phone] as string) : undefined;
      if (ownPhone) {
        const p = ensure(ownPhone);
        p.studentId = studentId;
        if (!p.name && typeof r[sCols.name] === 'string') p.name = r[sCols.name] as string;
      }
      const guardianPhone = typeof r[sCols.guardianPhone] === 'string' ? normalizePhone(r[sCols.guardianPhone] as string) : undefined;
      if (guardianPhone) {
        const p = ensure(guardianPhone);
        if (!p.childrenIds.includes(studentId)) p.childrenIds.push(studentId);
        if (!p.name && typeof r[sCols.guardianName] === 'string') p.name = r[sCols.guardianName] as string;
      }
    }

    this.persons = byPhone;
  }

  findByPhone(canonicalPhone: string): PersonProfile | undefined {
    return this.persons.get(canonicalPhone);
  }
}

/** Person view over a teacher directory: every teacher is a teacher-only profile (mirrors RoleIdentity's fallback synthesis). */
export class TeacherPersonDirectory implements PersonDirectory {
  private teachers: TeacherDirectory;
  constructor(teachers: TeacherDirectory) { this.teachers = teachers; }
  findByPhone(canonicalPhone: string): PersonProfile | undefined {
    const t = this.teachers.findByPhone(canonicalPhone);
    if (!t) return undefined;
    return { id: `teacher:${t.id}`, name: t.name, phone: t.phone, teacherId: t.id, childrenIds: [] };
  }
}

// ---------- layered composite ----------

/** First hit wins; later layers are fallbacks. */
export class LayeredPersonDirectory implements PersonDirectory {
  private layers: PersonDirectory[];
  constructor(layers: PersonDirectory[]) { this.layers = layers; }
  findByPhone(canonicalPhone: string): PersonProfile | undefined {
    for (const l of this.layers) { const p = l.findByPhone(canonicalPhone); if (p) return p; }
    return undefined;
  }
}

/** First hit wins; later layers are fallbacks. */
export class LayeredTeacherDirectory implements TeacherDirectory {
  private layers: TeacherDirectory[];
  constructor(layers: TeacherDirectory[]) { this.layers = layers; }
  findByPhone(canonicalPhone: string): Teacher | undefined {
    for (const l of this.layers) { const t = l.findByPhone(canonicalPhone); if (t) return t; }
    return undefined;
  }
}

// ---------- env wiring ----------

export interface LayeredDirectories {
  persons: LayeredPersonDirectory;
  teachers: LayeredTeacherDirectory;
}

/**
 * Build the layered directories from env. With nothing configured the
 * result is exactly the demo directories (pre-fix behavior).
 *
 * - MISTER_LINK_FILE: path of the host-side link JSON.
 * - MISTER_DIRECTORY_SUPABASE_URL + MISTER_DIRECTORY_SUPABASE_ANON_KEY +
 *   MISTER_DIRECTORY_SUPABASE_TOKEN + MISTER_DIRECTORY_ALLOWED_HOSTS
 *   (comma-separated): enables the Supabase layer (loaded here) — teachers
 *   for the teacher directory, and teachers+students for the person
 *   directory (all roles). `fetchImpl` is injectable for tests.
 */
export async function buildLayeredDirectories(env: Record<string, string | undefined>, fetchImpl?: typeof fetch): Promise<LayeredDirectories> {
  const personLayers: PersonDirectory[] = [];
  const teacherLayers: TeacherDirectory[] = [];

  if (env.MISTER_LINK_FILE) {
    const entries = loadLinkEntries(env.MISTER_LINK_FILE);
    personLayers.push(new LinkFilePersonDirectory(entries));
    teacherLayers.push(new LinkFileTeacherDirectory(entries));
  }

  if (env.MISTER_DIRECTORY_SUPABASE_URL) {
    const anonKey = env.MISTER_DIRECTORY_SUPABASE_ANON_KEY;
    const accessToken = env.MISTER_DIRECTORY_SUPABASE_TOKEN;
    if (!anonKey || !accessToken) throw new Error('MISTER_DIRECTORY_SUPABASE_URL requires MISTER_DIRECTORY_SUPABASE_ANON_KEY and MISTER_DIRECTORY_SUPABASE_TOKEN');
    const allowedHosts = (env.MISTER_DIRECTORY_ALLOWED_HOSTS ?? '').split(',').map((h) => h.trim()).filter(Boolean);
    const cfg: SupabaseDirectoryConfig = { url: env.MISTER_DIRECTORY_SUPABASE_URL, anonKey, accessToken, allowedHosts, fetchImpl };
    const dir = new SupabaseTeacherDirectory(cfg);
    const personDir = new SupabasePersonDirectory(cfg);
    await dir.load();
    await personDir.load();
    personLayers.push(personDir);
    personLayers.push(new TeacherPersonDirectory(dir));
    teacherLayers.push(dir);
  }

  personLayers.push(new DemoPersonDirectory());
  teacherLayers.push(new DemoTeacherDirectory());
  return { persons: new LayeredPersonDirectory(personLayers), teachers: new LayeredTeacherDirectory(teacherLayers) };
}
