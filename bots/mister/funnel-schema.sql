-- Booking-funnel events for the Mister bots (owner improvement item 6).
--
-- NOT a numbered app migration: this DDL is applied separately at funnel
-- activation time via run_migration.py (statement-by-statement), taking
-- whatever the next sequential migration number is at that moment — the
-- same documented approach as learning-schema.sql (#333). It lives here,
-- next to the code that reads/writes it (bots/mister/funnel.ts), so the
-- bots branch never has to claim a number from the app migration sequence.
--
-- Privacy: rows are ABSTRACT counters only — teacher id, channel, day,
-- flow name, event kind, step kind, abandon reason. No message text, no
-- names, no phone numbers, no payload. This table can never become a
-- conversation transcript.
--
-- Access: RLS is enabled with NO policies for app users (anon /
-- authenticated get nothing). The only reader/writer is the bot's
-- dedicated funnel token (MISTER_FUNNEL_SUPABASE_TOKEN), scoped to this
-- table — separate from the read-only directory token.

create table if not exists public.bot_funnel_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  teacher_id text not null,
  channel text not null check (channel in ('telegram', 'whatsapp')),
  day date not null,
  flow text not null check (flow in ('add_student', 'add_group', 'add_session')),
  kind text not null check (kind in ('booking_started', 'booking_step', 'booking_completed', 'booking_abandoned')),
  step text,
  reason text check (reason in ('cancel', 'expired'))
);

create index if not exists bot_funnel_events_teacher_day_idx
  on public.bot_funnel_events (teacher_id, day);

alter table public.bot_funnel_events enable row level security;
