# Interactive bots — buttons and guided flows

Both Mister channels are fully interactive AND at full parity: the same
capabilities, the same guided flows, the same phone-identity gate, the same
write flows. The bot returns text plus button rows (`core/interactive.ts`);
each channel renders them natively:

- **Telegram**: inline keyboards (`telegram/adapter.ts` handles
  `callback_query`, sends `reply_markup`, acknowledges every tap) — plus a
  reply keyboard for the one thing inline keyboards cannot do: asking the
  user to share their contact card for identity.
- **WhatsApp**: interactive button messages (≤ 3 buttons) or list messages
  for longer pickers (`whatsapp/adapter.ts`).

## The neutral flow engine (`core/engine.ts`)

Every choice step is DECLARED once (prompt + enumerated options, or a
free-text step) and the engine classifies it from the official platform
limits — no per-channel rendering anywhere in the flows:

| Step shape | Presentation | WhatsApp rendering | Telegram rendering |
|---|---|---|---|
| ≤ 3 options | `buttons` | reply-button message (max 3) | inline keyboard |
| 4–10 options | `list` | list message (max 10 rows) | inline keyboard |
| > 10 options | `paged` | list pages ≤ 10 rows incl. navigation | inline keyboard pages |
| no options | `none` | plain text (free text in) | plain text |

The engine guarantees the flat button count of any page fits the WhatsApp
limits (footer/cancel and prev/next navigation included), and the WhatsApp
adapter hard-enforces the same limits again at send time. Designing to the
lowest common denominator (3 / 10) is what lets one flow run unchanged on
both channels.

## Roles — teacher, student, guardian (owner, 2026-12-03)

The bot serves **every role** behind the same phone-identity gate: a
number resolves to a person and their roles (`mister/roles.ts`); a
multi-role person picks a role by tap before anything role-scoped shows.
The teacher runs the guide below; students and guardians run the read-only
audience guide (`mister/audience.ts`), scoped to their own record / their
own children only — guardian isolation is re-validated before every read
and test-enforced. Full role map and capability lists: **docs/ROLES.md**.

## The rule (owner, 2026-12-03)

Free text is ONLY for names (and a phone number being dictated on WhatsApp,
where it is a fallback next to the platform-verified sender number). Every
enumerated value — group, day, time slot, capacity, yes/no confirmation —
is a button tap. Typing at a picker step does not advance the flow; the
choices are re-sent. This mirrors the in-app assistant items 20/21/22.

## Mister guide (`mister/guide.ts`)

One state machine shared by both channels:

- **Menu**: every read capability is a button — late payers, absent today,
  today's schedule, full schedule, student counts, free seats, ask-about-a
  student. Fallback ("مش فاهم") returns the menu buttons, never a text wall.
- **Group-scoped answers** (counts, schedule): tap the capability → tap the
  group (or "الكل"). The group name is never typed. With more groups than
  one page holds, the picker is paged (`cnt:pg:<n>` / `sch:pg:<n>`).
- **Ask about a student**: tap → type the name (free text, the one allowed
  case) → attendance summary.
- **Write flows** exist only in writes-enabled sessions — which BOTH
  channels open after phone-identity verification (WhatsApp: sender or
  dictated number; Telegram: a verified own-contact share — see
  TELEGRAM.md / WHATSAPP.md). An unverified session never reaches the
  guide at all.
  - Add student: tap group → type name → type phone (optional, "تخطي"
    button) → summary → tap تأكيد. Nothing is written before the
    confirmation tap; "لا" or cancel at any step writes nothing.
  - Add group: type name → tap billing system (شهري ثابت / بالحصة) → tap
    price → tap day → tap time slot → tap capacity → summary → tap تأكيد.
  - Add extra session: tap group → tap date → tap time slot → تأكيد.
- **Back + expiry (round 2)**: every step after the first carries a
  «⬅️ رجوع» button (or the typed word «رجوع») that re-renders the
  previous step from the data already collected; first steps carry cancel
  only. A flow left idle past its TTL (15 min, sliding on activity) is
  dropped with a clear «انتهت الجلسة» notice — a stale half-flow can
  never be confirmed later by accident.
- **Reports** (`cap:reports`, computations in `mister/reports.ts`, shared
  with the text brain): compare two groups side by side (tap A → tap B),
  collection over a tapped date range (النهارده / الأسبوع ده / الشهر ده /
  الشهر اللي فات / الكل), homework over a weekly range (الأسبوع ده /
  الأسبوع الجاي / الكل). The same reports answer typed questions too
  («قارن بين…»، «حصلت كام الأسبوع ده؟»).
- **Session resume**: channel sessions live in `core/session-store.ts`
  and snapshot to one JSON string; both channel bots expose
  `exportSessions()` / `importSessions()`, so a restart restores identity
  bindings and mid-flow state verbatim (flow state is plain JSON data).
- **Proactive notifications** (`mister/notify.ts`): scheduled digests
  built ready to run — repeated absence + late dues + end-of-day close
  for the teacher, own-child absence alerts for guardians (isolation by
  construction). Telegram sends free-form; WhatsApp sends free-form only
  inside the 24h service window and as a pre-approved template outside
  it. A dedupe send log (recipient|kind|date[|child]) makes runs
  idempotent and itself snapshots/restores.

