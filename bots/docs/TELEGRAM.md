# Telegram setup

## Two modes

**Parity mode (current, recommended)** — `MISTER_TELEGRAM_IDENTITY=1`:
the Mister bot has FULL parity with WhatsApp. Any chat may start it, but
an unverified chat gets nothing: the bot asks the user to share their
contact card (reply-keyboard `request_contact` button), accepts it only
when `contact.user_id` equals the sender's Telegram id, and matches the
number against the person directory (teacher directory as fallback).
After verification, the person lands on their role's menu — teacher,
student or guardian (multi-role persons pick by tap; see docs/ROLES.md) —
and for the teacher role reads AND writes (add student / add group,
behind a confirmation tap) unlock — see INTERACTIVE.md. A number typed
as text never verifies on Telegram.
Demo data in this form; the chat allow-list
(`MISTER_ALLOWED_CHAT_IDS`) becomes optional defense-in-depth.

**Directory sources** (`mister/directory-source.ts`): the identity
directories are layered, first hit wins, demo directory last. A number
registered in the app can resolve instead of the demo entries:
`MISTER_LINK_FILE` points at a host-side link JSON (generated from the
app's records; lives only on the service host, never in the repo), and
`MISTER_DIRECTORY_SUPABASE_URL` + `MISTER_DIRECTORY_SUPABASE_ANON_KEY` +
`MISTER_DIRECTORY_SUPABASE_TOKEN` + `MISTER_DIRECTORY_ALLOWED_HOSTS`
enable the app teachers-table layer (read-only; enabling waits on the
read-token gate in MISTER_DEMO_CONNECTION.md).

**Lockout recovery**: three failed verification attempts lock the
session, and the lock message points at /start — /start is routed to the
bot (adapter `onStart` → `handleStart`), which clears attempts/lock for
an unverified session and begins a fresh round; a verified session keeps
its binding and lands on its role home.

**Legacy mode** (no env flag): allow-list read-only build — Mister answers
only chat ids on the allow-list (refuses to start without one) and never
writes. Kept for the pre-identity deployment shape and its tests.

## Run

1. Create each bot with @BotFather (free, on the company Telegram
   account). Token goes into env only, never into chat, git or logs.
2. Run (long polling, no public URL needed):

```
TELEGRAM_STORE_TOKEN=<redacted>
TELEGRAM_MISTER_TOKEN=<redacted>
MISTER_TELEGRAM_IDENTITY=1        # parity mode for the Mister bot
MISTER_ALLOWED_CHAT_IDS=<optional in parity mode, required in legacy mode>
```

   Both tokens in one process also works. Legacy-mode Mister data: demo by
   default, or MISTER_CSV_DIR / MISTER_JSON.
4. Optional — durable per-teacher learning (parity mode): set
   `MISTER_LEARNING_SUPABASE_URL`, `MISTER_LEARNING_SUPABASE_ANON_KEY`,
   `MISTER_LEARNING_SUPABASE_TOKEN` and `MISTER_LEARNING_ALLOWED_HOSTS`.
   See "Durable per-teacher learning" below.
3. Rules built in: private chats only; text, inline-keyboard taps and
   contact shares handled; input capped at 500 chars; replies chunked
   under Telegram's limit; every callback tap is answered; errors never
   include the token; poll loop retries with backoff.

## Durable per-teacher learning

What the guide learns from a teacher (PR #321) — text-signature →
intent corrections from resolved clarifications, and intent pick
counts — used to live only inside the session and died with it. With a
learning store configured (`mister/learning-store.ts`), the signals
are **durable per verified teacher**: hydrated into the session at its
start, written back on every confirmed signal (the same #321
confirmation points — a resolved clarification tap or a capability
tap; persistence widens nothing about what counts as learning), and
keyed by the exact verified teacher id, so one teacher's corrections
are never read into another's session. Sessions without a verified
teacher id neither read nor write learning.

- **Store**: Supabase table `bot_teacher_learning` (one row per
  teacher: `learned` + `picks` JSONB). DDL in
  `mister/learning-schema.sql` — applied once, separately, through the
  repo migration path when enabling; never auto-applied by the bots.
- **Config**: `MISTER_LEARNING_SUPABASE_URL` + `_ANON_KEY` + `_TOKEN`
  + `MISTER_LEARNING_ALLOWED_HOSTS` (host allow-list, same pattern as
  the directories). The token needs INSERT/UPDATE on this one table —
  it is NOT the directories' read-only token; keep it dedicated.
- **Bounds**: the payload is the teacher's own phrasing signatures
  (stemmed tokens, never raw message text) and intent counts — no
  student data, no message bodies. RLS is on with no end-user
  policies; only the bot's token reaches the table.
- **Failure behavior**: a failed write is logged (never thrown into
  the reply path); the in-memory snapshot keeps serving the session
  and the next confirmed signal retries the write.
- **Off by default**: with the env unset there is no store and the
  behavior is exactly #321's session-scoped learning.

## Not done — before live use

1. **BotFather creation on the company account** + final bot username —
   owner/Zain step; the token then enters through the vault only.
2. **Not verified against the real Telegram API yet** (no token). Tests
   use a mocked Bot API, including the contact-share update shape.
3. **Real teacher directory** behind the `TeacherDirectory` interface
   (demo directory has one invented teacher) and per-teacher data scoping
   — see INTERACTIVE.md "What is NOT done".
4. **Webhook vs long polling**: polling is fine for the demo; a hosted
   deployment may switch to `setWebhook` with a `secret_token`.
