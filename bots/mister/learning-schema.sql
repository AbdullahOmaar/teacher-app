-- bot_teacher_learning — durable per-teacher learning for the Mister bots
-- (text-signature → intent corrections + intent pick counts, PR #321's
-- signals, persisted by bots/mister/learning-store.ts).
--
-- WHERE THIS LIVES: a table in the app Supabase project, next to the
-- teachers table the bot directories read. It is NOT applied by the bots
-- code and NOT part of this change's runtime: when the feature is enabled
-- (MISTER_LEARNING_SUPABASE_*), this DDL is applied ONCE, separately,
-- through the repo's migration path (statement-by-statement via
-- run_migration.py, as the next sequential app migration) — the bots only
-- ever read/write rows over PostgREST with their dedicated token.
--
-- BOUNDS:
-- - One row per teacher, keyed by the teacher id the directories resolve
--   (same id space as teachers.id in the bot dataset).
-- - Payload is the teacher's OWN learned phrasing signatures (stemmed
--   token strings, never raw message text) and intent pick counts.
--   No student data, no message bodies, no financial data.
-- - Isolation is structural: every read/write is by exact teacher_id,
--   and the guide only ever hydrates a session with its own verified
--   teacher's row.
--
-- ACCESS: RLS is enabled with NO end-user policies — the app roles
-- (anon/authenticated) get nothing. The bots reach the table only with
-- their dedicated write-capable token (MISTER_LEARNING_SUPABASE_TOKEN),
-- which must be scoped to this table. Teachers never touch this table
-- through the app.

create table if not exists public.bot_teacher_learning (
  teacher_id text primary key,
  learned jsonb not null default '{}'::jsonb,
  picks jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.bot_teacher_learning enable row level security;
