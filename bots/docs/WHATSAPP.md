# WhatsApp channel — phone identity + interactive Mister bot

> The Telegram channel now has FULL parity with this one (same identity
> gate, same guide, same write flows) — see TELEGRAM.md and
> INTERACTIVE.md. This document covers the WhatsApp side only.
>
> The bot now serves **every role** (teacher, student, guardian) through
> the multi-role person directory (`mister/roles.ts`, injected as
> `persons` in `whatsapp/run.ts`); the teacher directory below remains the
> fallback for teacher-only resolution. See **docs/ROLES.md** for the role
> map, per-role capabilities and the guardian isolation rule.

## What is built (demo data only)

- **Adapter** (`whatsapp/adapter.ts`): Meta WhatsApp Cloud API shapes —
  webhook parsing (text / button reply / list reply / template button
  payloads; statuses ignored) and sending (text, interactive button ≤ 3,
  interactive list for longer pickers). Transport is injectable; the access
  token comes from env, is never logged, and is redacted from errors.
- **Phone identity** (`whatsapp/identity.ts`): the teacher's number is the
  identity. Egyptian formats normalize to canonical digits (`0100…`,
  `+20…`, `0020…`, Arabic-Indic digits all accepted). The directory
  interface (`TeacherDirectory`) has one fake demo teacher
  (`01001234567` — invented). 
- **Bot** (`whatsapp/bot.ts`): per-sender session. On first contact the
  sender's own number is matched silently; if it does not match, the
  teacher is asked to dictate the registered number. **Until a match the
  session receives nothing** — no data, no capability list, no writes, and a
  wrong number changes nothing (proven by tests). Three failed attempts
  lock verification for the session. After a match, the interactive guide
  (`mister/guide.ts`) runs with write flows enabled: add student / add
  group, each behind an explicit confirmation tap.
- **Writes** (`mister/writes.ts`): a separate write interface over an
  in-memory copy of the demo dataset. The read adapter stays write-free by
  construction; the shared demo dataset is never mutated (test-proven).
- **Runner** (`whatsapp/run.ts`): webhook server with the Meta verification
  handshake; refuses to start without `WHATSAPP_PHONE_NUMBER_ID`,
  `WHATSAPP_TOKEN`, `WHATSAPP_VERIFY_TOKEN`.
- **Durable per-teacher learning** (`mister/learning-store.ts`, optional):
  the guide's learned corrections (text-signature → intent, from resolved
  clarifications) and intent pick counts persist per verified teacher —
  loaded at session start, written back on every confirmed signal, and
  strictly isolated per teacher. Backed by the `bot_teacher_learning`
  Supabase table (DDL: `mister/learning-schema.sql`, applied separately
  when enabling) via `MISTER_LEARNING_SUPABASE_URL` + `_ANON_KEY` +
  `_TOKEN` (write-capable, this table only) + `_ALLOWED_HOSTS`. Unset =
  no store = the original session-scoped learning. Full state and
  bounds: docs/TELEGRAM.md, "Durable per-teacher learning".

## What is NOT done — owner steps before anything goes live

1. **Platform number**: a dedicated WhatsApp Business number for Mister
   (never a personal number) + SIM/registration. Owner-reserved purchase.
2. **Meta setup**: WhatsApp Business account + Meta app, number
   registration, display name approval.
3. **Tokens in the vault only**: WhatsApp access token (permanent,
   system-user), phone-number id, webhook verify token — registered
   through the secure vault flow, never in chat or git. `.env.example`
   carries names/placeholders only.
4. **Webhook hosting**: a public HTTPS endpoint for `whatsapp/run.ts`
   (or the same logic inside the bot-gateway Edge Function) + Meta webhook
   subscription.
5. **Real data wiring**: replace `DemoTeacherDirectory` with the app's
   teacher table (phone column) and the dataset with scoped per-teacher
   access (a teacher only ever sees/writes his own students and groups);
   write flows must land as audited app-level operations, and attendance
   writes stay out of chat entirely (they trigger invoice settlement).
6. **Template messages** for any proactive/outbound message (Meta
   approval) — this build is reactive only (24h service window replies).

## Safety invariants (test-enforced)

- Unverified number ⇒ no student names, balances, or group data in any reply.
- Unverified number ⇒ write flows unreachable; dataset unchanged.
- No write happens without a confirmation tap (button or an explicit
  «أيوه»); cancelling at any step writes nothing.
- Enumerated values are taps, never typed (see INTERACTIVE.md).
