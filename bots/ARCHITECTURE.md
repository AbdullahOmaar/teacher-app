# Architecture

    Channel adapter (web chat now, WhatsApp later)
            |  text + session id
        Bot (store/bot.ts, mister/bot.ts)
            |  uses
        core: normalize -> IntentClassifier (declared registries) -> extractors (ids, names, quantity, yes/no)
            |  reads/writes only through
        Data adapter interface (StoreData, MisterData)  <- swap demo data for real API

## Design rules
1. Business logic never touches HTTP or storage directly: only the data adapter.
2. Writes (create/cancel order) always need an explicit "أيوه" first and are refused when state forbids them.
3. Mister adapter is read-only by construction (no write methods; a test enforces it). Reason: in the real app attendance changes trigger invoice settlement.
4. Fixed clock injected into the Mister bot so tests are deterministic.
5. Every intent has corpus tests; add the real phrases customers/teachers use, then fix failures.

## The brain (core/intent.ts + core/normalize.ts)

Intents are DECLARED data (a registry per bot: mister/bot.ts, store/bot.ts,
mister/audience.ts), scored by one shared probabilistic classifier modeled
on the assistant's PR #309: weighted concept groups (AND) + an optional OR
gate + boosters that lift but never qualify + exact-match vetoes + declared
suppression. Word similarity is rich: light Arabic stemming + edit distance
+ bigram Dice, so inflections («المتأخرين») and typos route correctly.
Decisions have three zones: route (confident, clear margin), clarify
(ranked candidates rendered as buttons — never a «مش فاهم» wall), or none
(the caller's designed fallback). Compound questions are scored per clause
and can be answered as one combined reply; a near-miss intent (concept
matched, one context group missed) forces clarification unless the winner
is near-certain. Adding a capability = a registry entry + a handler +
battery cases (tools/phrasing-battery.mjs) + tests.

## Round 2 modules

- `mister/reports.ts` — deeper reports (group comparison, ranged
  collection, weekly homework) computed once and shared by the text brain
  and the button flows, so numbers can never diverge between channels.
- `mister/notify.ts` — proactive digests (repeated absence, late dues,
  daily close, guardian child-absence) with channel discipline built in:
  Telegram free-form; WhatsApp free-form only inside the 24h service
  window, pre-approved templates outside it; a dedupe send log makes
  runs idempotent.
- `core/session-store.ts` — snapshot/restore for channel sessions
  (identity + role + plain-JSON flow state), so a restart resumes
  mid-flow conversations instead of dropping them. The guide also
  expires idle flows (sliding TTL) and offers back navigation at every
  step after the first.

## To reach production (needs owner decisions)
- WhatsApp: Meta WhatsApp Business Cloud API (needs a business number, Meta app review, possible per-conversation cost) or an existing gateway. Adapter = one webhook that calls bot.reply.
- Store: implement StoreData against the real store's orders API; add customer identity (phone) so people only see their own orders.
- Mister: implement MisterData against a read-only DB role or API scoped per teacher; authenticate by teacher phone or app token. Never use production data for tests.
- Optional LLM fallback behind the same interface, read-only tools only, needs a provider key.
- Persistence for sessions (Redis or DB), logging without personal data, rate limiting, deployment (hosting decision belongs to Sanad/owner).
