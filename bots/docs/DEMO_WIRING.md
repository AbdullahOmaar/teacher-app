# Demo wiring (done 2026-12-03, manager order)

The public configuration is wired in `.env.example`:

- `MISTER_SUPABASE_URL` + `MISTER_SUPABASE_ANON_KEY` point at the Mister
  **demo** Supabase project (ref `qkwdyqocazwhojpyifbv`). The key is the
  project's public publishable key (it ships in the public demo bundle;
  RLS is the gate). Demo data is test-only — owner-confirmed, so
  `MISTER_DATA_CONFIRMED_TEST_ONLY=yes`.
- `MISTER_ALLOWED_HOSTS` contains only the demo host, so the adapter
  cannot be pointed at production by mistake.
- Secrets stay placeholders: `MISTER_SUPABASE_TOKEN` (read-only demo
  teacher token) and the Telegram tokens arrive through the vault only.

## Schema mapping — verified against the live demo schema

`mister/schema.demo.json` maps the bot's fields to the demo project's real
tables/columns (checked 2026-12-03): `students(id,name,phone)`,
`groups(id,name,capacity,start_time)`,
`invoice_balances(student_id,period_month,total,paid)` for invoices,
`attendance(student_id,status)`.

## Known gaps before a live read can succeed (adapter fails loudly until fixed)

The adapter fetches one flat table per entity, but the real schema splits
four fields across relations:

1. `students.group_id` — lives in `enrollments(student_id, group_id)`.
2. `groups.day` — the real column is `days`, an array of weekdays; the bot
   model expects one scalar weekday per group.
3. `invoices.due` — no due-date column exists (`invoice_balances` has
   `period_month`, `total`, `paid`, `status` only).
4. `attendance.date` — lives in `sessions.session_date` via
   `attendance.session_id`.

Fix path (small, follow-up work — not part of the original hand-over):
teach the adapter to join `enrollments` + `sessions`, expand `groups.days`
into one row per weekday, and treat `period_month` as the invoice due
month. Until then the bot runs on its built-in demo/CSV data, and any
Supabase load attempt fails loudly at validation instead of answering
from wrong data.