Callback payloads are short and namespaced: `menu`, `cap:<capability>`,
`cnt:<groupId|all>`, `sch:<groupId|all>`, `cnt:pg:<n>`, `sch:pg:<n>`,
`pick:group:<id>`, `pick:group:pg:<n>`, `pick:day:<0-6>`,
`pick:billing:<monthly|per_session>`, `pick:price:<n>`,
`pick:time:<slot-index>`, `pick:cap:<n>`, `pick:skip_phone`,
`rep:start_compare|start_collection|start_homework`, `rep:cmpa:<id>`,
`rep:cmpb:<id>`, `rep:col:<range>`, `rep:hw:<range>`, `cfm:yes`,
`cfm:no`, `nav:cancel`, `nav:back`. The same payloads are used on Telegram
(`callback_data`, ≤ 64 bytes) and WhatsApp (button/list reply ids), so the
guide never knows which channel it is talking to.

## Implementation vs the deep research (2026-12-03)

Research file: `research_notes/whatsapp-telegram-interactive-bots-resea-20261203-1634/report.md`.
How each finding is implemented here:

| Research rule | Where it lives |
|---|---|
| WhatsApp reply buttons ≤ 3, titles ≤ 20; lists ≤ 10 rows, titles ≤ 24 | `core/engine.ts` classification + `whatsapp/adapter.ts` hard enforcement |
| Choice sizing: ≤ 3 → buttons, 4–10 → list, many fields → form, free text only when open-ended | `core/engine.ts` step kinds; flows are step sequences (the Flow-form equivalent on both channels) |
| Telegram inline keyboards: no documented cap, `callback_data` 1–64 bytes, always answer the callback query | short namespaced payloads; `telegram/adapter.ts` answers every tap |
| Telegram `request_contact`: reply keyboard only, private chats only; MUST check `contact.user_id == from.id`; a typed number is not proof | `telegram/bot.ts` identity gate (mismatch/missing user_id = failed attempt; dictation never binds) |
| WhatsApp identity: sender number is platform-verified; dictated number only as fallback | `whatsapp/bot.ts` + `whatsapp/identity.ts` (silent sender match, then dictation, 3 attempts → lock) |
| "مش فاهم" fallback: apology + restate + capability buttons + human exit after repeated failure | guide fallback returns the capability menu; lock message directs to Mister administration |
| Confirmation before any consequential write; cancel/undo always available | every write flow ends in a summary + تأكيد tap; cancel at every step writes nothing (test-proven on both channels) |
| One flow engine, per-channel adapters, separate identity layer, persons/identities split | `core/engine.ts` + `mister/guide.ts` (engine), `telegram/` + `whatsapp/` (adapters), `whatsapp/identity.ts` (identity, shared) |
| Store both phone and BSUID on WhatsApp (2026 usernames change) | NOT yet — webhook parser keeps `from` only; see "not done" below |

## What is NOT done — owner steps before anything goes live

Channel-independent gaps (in addition to the per-channel lists in
TELEGRAM.md / WHATSAPP.md):

1. **Real teacher directory**: replace `DemoTeacherDirectory` with the
   app's teacher table (phone column) behind the same `TeacherDirectory`
   interface, and scope data per teacher (a teacher only ever sees/writes
   his own students and groups).
2. **Cross-channel account linking** (research §3.4): a short-lived code
   sent on the already-verified channel and entered on the other, binding
   telegram user id ↔ phone ↔ wa_id/bsuid into one person record. Today
   each channel verifies independently against the same directory.
3. **BSUID handling** on WhatsApp: store phone + BSUID together and handle
   `user_changed_number` system messages (2026 usernames rollout).
4. **Proactive messages**: reminders/alerts need approved WhatsApp
   templates and an outbox that respects the 24h window, pricing tiers and
   Telegram flood limits. This build is reactive only.
5. **Live verification**: adapters are test-driven against mocks, not yet
   run against the real Telegram/WhatsApp APIs (needs the owner-side
   tokens and number from the vault).

## Booking-funnel measurement (`mister/funnel.ts`, owner improvement item 6)

The guide's three write flows (add student / add group / add extra
session) are measured as a conversion funnel, per verified teacher, per
channel, per day:

- **booking_started** — a start entry point ran (`flow:add_student` /
  `flow:add_group` / `flow:add_session` tap or a typed trigger phrase).
- **booking_step** — the open flow advanced to a different step.
- **booking_completed** — the confirmation was accepted AND the write
  succeeded (the guide's `flow_done` replies; a failed write records
  neither completion nor abandonment — the system failed, not the user).
- **booking_abandoned** — explicit cancel (`nav:cancel`, «لا», `cfm:no`,
  menu exit) with reason `cancel`, or idle-TTL expiry with `expired`.

Events are ABSTRACT KEYS ONLY (teacher id, channel, day, flow, kind,
step kind, reason) — no message text, names or phone numbers are ever
recorded, so the store can never become a transcript. Storage follows
the project store pattern: `InMemoryFunnelStore` (default) or
`SupabaseFunnelStore` behind `MISTER_FUNNEL_SUPABASE_URL` +
`_ANON_KEY` / `_TOKEN` / `ALLOWED_HOSTS` (table DDL in
`mister/funnel-schema.sql`, applied at activation like the learning
store — not a numbered app migration). With nothing configured the
measurement still works inside the process; it simply does not persist.
The teacher sees his own today-funnel in the guide's reports menu
(📈 تحويل الحجوزات); cross-day/channel aggregation for the platform is
`summarizeFunnel` over the store.

## Tests

`tests/engine.test.ts` (classification, paging, limit enforcement),
`tests/guide.test.ts` (flows, picker discipline, cancel-writes-nothing,
read-only refusal), `tests/parity.test.ts` (Telegram identity gate —
own/forwarded/missing-user_id cards, typed number, lockout — end-to-end
writes on Telegram, adapter contact routing, guide paging),
`tests/whatsapp.test.ts` (identity + end-to-end writes),
`tests/telegram.test.ts` (legacy read-only mode, inline keyboards, denied
chats). 129 tests total, all green; the original 107 are untouched in
behavior.
