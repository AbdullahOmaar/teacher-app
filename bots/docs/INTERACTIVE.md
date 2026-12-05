# Interactive bots — buttons and guided flows

Both Mister channels are now fully interactive. The bot returns text plus
button rows (`core/interactive.ts`); each channel renders them natively:

- **Telegram**: inline keyboards (`telegram/adapter.ts` handles
  `callback_query`, sends `reply_markup`, acknowledges every tap).
- **WhatsApp**: interactive button messages (≤ 3 buttons) or list messages
  for longer pickers (`whatsapp/adapter.ts`).

## The rule (owner, 2026-12-03)

Free text is ONLY for names (and a phone number being dictated). Every
enumerated value — group, day, time slot, capacity, yes/no confirmation — is
a button tap. Typing at a picker step does not advance the flow; the choices
are re-sent. This mirrors the in-app assistant items 20/21/22.

## Mister guide (`mister/guide.ts`)

One state machine shared by both channels:

- **Menu**: every read capability is a button — late payers, absent today,
  today's schedule, full schedule, student counts, free seats, ask-about-a
  student. Fallback ("مش فاهم") returns the menu buttons, never a text wall.
- **Group-scoped answers** (counts, schedule): tap the capability → tap the
  group (or "الكل"). The group name is never typed.
- **Ask about a student**: tap → type the name (free text, the one allowed
  case) → attendance summary.
- **Write flows** exist only in writes-enabled sessions (WhatsApp after
  phone verification — see WHATSAPP.md). Telegram is read-only: its menu has
  no write buttons and an add tap is refused with an explanation.
  - Add student: type name → tap group → type phone (optional, "تخطي"
    button) → summary → tap تأكيد. Nothing is written before the
    confirmation tap; "لا" or cancel at any step writes nothing.
  - Add group: type name → tap day → tap time slot → tap capacity →
    summary → tap تأكيد.

Callback payloads are short and namespaced: `menu`, `cap:<capability>`,
`cnt:<groupId|all>`, `sch:<groupId|all>`, `pick:group:<id>`, `pick:day:<0-6>`,
`pick:time:<slot-index>`, `pick:cap:<n>`, `pick:skip_phone`, `cfm:yes`,
`cfm:no`, `nav:cancel`. The same payloads are used on Telegram
(`callback_data`) and WhatsApp (button/list reply ids), so the guide never
knows which channel it is talking to.

## Tests

`tests/guide.test.ts` (flows, picker discipline, cancel-writes-nothing,
read-only refusal), `tests/whatsapp.test.ts` (identity + end-to-end writes),
`tests/telegram.test.ts` (inline keyboard rendering, tap handling, denied
chats). 107 tests total, all green; the original 75 are untouched in
behavior.
