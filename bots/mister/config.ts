import { SupabaseMisterData, type SupabaseConfig, type TableMap } from './supabase.ts';

/**
 * Builds the read-only Supabase adapter from env. Nothing is fetched here.
 * Required env:
 *   MISTER_SUPABASE_URL            https://<project>.supabase.co  (the environment Boss designates)
 *   MISTER_SUPABASE_ANON_KEY       public anon key
 *   MISTER_SUPABASE_TOKEN          access token of a READ-ONLY demo teacher (from the vault, never chat)
 *   MISTER_ALLOWED_HOSTS           comma list; must contain the URL host (demo only guard)
 *   MISTER_SCHEMA_JSON             path to JSON mapping our fields to their tables/columns (see docs/MISTER_DEMO_CONNECTION.md)
 *   MISTER_DATA_CONFIRMED_TEST_ONLY=yes   set ONLY after Boss/Sanad confirm the data is test-only
 */
export function supabaseFromEnv(env: Record<string, string | undefined>, readSchema: (p: string) => unknown, fetchImpl?: typeof fetch): SupabaseMisterData {
  if (env.MISTER_DATA_CONFIRMED_TEST_ONLY !== 'yes') throw new Error('refusing to connect: test-only data not confirmed (MISTER_DATA_CONFIRMED_TEST_ONLY=yes)');
  for (const k of ['MISTER_SUPABASE_URL', 'MISTER_SUPABASE_ANON_KEY', 'MISTER_SUPABASE_TOKEN', 'MISTER_ALLOWED_HOSTS', 'MISTER_SCHEMA_JSON'])
    if (!env[k]) throw new Error(`missing env ${k}`);
  const schema = readSchema(env.MISTER_SCHEMA_JSON!) as Record<string, TableMap>;
  for (const t of ['students', 'groups', 'invoices', 'attendance'])
    if (!schema?.[t]?.table || !schema[t].columns) throw new Error(`schema missing table map: ${t}`);
  const cfg: SupabaseConfig = {
    url: env.MISTER_SUPABASE_URL!.replace(/\/+$/, ''), anonKey: env.MISTER_SUPABASE_ANON_KEY!, accessToken: env.MISTER_SUPABASE_TOKEN!,
    allowedHosts: env.MISTER_ALLOWED_HOSTS!.split(',').map((h) => h.trim()).filter(Boolean),
    tables: { students: schema.students, groups: schema.groups, invoices: schema.invoices, attendance: schema.attendance },
    fetchImpl,
  };
  return new SupabaseMisterData(cfg);
}
