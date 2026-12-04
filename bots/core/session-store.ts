import { existsSync, readFileSync, writeFileSync } from 'node:fs';

/**
 * Session store with snapshot/restore — the resume-after-interruption
 * layer for both channel bots.
 *
 * Channel sessions are plain JSON data by design (identity binding, role
 * state, and the guide's flow state — strings/numbers/arrays only), so a
 * whole store serializes to one JSON string. A server keeps its sessions
 * in a SessionStore, snapshots periodically (or on shutdown), and after
 * a restart restores them: a teacher who was mid-flow (say, at the
 * add-student confirmation) continues exactly where he stopped instead
 * of silently losing the flow.
 *
 * Restore is strict: a malformed snapshot throws — a corrupt session
 * file must surface loudly at boot, never half-load.
 */
export class SessionStore<S> {
  private map = new Map<string, S>();

  get(key: string): S | undefined {
    return this.map.get(key);
  }

  set(key: string, session: S): void {
    this.map.set(key, session);
  }

  has(key: string): boolean {
    return this.map.has(key);
  }

  delete(key: string): boolean {
    return this.map.delete(key);
  }

  get size(): number {
    return this.map.size;
  }

  keys(): string[] {
    return [...this.map.keys()];
  }

  /** Serialize every session to one JSON string. */
  snapshot(): string {
    return JSON.stringify(Object.fromEntries(this.map));
  }

  /** Replace the store's content from a snapshot. Returns the count restored. */
  restore(json: string): number {
    let parsed: unknown;
    try {
      parsed = JSON.parse(json);
    } catch (e) {
      throw new Error(`session snapshot is not valid JSON: ${(e as Error).message}`);
    }
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
      throw new Error('session snapshot must be a JSON object keyed by session id');
    }
    this.map = new Map(Object.entries(parsed as Record<string, S>));
    return this.map.size;
  }

  /** Persist the snapshot to a file (plain write; demo-scale durability). */
  saveToFile(path: string): void {
    writeFileSync(path, this.snapshot(), 'utf8');
  }

  /** Load a snapshot file when one exists. Returns false when there is none yet. */
  loadFromFile(path: string): boolean {
    if (!existsSync(path)) return false;
    this.restore(readFileSync(path, 'utf8'));
    return true;
  }
}
